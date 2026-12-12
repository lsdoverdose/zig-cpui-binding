//! Layout containers and keyed child callback scopes.

use std::ffi::c_void;

use cpui::{Align, Sizing, Style};

use crate::abi::{
    BridgeResult, CPUI_INVALID_ARGUMENT, CpuiAxisSize, CpuiLayoutOptions, CpuiRender, CpuiStatus,
    number,
};
use crate::frame::{CpuiFrame, render_frame, with_frame};

fn sizing(size: CpuiAxisSize) -> BridgeResult<Sizing> {
    let value = number(size.value, false)?;
    match size.kind {
        0 => Ok(Sizing::Fit),
        1 => Ok(Sizing::FILL),
        2 => Ok(Sizing::Fixed(value)),
        _ => Err(CPUI_INVALID_ARGUMENT),
    }
}

fn align(value: u8, default: Align) -> BridgeResult<Align> {
    match value {
        0 => Ok(default),
        1 => Ok(Align::Start),
        2 => Ok(Align::Center),
        3 => Ok(Align::End),
        _ => Err(CPUI_INVALID_ARGUMENT),
    }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cpui_ffi_layout(
    frame: *mut CpuiFrame,
    kind: u8,
    options: CpuiLayoutOptions,
    context: *mut c_void,
    render: CpuiRender,
) -> CpuiStatus {
    unsafe {
        with_frame(frame, |ui, state| {
            let render = render.ok_or(CPUI_INVALID_ARGUMENT)?;
            let mut style = match kind {
                0 => Style::row(),
                1 | 2 => Style::column(),
                _ => return Err(CPUI_INVALID_ARGUMENT),
            }
            .size(sizing(options.width)?, sizing(options.height)?)
            .p(number(options.padding, false)?)
            .gap(number(options.gap, false)?);
            style.cross = align(options.align, style.cross)?;
            style.main = align(options.justify, style.main)?;
            let container = if kind == 2 {
                ui.scroll().style(style)
            } else {
                ui.container(style)
            };
            container.children(|ui| render_frame(ui, state, context, render))
        })
    }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cpui_ffi_key(
    frame: *mut CpuiFrame,
    key: u64,
    context: *mut c_void,
    render: CpuiRender,
) -> CpuiStatus {
    unsafe {
        with_frame(frame, |ui, state| {
            let render = render.ok_or(CPUI_INVALID_ARGUMENT)?;
            ui.key(key, |ui| render_frame(ui, state, context, render))
        })
    }
}
