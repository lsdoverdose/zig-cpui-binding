//! Shared C ABI types, status codes, and boundary validation.

use std::ffi::c_void;
use std::mem::align_of;
use std::{slice, str};

use crate::frame::CpuiFrame;

pub type CpuiStatus = u32;
pub const CPUI_OK: CpuiStatus = 0;
pub const CPUI_INVALID_ARGUMENT: CpuiStatus = 1;
pub const CPUI_INVALID_UTF8: CpuiStatus = 2;
pub const CPUI_OUT_OF_MEMORY: CpuiStatus = 3;
pub const CPUI_INVALID_SCOPE: CpuiStatus = 4;
pub const CPUI_RUN_FAILED: CpuiStatus = 5;
pub const CPUI_CALLBACK_FAILED: CpuiStatus = 6;
pub const CPUI_PANIC: CpuiStatus = 7;

pub type BridgeResult<T = ()> = Result<T, CpuiStatus>;
pub type RenderFn = unsafe extern "C" fn(*mut c_void, *mut CpuiFrame) -> CpuiStatus;
pub type CpuiRender = Option<RenderFn>;
pub type CpuiTextSink = Option<unsafe extern "C" fn(*mut c_void, CpuiString) -> CpuiStatus>;

#[repr(C)]
#[derive(Clone, Copy)]
pub struct CpuiString {
    pub ptr: *const u8,
    pub len: usize,
}

impl CpuiString {
    pub unsafe fn as_str(&self) -> BridgeResult<&str> {
        if self.len == 0 {
            return Ok("");
        }
        if self.ptr.is_null() || self.len > isize::MAX as usize {
            return Err(CPUI_INVALID_ARGUMENT);
        }
        // The caller guarantees that the nonempty range is readable for this borrow.
        let bytes = unsafe { slice::from_raw_parts(self.ptr, self.len) };
        str::from_utf8(bytes).map_err(|_| CPUI_INVALID_UTF8)
    }
}

impl From<&str> for CpuiString {
    fn from(text: &str) -> Self {
        Self {
            ptr: text.as_ptr(),
            len: text.len(),
        }
    }
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct CpuiWindowOptions {
    pub title: CpuiString,
    pub width: f32,
    pub height: f32,
    pub appearance: u8,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct CpuiAxisSize {
    pub value: f32,
    pub kind: u8,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct CpuiLayoutOptions {
    pub padding: f32,
    pub gap: f32,
    pub width: CpuiAxisSize,
    pub height: CpuiAxisSize,
    pub align: u8,
    pub justify: u8,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct CpuiButtonOptions {
    pub variant: u8,
    pub disabled: u8,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct CpuiTextInputOptions {
    pub placeholder: CpuiString,
    pub disabled: u8,
    pub multiline: u8,
    pub autofocus: u8,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct CpuiSliderOptions {
    pub min: f64,
    pub max: f64,
    pub step: f64,
    pub disabled: u8,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct CpuiStringSlice {
    pub ptr: *const CpuiString,
    pub len: usize,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct CpuiSelectOptions {
    pub disabled: u8,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct CpuiTextOutput {
    pub context: *mut c_void,
    pub write: CpuiTextSink,
}

pub const CPUI_CLICKED: u16 = 1 << 0;
pub const CPUI_DOUBLE_CLICKED: u16 = 1 << 1;
pub const CPUI_SECONDARY_CLICKED: u16 = 1 << 2;
pub const CPUI_MIDDLE_CLICKED: u16 = 1 << 3;
pub const CPUI_HOVERED: u16 = 1 << 4;
pub const CPUI_PRESSED: u16 = 1 << 5;
pub const CPUI_CHANGED: u16 = 1 << 6;
pub const CPUI_SUBMITTED: u16 = 1 << 7;
pub const CPUI_LOST_FOCUS: u16 = 1 << 8;
pub const CPUI_RELEASED: u16 = 1 << 9;

#[repr(C)]
#[derive(Clone, Copy, Debug, Default)]
pub struct CpuiResponse {
    pub x: f32,
    pub y: f32,
    pub width: f32,
    pub height: f32,
    pub flags: u16,
}

pub fn number(value: f32, positive: bool) -> BridgeResult<f32> {
    if !value.is_finite() || value < 0.0 || (positive && value == 0.0) {
        return Err(CPUI_INVALID_ARGUMENT);
    }
    Ok(value)
}

pub fn boolean(value: u8) -> BridgeResult<bool> {
    match value {
        0 => Ok(false),
        1 => Ok(true),
        _ => Err(CPUI_INVALID_ARGUMENT),
    }
}

pub fn check_output<T>(pointer: *mut T) -> BridgeResult {
    if pointer.is_null() || !pointer.addr().is_multiple_of(align_of::<T>()) {
        return Err(CPUI_INVALID_ARGUMENT);
    }
    Ok(())
}

pub fn callback_status(status: CpuiStatus) -> BridgeResult {
    match status {
        CPUI_OK => Ok(()),
        CPUI_INVALID_ARGUMENT..=CPUI_PANIC => Err(status),
        _ => Err(CPUI_CALLBACK_FAILED),
    }
}

pub fn status(result: BridgeResult) -> CpuiStatus {
    match result {
        Ok(()) => CPUI_OK,
        Err(code) => code,
    }
}
