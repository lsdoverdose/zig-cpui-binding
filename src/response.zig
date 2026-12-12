//! Widget bounds and input events.
const std = @import("std");
const c = @import("ffi.zig").c;

/// The bounds reported for a widget.
pub const Rectangle = struct {
    /// Horizontal position of the left edge.
    x: f32,
    /// Vertical position of the top edge.
    y: f32,
    /// Horizontal extent.
    width: f32,
    /// Vertical extent.
    height: f32,
};

/// A widget's last known geometry and input state for this render.
pub const Response = struct {
    /// Widget bounds from the previous layout pass.
    rect: Rectangle,
    /// A primary click was reported.
    clicked: bool,
    /// A double click was reported.
    double_clicked: bool,
    /// A secondary click was reported.
    secondary_clicked: bool,
    /// A middle-button click was reported.
    middle_clicked: bool,
    /// The pointer is over the widget.
    hovered: bool,
    /// The widget is pressed.
    pressed: bool,
    /// The widget's value changed.
    changed: bool,
    /// The widget was submitted.
    submitted: bool,
    /// The widget lost focus.
    lost_focus: bool,
    /// A release was reported.
    released: bool,
};

/// Decode the private ABI response after a successful widget call.
pub fn fromC(raw: c.CpuiResponse) Response {
    return .{
        .rect = .{ .x = raw.x, .y = raw.y, .width = raw.width, .height = raw.height },
        .clicked = raw.flags & c.CPUI_CLICKED != 0,
        .double_clicked = raw.flags & c.CPUI_DOUBLE_CLICKED != 0,
        .secondary_clicked = raw.flags & c.CPUI_SECONDARY_CLICKED != 0,
        .middle_clicked = raw.flags & c.CPUI_MIDDLE_CLICKED != 0,
        .hovered = raw.flags & c.CPUI_HOVERED != 0,
        .pressed = raw.flags & c.CPUI_PRESSED != 0,
        .changed = raw.flags & c.CPUI_CHANGED != 0,
        .submitted = raw.flags & c.CPUI_SUBMITTED != 0,
        .lost_focus = raw.flags & c.CPUI_LOST_FOCUS != 0,
        .released = raw.flags & c.CPUI_RELEASED != 0,
    };
}

test "ABI response preserves bounds and decodes independent events" {
    var raw: c.CpuiResponse = .{ .x = 1.5, .y = -2, .width = 40, .height = 16 };
    const bounds: Rectangle = .{ .x = 1.5, .y = -2, .width = 40, .height = 16 };
    try std.testing.expectEqualDeep(bounds, fromC(raw).rect);

    const events = .{
        .{ "clicked", c.CPUI_CLICKED },
        .{ "double_clicked", c.CPUI_DOUBLE_CLICKED },
        .{ "secondary_clicked", c.CPUI_SECONDARY_CLICKED },
        .{ "middle_clicked", c.CPUI_MIDDLE_CLICKED },
        .{ "hovered", c.CPUI_HOVERED },
        .{ "pressed", c.CPUI_PRESSED },
        .{ "changed", c.CPUI_CHANGED },
        .{ "submitted", c.CPUI_SUBMITTED },
        .{ "lost_focus", c.CPUI_LOST_FOCUS },
        .{ "released", c.CPUI_RELEASED },
    };
    const no_events = fromC(raw);
    inline for (events) |event| {
        try std.testing.expect(!@field(no_events, event[0]));
        raw.flags = event[1];
        const actual = fromC(raw);
        inline for (events) |candidate| {
            try std.testing.expectEqual(event[1] == candidate[1], @field(actual, candidate[0]));
        }
    }
}
