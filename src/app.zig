//! Window configuration and ownership of the synchronous event loop.
const callback = @import("callback.zig");
const ffi = @import("ffi.zig");
const c = ffi.c;

/// Window color scheme preference.
pub const Appearance = enum(u8) {
    system = c.CPUI_APPEARANCE_SYSTEM,
    light = c.CPUI_APPEARANCE_LIGHT,
    dark = c.CPUI_APPEARANCE_DARK,
};

/// Initial window options. Dimensions must be finite and positive.
pub const Options = struct {
    title: []const u8 = "CPUI",
    width: f32 = 800,
    height: f32 = 600,
    appearance: Appearance = .system,
};

/// Run the event loop once per process, from its main thread.
/// The title must be UTF-8 without NUL bytes. Title and state are borrowed for this
/// call only; neither is retained after it returns.
///
/// Pass a single-item pointer (`*State` / `*const State`) or `{}` for stateless UIs,
/// and an ordinary Zig function `fn (@TypeOf(state), Ui) !void` (or `fn (Ui) !void`
/// when `state` is `void`; returning plain `void` is also accepted). The render function
/// runs synchronously on the same thread. Its original error, if any, is returned.
/// See `Ui` for the frame and nested scope lifetime rules.
pub fn run(options: Options, state: anytype, comptime render: anytype) callback.Context(@TypeOf(state), render, true).Result {
    const Adapter = callback.Context(@TypeOf(state), render, true);
    var adapter: Adapter = .{ .state = state };
    const status = c.cpui_ffi_run(.{
        .title = ffi.string(options.title),
        .width = options.width,
        .height = options.height,
        .appearance = @backingInt(options.appearance),
    }, &adapter, Adapter.invoke);
    return adapter.finish(status);
}
