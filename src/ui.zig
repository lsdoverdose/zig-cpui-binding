//! The non-owning UI value passed to render and nested scope callbacks.
const app = @import("app.zig");
const ffi = @import("ffi.zig");
const layout = @import("layout.zig");
const widgets = @import("widgets.zig");

/// Use only on the calling thread during the callback that receives this value.
/// Do not retain it after the callback returns. While a nested scope callback
/// runs, use the child Ui it receives, not an ancestor Ui. Scoped callbacks
/// accept pointers, small value contexts, or `{}` for stateless UIs, and may
/// return `void` or `!void`.
pub const Ui = *Frame;

const Frame = opaque {
    /// Add a horizontal layout and call its child callback synchronously.
    pub const row = layout.row;
    /// Add a vertical layout and call its child callback synchronously.
    pub const column = layout.column;
    /// Add a vertically scrollable layout and call its child callback synchronously.
    pub const scroll = layout.scroll;
    /// Use a stable application-defined ID for this child widget scope.
    pub const key = layout.key;

    /// Show a UTF-8 text label.
    pub const text = widgets.text;
    /// Format a UTF-8 text label into a stack buffer without heap allocation.
    pub const textFmt = widgets.textFmt;
    /// Show a UTF-8 heading.
    pub const heading = widgets.heading;
    /// Format a UTF-8 heading into a stack buffer without heap allocation.
    pub const headingFmt = widgets.headingFmt;
    /// Show a UTF-8 button and report its events.
    pub const button = widgets.button;
    /// Show a UTF-8 checkbox and update the caller's value on success.
    pub const checkbox = widgets.checkbox;
    /// Show a slider bound to a mutable integer or float pointer.
    pub const slider = widgets.slider;
    /// Show a select widget bound to a mutable Zig enum pointer.
    pub const select = widgets.select;
    /// Show a select widget backed by a runtime slice of UTF-8 labels.
    pub const selectIndex = widgets.selectIndex;
    /// Show a progress bar filled to `fraction` (`0.0..=1.0`).
    pub const progress = widgets.progress;
    /// Show an editable UTF-8 list. The caller's allocator is used only to write
    /// back edits. If growth fails, the old list is unchanged.
    pub const textInput = widgets.textInput;
    /// Insert flexible space along the current layout's main axis.
    pub const spacer = widgets.spacer;
    /// Insert a visual divider.
    pub const separator = widgets.separator;

    /// Request that the application exit its event loop.
    pub fn quit(ui: Ui) ffi.Error!void {
        return ffi.check(ffi.c.cpui_ffi_quit(ffi.frame(ui)));
    }

    /// Request another render.
    pub fn requestRepaint(ui: Ui) ffi.Error!void {
        return ffi.check(ffi.c.cpui_ffi_request_repaint(ffi.frame(ui)));
    }

    /// Set the current window title from borrowed UTF-8 without NUL bytes.
    pub fn setTitle(ui: Ui, title: []const u8) ffi.Error!void {
        return ffi.check(ffi.c.cpui_ffi_set_title(ffi.frame(ui), ffi.string(title)));
    }

    /// Switch the window's light/dark appearance preference.
    pub fn setAppearance(ui: Ui, appearance: app.Appearance) ffi.Error!void {
        return ffi.check(ffi.c.cpui_ffi_set_appearance(ffi.frame(ui), @backingInt(appearance)));
    }
};
