//! Text input with Rust scratch storage and a synchronous Zig edit sink.

use crate::abi::{
    CPUI_INVALID_ARGUMENT, CPUI_INVALID_SCOPE, CPUI_OUT_OF_MEMORY, CpuiResponse, CpuiStatus,
    CpuiString, CpuiTextInputOptions, CpuiTextOutput, boolean, callback_status, check_output,
};
use crate::frame::{CpuiFrame, with_frame};

const DEFAULT_MULTILINE_ROWS: u32 = 3;

#[unsafe(no_mangle)]
pub unsafe extern "C" fn cpui_ffi_text_input(
    frame: *mut CpuiFrame,
    current: CpuiString,
    options: CpuiTextInputOptions,
    output: CpuiTextOutput,
    response: *mut CpuiResponse,
) -> CpuiStatus {
    unsafe {
        with_frame(frame, |ui, state| {
            check_output(response)?;
            let write = output.write.ok_or(CPUI_INVALID_ARGUMENT)?;
            let disabled = boolean(options.disabled)?;
            let multiline = boolean(options.multiline)?;
            let autofocus = boolean(options.autofocus)?;
            let mut scratch = state
                .scratch
                .try_borrow_mut()
                .map_err(|_| CPUI_INVALID_SCOPE)?;
            let (drawn, changed) = {
                let current = current.as_str()?;
                let placeholder = options.placeholder.as_str()?;
                scratch.clear();
                scratch
                    .try_reserve(current.len())
                    .map_err(|_| CPUI_OUT_OF_MEMORY)?;
                scratch.push_str(current);
                let mut input = ui
                    .text_input(&mut scratch)
                    .disabled(disabled)
                    .placeholder(placeholder);
                if multiline {
                    input = input.multiline(DEFAULT_MULTILINE_ROWS);
                }
                if autofocus {
                    input = input.autofocus();
                }
                let drawn = input.response();
                (drawn, scratch.as_str() != current)
            };
            // The sink may reallocate the original buffer, so no input borrow may reach it.
            if changed {
                callback_status(write(output.context, scratch.as_str().into()))?;
            }
            response.write(drawn.into());
            Ok(())
        })
    }
}
