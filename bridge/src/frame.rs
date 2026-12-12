//! Callback-scoped UI handles and the Rust panic boundary.

use std::cell::{Cell, RefCell};
use std::ffi::c_void;
use std::mem::{align_of, forget};
use std::panic::{AssertUnwindSafe, catch_unwind};

use cpui::Ui;

use crate::abi::{
    BridgeResult, CPUI_INVALID_SCOPE, CPUI_PANIC, CpuiStatus, RenderFn, callback_status, status,
};

#[repr(C)]
pub struct CpuiFrame {
    _private: [u8; 0],
}

#[derive(Default)]
pub struct FrameState {
    pub scratch: RefCell<String>,
    panicked: Cell<bool>,
}

struct Frame<'scope, 'ui> {
    ui: RefCell<&'scope mut Ui<'ui>>,
    state: &'scope FrameState,
}

pub fn catch_bridge<T>(f: impl FnOnce() -> BridgeResult<T>) -> BridgeResult<T> {
    match catch_unwind(AssertUnwindSafe(f)) {
        Ok(result) => result,
        Err(payload) => {
            // Dropping the panic payload may itself unwind across the ABI.
            forget(payload);
            Err(CPUI_PANIC)
        }
    }
}

pub fn render_frame(
    ui: &mut Ui<'_>,
    state: &FrameState,
    context: *mut c_void,
    render: RenderFn,
) -> BridgeResult {
    if state.panicked.get() {
        return Err(CPUI_PANIC);
    }
    let frame = Frame {
        ui: RefCell::new(ui),
        state,
    };
    // Erase lifetimes only during the synchronous, same-thread callback.
    let handle = (&raw const frame).cast_mut().cast();
    let result = callback_status(unsafe { render(context, handle) });
    if state.panicked.get() {
        return Err(CPUI_PANIC);
    }
    result
}

pub unsafe fn with_frame(
    handle: *mut CpuiFrame,
    f: impl FnOnce(&mut Ui<'_>, &FrameState) -> BridgeResult,
) -> CpuiStatus {
    if handle.is_null() || !handle.addr().is_multiple_of(align_of::<Frame<'_, '_>>()) {
        return CPUI_INVALID_SCOPE;
    }
    // Use a shared reference; RefCell rejects mutable reentry through ancestors.
    let frame = unsafe { &*handle.cast::<Frame<'_, '_>>() };
    let result = catch_bridge(|| {
        if frame.state.panicked.get() {
            return Err(CPUI_PANIC);
        }
        let mut ui = frame.ui.try_borrow_mut().map_err(|_| CPUI_INVALID_SCOPE)?;
        f(&mut ui, frame.state)
    });
    if result == Err(CPUI_PANIC) {
        frame.state.panicked.set(true);
    }
    status(result)
}
