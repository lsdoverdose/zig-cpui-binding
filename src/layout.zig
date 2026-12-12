//! Scoped row, column, and stable widget IDs.
const std = @import("std");
const callback = @import("callback.zig");
const ffi = @import("ffi.zig");
const Ui = @import("ui.zig").Ui;
const c = ffi.c;

/// Size of an individual layout axis.
pub const AxisSize = union(enum) {
    /// Use the natural content size.
    auto,
    /// Use the available size.
    fill,
    /// Use a finite, nonnegative size.
    fixed: f32,
};

/// Alignment along a layout axis. `default` lets CPUI choose.
pub const Alignment = enum(u8) {
    default = c.CPUI_ALIGN_DEFAULT,
    start = c.CPUI_ALIGN_START,
    center = c.CPUI_ALIGN_CENTER,
    end = c.CPUI_ALIGN_END,
};

/// Layout spacing, sizing, and alignment. Padding and gap must be finite and
/// nonnegative. `alignment` applies on the cross axis, `justify` on the main axis.
pub const LayoutOptions = struct {
    padding: f32 = 0,
    gap: f32 = 0,
    width: AxisSize = .auto,
    height: AxisSize = .auto,
    alignment: Alignment = .default,
    justify: Alignment = .default,
};

pub fn row(ui: Ui, options: LayoutOptions, state: anytype, comptime render: anytype) callback.Context(@TypeOf(state), render, false).Result {
    return layout(ui, c.CPUI_ROW, options, state, render);
}

pub fn column(ui: Ui, options: LayoutOptions, state: anytype, comptime render: anytype) callback.Context(@TypeOf(state), render, false).Result {
    return layout(ui, c.CPUI_COLUMN, options, state, render);
}

pub fn scroll(ui: Ui, options: LayoutOptions, state: anytype, comptime render: anytype) callback.Context(@TypeOf(state), render, false).Result {
    return layout(ui, c.CPUI_SCROLL, options, state, render);
}

pub fn key(ui: Ui, id: u64, state: anytype, comptime render: anytype) callback.Context(@TypeOf(state), render, false).Result {
    const Adapter = callback.Context(@TypeOf(state), render, false);
    var adapter: Adapter = .{ .state = state };
    const status = c.cpui_ffi_key(ffi.frame(ui), id, &adapter, Adapter.invoke);
    return adapter.finish(status);
}

fn layout(ui: Ui, kind: u8, options: LayoutOptions, state: anytype, comptime render: anytype) callback.Context(@TypeOf(state), render, false).Result {
    const Adapter = callback.Context(@TypeOf(state), render, false);
    var adapter: Adapter = .{ .state = state };
    const status = c.cpui_ffi_layout(ffi.frame(ui), kind, toC(options), &adapter, Adapter.invoke);
    return adapter.finish(status);
}

fn toC(options: LayoutOptions) c.CpuiLayoutOptions {
    return .{
        .padding = options.padding,
        .gap = options.gap,
        .width = axisToC(options.width),
        .height = axisToC(options.height),
        .@"align" = @backingInt(options.alignment),
        .justify = @backingInt(options.justify),
    };
}

fn axisToC(axis: AxisSize) c.CpuiAxisSize {
    return switch (axis) {
        .auto => .{ .kind = c.CPUI_AXIS_AUTO, .value = 0 },
        .fill => .{ .kind = c.CPUI_AXIS_FILL, .value = 0 },
        .fixed => |value| .{ .kind = c.CPUI_AXIS_FIXED, .value = value },
    };
}

test "layout options encode both axes and alignments" {
    const defaults = toC(.{});
    try std.testing.expectEqual(c.CPUI_AXIS_AUTO, defaults.width.kind);
    try std.testing.expectEqual(c.CPUI_AXIS_AUTO, defaults.height.kind);
    const raw = toC(.{
        .padding = 3,
        .gap = 7,
        .width = .fill,
        .height = .{ .fixed = 20 },
        .alignment = .center,
        .justify = .end,
    });
    try std.testing.expectEqual(@as(f32, 3), raw.padding);
    try std.testing.expectEqual(@as(f32, 7), raw.gap);
    try std.testing.expectEqual(c.CPUI_AXIS_FILL, raw.width.kind);
    try std.testing.expectEqual(c.CPUI_AXIS_FIXED, raw.height.kind);
    try std.testing.expectEqual(@as(f32, 20), raw.height.value);
    try std.testing.expectEqual(c.CPUI_ALIGN_CENTER, raw.@"align");
    try std.testing.expectEqual(c.CPUI_ALIGN_END, raw.justify);
}
