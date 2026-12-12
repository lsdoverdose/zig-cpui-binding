//! Private translated C ABI and its Zig error and string conversions.
const std = @import("std");

pub const c = @import("cpui_ffi");

/// Errors reported by the CPUI bridge. `error.Panic` denotes a caught Rust
/// panic, not a Zig panic. Scoped callbacks can also return their own Zig
/// errors, which are passed through unchanged.
pub const Error = error{
    InvalidArgument,
    InvalidUtf8,
    OutOfMemory,
    InvalidScope,
    RunFailed,
    CallbackFailed,
    Panic,
    UnexpectedStatus,
};

pub fn check(status: c.CpuiStatus) Error!void {
    return switch (status) {
        c.CPUI_OK => {},
        c.CPUI_INVALID_ARGUMENT => error.InvalidArgument,
        c.CPUI_INVALID_UTF8 => error.InvalidUtf8,
        c.CPUI_OUT_OF_MEMORY => error.OutOfMemory,
        c.CPUI_INVALID_SCOPE => error.InvalidScope,
        c.CPUI_RUN_FAILED => error.RunFailed,
        c.CPUI_CALLBACK_FAILED => error.CallbackFailed,
        c.CPUI_PANIC => error.Panic,
        else => error.UnexpectedStatus,
    };
}

pub fn string(bytes: []const u8) c.CpuiString {
    return .{ .ptr = if (bytes.len == 0) null else bytes.ptr, .len = bytes.len };
}

pub fn frame(handle: *anyopaque) *c.CpuiFrame {
    return @ptrCast(handle);
}

test "bridge status mapping" {
    try check(c.CPUI_OK);
    try std.testing.expectError(error.InvalidArgument, check(c.CPUI_INVALID_ARGUMENT));
    try std.testing.expectError(error.InvalidUtf8, check(c.CPUI_INVALID_UTF8));
    try std.testing.expectError(error.OutOfMemory, check(c.CPUI_OUT_OF_MEMORY));
    try std.testing.expectError(error.InvalidScope, check(c.CPUI_INVALID_SCOPE));
    try std.testing.expectError(error.RunFailed, check(c.CPUI_RUN_FAILED));
    try std.testing.expectError(error.CallbackFailed, check(c.CPUI_CALLBACK_FAILED));
    try std.testing.expectError(error.Panic, check(c.CPUI_PANIC));
    try std.testing.expectError(error.UnexpectedStatus, check(255));
}

test "borrowed strings are byte ranges, not C strings" {
    const empty = string("");
    try std.testing.expect(empty.ptr == null);
    try std.testing.expectEqual(0, empty.len);
    const embedded_nul = string("a\x00é");
    try std.testing.expectEqualStrings("a\x00é", embedded_nul.ptr[0..embedded_nul.len]);
}
