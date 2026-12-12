//! Shared synchronous adapter from the private C ABI to typed Zig callbacks.
const std = @import("std");
const ffi = @import("ffi.zig");
const Ui = @import("ui.zig").Ui;
const c = ffi.c;

/// Compile-time callback adapter for `run` and nested scopes.
/// `require_pointer` guards top-level `run` against accidentally copying app state by value.
pub fn Context(comptime State: type, comptime render: anytype, comptime require_pointer: bool) type {
    const spec = analyze(State, render, require_pointer);
    return struct {
        const Self = @This();

        pub const Result = (ffi.Error || spec.Error)!void;

        state: State,
        failure: ?spec.Error = null,

        pub fn invoke(context: ?*anyopaque, frame: ?*c.CpuiFrame) callconv(.c) c.CpuiStatus {
            const self: *Self = @ptrCast(@alignCast(context orelse return c.CPUI_INVALID_ARGUMENT));
            const ui: Ui = @ptrCast(frame orelse return c.CPUI_INVALID_SCOPE);
            if (self.failure != null) return c.CPUI_CALLBACK_FAILED;
            callRender(self, ui) catch |err| {
                self.failure = err;
                return c.CPUI_CALLBACK_FAILED;
            };
            return c.CPUI_OK;
        }

        pub fn finish(self: Self, status: c.CpuiStatus) Result {
            if (status == c.CPUI_CALLBACK_FAILED) {
                if (self.failure) |err| return err;
            }
            return ffi.check(status);
        }

        fn callRender(self: *Self, ui: Ui) spec.Error!void {
            if (spec.is_stateless) {
                if (spec.is_fallible) return render(ui);
                render(ui);
                return;
            }
            if (spec.is_fallible) return render(self.state, ui);
            render(self.state, ui);
        }
    };
}

const CallbackSpec = struct {
    Error: type,
    is_stateless: bool,
    is_fallible: bool,
};

fn analyze(comptime State: type, comptime render: anytype, comptime require_pointer: bool) CallbackSpec {
    if (require_pointer and State != void) {
        const state_info = @typeInfo(State);
        if (state_info != .pointer or state_info.pointer.size != .one)
            @compileError("cpui.run state must be a single-item pointer or void");
    }

    const signature = "CPUI callbacks must be ordinary Zig functions taking (State, cpui.Ui) or (cpui.Ui) when State is void, returning void or !void";
    const function = switch (@typeInfo(@TypeOf(render))) {
        .@"fn" => |info| info,
        else => @compileError(signature),
    };
    const Return = function.return_type orelse @compileError(signature);
    const is_stateless = State == void and @TypeOf(render) == fn (Ui) Return;
    if (!is_stateless and @TypeOf(render) != fn (State, Ui) Return) @compileError(signature);

    return switch (@typeInfo(Return)) {
        .void => .{ .Error = error{}, .is_stateless = is_stateless, .is_fallible = false },
        .error_union => |eu| blk: {
            if (eu.payload != void) @compileError(signature);
            break :blk .{ .Error = eu.error_set, .is_stateless = is_stateless, .is_fallible = true };
        },
        else => @compileError(signature),
    };
}

test "the thunk uses the typed state and preserves the original error" {
    const State = struct {
        frames: usize = 0,

        fn draw(self: *@This(), _: Ui) !void {
            self.frames += 1;
            return error.DrawFailed;
        }
    };
    var state: State = .{};
    var frame: u8 = 0;
    const Adapter = Context(*State, State.draw, true);
    var adapter: Adapter = .{ .state = &state };
    const thunk: c.CpuiRender = Adapter.invoke;

    try std.testing.expectEqual(c.CPUI_CALLBACK_FAILED, thunk.?(&adapter, @ptrCast(&frame)));
    try std.testing.expectError(error.DrawFailed, adapter.finish(c.CPUI_CALLBACK_FAILED));
    try std.testing.expectError(error.Panic, adapter.finish(c.CPUI_PANIC));
    try std.testing.expectEqual(c.CPUI_CALLBACK_FAILED, thunk.?(&adapter, @ptrCast(&frame)));
    try std.testing.expectEqual(1, state.frames);
}

test "the thunk supports stateless and infallible callbacks" {
    const State = struct {
        fn draw(_: Ui) void {}
    };
    var frame: u8 = 0;
    const Adapter = Context(void, State.draw, true);
    var adapter: Adapter = .{ .state = {} };

    try adapter.finish(Adapter.invoke(&adapter, @ptrCast(&frame)));
    try std.testing.expectError(error.CallbackFailed, adapter.finish(c.CPUI_CALLBACK_FAILED));
}

test "scoped callbacks accept value-tuple contexts" {
    const Scope = struct {
        fn draw(ctx: struct { *usize, usize }, _: Ui) void {
            ctx[0].* += ctx[1];
        }
    };
    var total: usize = 2;
    var frame: u8 = 0;
    const Ctx = struct { *usize, usize };
    const Adapter = Context(Ctx, Scope.draw, false);
    var adapter: Adapter = .{ .state = .{ &total, 5 } };

    try adapter.finish(Adapter.invoke(&adapter, @ptrCast(&frame)));
    try std.testing.expectEqual(7, total);
}
