//! Linked tests for calls that must fail before creating a desktop window.

const std = @import("std");
const cpui = @import("cpui");

const State = struct {
    renders: usize = 0,

    fn render(self: *State, ui: cpui.Ui) !void {
        self.renders += 1;
        try ui.quit();
    }
};

test "invalid window size does not invoke the renderer" {
    var state: State = .{};
    try std.testing.expectError(
        error.InvalidArgument,
        cpui.run(.{ .title = "Invalid size", .width = 0 }, &state, State.render),
    );
    try std.testing.expectEqual(0, state.renders);
}

test "invalid window title is rejected as UTF-8 before entering the event loop" {
    var state: State = .{};
    try std.testing.expectError(
        error.InvalidUtf8,
        cpui.run(.{ .title = "\xff" }, &state, State.render),
    );
    try std.testing.expectEqual(0, state.renders);
}

test "window title rejects a NUL before entering the event loop" {
    var state: State = .{};
    try std.testing.expectError(
        error.InvalidArgument,
        cpui.run(.{ .title = "bad\x00title" }, &state, State.render),
    );
    try std.testing.expectEqual(0, state.renders);
}
