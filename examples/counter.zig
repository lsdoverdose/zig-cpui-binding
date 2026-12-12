//! Run in a desktop session with `zig build run-counter`.

const std = @import("std");
const cpui = @import("cpui");

const MAX_COUNT: u64 = 100;

const Counter = struct {
    count: u64 = 0,
    step: u8 = 5,
    enabled: bool = true,
    appearance: cpui.Appearance = .system,
    name: std.ArrayList(u8) = .empty,
    allocator: std.mem.Allocator,

    fn render(self: *Counter, ui: cpui.Ui) !void {
        try ui.column(.{ .padding = 24, .gap = 12, .width = .fill }, self, contents);
    }

    fn contents(self: *Counter, ui: cpui.Ui) !void {
        try ui.headingFmt("Count: {d} / {d}", .{ self.count, MAX_COUNT });
        try ui.progress(@as(f64, @floatFromInt(self.count)) / @as(f64, MAX_COUNT));
        _ = try ui.textInput(self.allocator, &self.name, .{ .placeholder = "Your name" });
        if (self.name.items.len != 0) try ui.textFmt("Hello, {s}!", .{self.name.items});
        try ui.row(.{ .gap = 12, .alignment = .center }, self, controls);
        _ = try ui.checkbox("Enable counting", &self.enabled);
        try ui.separator();
        try ui.row(.{ .gap = 8 }, self, actions);
    }

    fn controls(self: *Counter, ui: cpui.Ui) !void {
        if ((try ui.select(&self.appearance, .{
            .labels = &.{ "System", "Light", "Dark" },
        })).changed) {
            try ui.setAppearance(self.appearance);
        }
        try ui.textFmt("Step: {d}", .{self.step});
        _ = try ui.slider(&self.step, 1, 20, .{ .disabled = !self.enabled });
    }

    fn actions(self: *Counter, ui: cpui.Ui) !void {
        const increment = try ui.button("Add", .{
            .variant = .primary,
            .disabled = !self.enabled,
        });
        if (increment.clicked) self.count = @min(MAX_COUNT, self.count + self.step);
        if ((try ui.button("Reset", .{ .variant = .outline })).clicked) self.count = 0;
        if ((try ui.button("Quit", .{ .variant = .ghost })).clicked) try ui.quit();
    }
};

pub fn main() !void {
    var allocator: std.heap.DebugAllocator(.{}) = .init;
    defer std.debug.assert(allocator.deinit() == .ok);
    var counter: Counter = .{ .allocator = allocator.allocator() };
    defer counter.name.deinit(counter.allocator);
    try cpui.run(.{ .title = "CPUI Counter", .width = 420, .height = 320 }, &counter, Counter.render);
}
