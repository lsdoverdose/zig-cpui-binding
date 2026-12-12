//! Zig bindings for the CPUI immediate-mode UI library.
//!
//! `run` borrows caller-owned state and invokes a typed render function.
//! Only use each `Ui` on the calling thread and within its own callback.
//! A render can repeat within one frame; handle side effects using `Response` events.
//!
//! Supports native Linux (glibc), macOS, and Windows desktop builds on x86_64
//! and aarch64 with Zig 0.17.1 and Rust/Cargo 1.100 or newer.
//! As a Zig dependency, import its `cpui` module with `dependency(...).module("cpui")`.
//! Try `zig build run-counter`; `zig build test` does not need a display server.
const app = @import("app.zig");
const layout = @import("layout.zig");
const response = @import("response.zig");
const widgets = @import("widgets.zig");

pub const run = app.run;
pub const Options = app.Options;
pub const Appearance = app.Appearance;
pub const Ui = @import("ui.zig").Ui;
pub const LayoutOptions = layout.LayoutOptions;
pub const AxisSize = layout.AxisSize;
pub const Alignment = layout.Alignment;
pub const ButtonOptions = widgets.ButtonOptions;
pub const ButtonVariant = widgets.ButtonVariant;
pub const TextInputOptions = widgets.TextInputOptions;
pub const SliderOptions = widgets.SliderOptions;
pub const SelectOptions = widgets.SelectOptions;
pub const EnumSelectOptions = widgets.EnumSelectOptions;
pub const Response = response.Response;
pub const Rectangle = response.Rectangle;
pub const Error = @import("ffi.zig").Error;

test {
    _ = @import("callback.zig");
    _ = @import("ffi.zig");
    _ = layout;
    _ = widgets;
    _ = response;
}
