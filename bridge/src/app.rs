//! Native event loop and window commands for Zig callbacks.

use std::cell::Cell;
use std::ffi::c_void;
use std::io::{self, Write};
use std::rc::Rc;

use cpui::{App, Appearance, Options, Ui};

use crate::abi::{
    BridgeResult, CPUI_INVALID_ARGUMENT, CPUI_OUT_OF_MEMORY, CPUI_RUN_FAILED, CpuiRender,
    CpuiStatus, CpuiString, CpuiWindowOptions, RenderFn, number, status,
};
use crate::frame::{CpuiFrame, FrameState, catch_bridge, render_frame, with_frame};

struct BridgeApp {
    context: *mut c_void,
    render: RenderFn,
    frame: FrameState,
    result: Rc<Cell<BridgeResult>>,
}

impl App for BridgeApp {
    fn ui(&mut self, ui: &mut Ui<'_>) {
        if self.result.get().is_ok() {
            let result = catch_bridge(|| render_frame(ui, &self.frame, self.context, self.render));
            self.result.set(result);
        }
        if self.result.get().is_err() {
            ui.quit();
        }
    }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cpui_ffi_run(
    options: CpuiWindowOptions,
    context: *mut c_void,
    render: CpuiRender,
) -> CpuiStatus {
    status(catch_bridge(|| {
        let render = render.ok_or(CPUI_INVALID_ARGUMENT)?;
        let width = number(options.width, true)?;
        let height = number(options.height, true)?;
        let appearance = parse_appearance(options.appearance)?;
        let title = unsafe { window_title(&options.title)? };
        let mut owned_title = String::new();
        owned_title
            .try_reserve(title.len())
            .map_err(|_| CPUI_OUT_OF_MEMORY)?;
        owned_title.push_str(title);
        let options = Options::new(owned_title)
            .size(width, height)
            .appearance(appearance);
        // Closing before the first redraw is a successful exit.
        let result = Rc::new(Cell::new(Ok(())));
        let app = BridgeApp {
            context,
            render,
            frame: FrameState::default(),
            result: Rc::clone(&result),
        };
        let run_result = catch_bridge(|| {
            cpui::run(options, app).map_err(|error| {
                let _ = writeln!(io::stderr().lock(), "cpui_ffi: {error}");
                CPUI_RUN_FAILED
            })
        });
        result.get().and(run_result)
    }))
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cpui_ffi_quit(frame: *mut CpuiFrame) -> CpuiStatus {
    unsafe {
        with_frame(frame, |ui, _| {
            ui.quit();
            Ok(())
        })
    }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cpui_ffi_request_repaint(frame: *mut CpuiFrame) -> CpuiStatus {
    unsafe {
        with_frame(frame, |ui, _| {
            ui.request_repaint();
            Ok(())
        })
    }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cpui_ffi_set_title(
    frame: *mut CpuiFrame,
    title: CpuiString,
) -> CpuiStatus {
    unsafe {
        with_frame(frame, |ui, _| {
            ui.set_title(window_title(&title)?);
            Ok(())
        })
    }
}

unsafe fn window_title(title: &CpuiString) -> BridgeResult<&str> {
    let title = unsafe { title.as_str()? };
    // Window backends encode titles as C strings and can panic or truncate on an interior NUL.
    if title.contains('\0') {
        return Err(CPUI_INVALID_ARGUMENT);
    }
    Ok(title)
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cpui_ffi_set_appearance(
    frame: *mut CpuiFrame,
    appearance: u8,
) -> CpuiStatus {
    unsafe {
        with_frame(frame, |ui, _| {
            ui.set_appearance(parse_appearance(appearance)?);
            Ok(())
        })
    }
}

fn parse_appearance(value: u8) -> BridgeResult<Appearance> {
    match value {
        0 => Ok(Appearance::System),
        1 => Ok(Appearance::Light),
        2 => Ok(Appearance::Dark),
        _ => Err(CPUI_INVALID_ARGUMENT),
    }
}
