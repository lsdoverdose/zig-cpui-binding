//! Basic CPUI widgets and their C response mapping.

use std::slice;

use cpui::{ButtonVariant, Response};

use crate::abi::{
    CPUI_CHANGED, CPUI_CLICKED, CPUI_DOUBLE_CLICKED, CPUI_HOVERED, CPUI_INVALID_ARGUMENT,
    CPUI_LOST_FOCUS, CPUI_MIDDLE_CLICKED, CPUI_OUT_OF_MEMORY, CPUI_PRESSED, CPUI_RELEASED,
    CPUI_SECONDARY_CLICKED, CPUI_SUBMITTED, CpuiButtonOptions, CpuiResponse, CpuiSelectOptions,
    CpuiSliderOptions, CpuiStatus, CpuiString, CpuiStringSlice, boolean, check_output,
};
use crate::frame::{CpuiFrame, with_frame};

impl From<Response> for CpuiResponse {
    fn from(response: Response) -> Self {
        let flags = [
            (response.clicked(), CPUI_CLICKED),
            (response.double_clicked(), CPUI_DOUBLE_CLICKED),
            (response.secondary_clicked(), CPUI_SECONDARY_CLICKED),
            (response.middle_clicked(), CPUI_MIDDLE_CLICKED),
            (response.hovered(), CPUI_HOVERED),
            (response.pressed(), CPUI_PRESSED),
            (response.changed(), CPUI_CHANGED),
            (response.submitted(), CPUI_SUBMITTED),
            (response.lost_focus(), CPUI_LOST_FOCUS),
            (response.released(), CPUI_RELEASED),
        ]
        .into_iter()
        .filter(|(active, _)| *active)
        .fold(0, |flags, (_, bit)| flags | bit);
        let rect = response.rect();
        Self {
            x: rect.x,
            y: rect.y,
            width: rect.w,
            height: rect.h,
            flags,
        }
    }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cpui_ffi_label(
    frame: *mut CpuiFrame,
    kind: u8,
    text: CpuiString,
) -> CpuiStatus {
    unsafe {
        with_frame(frame, |ui, _| {
            let text = text.as_str()?;
            match kind {
                0 => ui.text(text),
                1 => ui.heading(text),
                _ => return Err(CPUI_INVALID_ARGUMENT),
            }
            .response();
            Ok(())
        })
    }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cpui_ffi_button(
    frame: *mut CpuiFrame,
    text: CpuiString,
    options: CpuiButtonOptions,
    response: *mut CpuiResponse,
) -> CpuiStatus {
    unsafe {
        with_frame(frame, |ui, _| {
            check_output(response)?;
            let text = text.as_str()?;
            let disabled = boolean(options.disabled)?;
            let variant = match options.variant {
                0 => None,
                1 => Some(ButtonVariant::Primary),
                2 => Some(ButtonVariant::Outline),
                3 => Some(ButtonVariant::Ghost),
                4 => Some(ButtonVariant::Danger),
                _ => return Err(CPUI_INVALID_ARGUMENT),
            };
            let mut button = ui.button(text).disabled(disabled);
            if let Some(variant) = variant {
                button = button.variant(variant);
            }
            response.write(button.response().into());
            Ok(())
        })
    }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cpui_ffi_checkbox(
    frame: *mut CpuiFrame,
    text: CpuiString,
    checked: *mut u8,
    response: *mut CpuiResponse,
) -> CpuiStatus {
    unsafe {
        with_frame(frame, |ui, _| {
            check_output(response)?;
            check_output(checked)?;
            let text = text.as_str()?;
            let mut value = boolean(checked.read())?;
            let drawn = ui.checkbox(&mut value, text).response();
            checked.write(u8::from(value));
            response.write(drawn.into());
            Ok(())
        })
    }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cpui_ffi_spacer(frame: *mut CpuiFrame) -> CpuiStatus {
    unsafe {
        with_frame(frame, |ui, _| {
            ui.spacer();
            Ok(())
        })
    }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cpui_ffi_separator(frame: *mut CpuiFrame) -> CpuiStatus {
    unsafe {
        with_frame(frame, |ui, _| {
            ui.separator();
            Ok(())
        })
    }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cpui_ffi_slider(
    frame: *mut CpuiFrame,
    value: *mut f64,
    options: CpuiSliderOptions,
    response: *mut CpuiResponse,
) -> CpuiStatus {
    unsafe {
        with_frame(frame, |ui, _| {
            check_output(response)?;
            check_output(value)?;
            let disabled = boolean(options.disabled)?;
            let mut current = value.read();
            if !current.is_finite()
                || !options.min.is_finite()
                || !options.max.is_finite()
                || options.min > options.max
                || !options.step.is_finite()
                || options.step < 0.0
            {
                return Err(CPUI_INVALID_ARGUMENT);
            }
            let mut slider = ui
                .slider(&mut current, options.min..=options.max)
                .disabled(disabled);
            if options.step > 0.0 {
                slider = slider.step(options.step);
            }
            let drawn = slider.response();
            value.write(current);
            response.write(drawn.into());
            Ok(())
        })
    }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cpui_ffi_select(
    frame: *mut CpuiFrame,
    selected: *mut usize,
    labels: CpuiStringSlice,
    options: CpuiSelectOptions,
    response: *mut CpuiResponse,
) -> CpuiStatus {
    unsafe {
        with_frame(frame, |ui, _| {
            check_output(response)?;
            check_output(selected)?;
            let disabled = boolean(options.disabled)?;
            let max_items = isize::MAX as usize / size_of::<CpuiString>();
            if labels.len == 0
                || labels.len > max_items
                || labels.ptr.is_null()
                || !labels.ptr.addr().is_multiple_of(align_of::<CpuiString>())
            {
                return Err(CPUI_INVALID_ARGUMENT);
            }
            let mut current = selected.read();
            if current >= labels.len {
                return Err(CPUI_INVALID_ARGUMENT);
            }
            let raw_labels = slice::from_raw_parts(labels.ptr, labels.len);
            let mut items = Vec::new();
            items
                .try_reserve_exact(labels.len)
                .map_err(|_| CPUI_OUT_OF_MEMORY)?;
            for (index, raw) in raw_labels.iter().enumerate() {
                items.push((index, raw.as_str()?));
            }
            let drawn = ui
                .select(&mut current, &items)
                .disabled(disabled)
                .response();
            selected.write(current);
            response.write(drawn.into());
            Ok(())
        })
    }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cpui_ffi_progress(frame: *mut CpuiFrame, fraction: f64) -> CpuiStatus {
    unsafe {
        with_frame(frame, |ui, _| {
            if !fraction.is_finite() {
                return Err(CPUI_INVALID_ARGUMENT);
            }
            ui.progress(fraction).response();
            Ok(())
        })
    }
}
