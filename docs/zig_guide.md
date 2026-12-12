# Zig Developer Guide

This binding is designed to feel like an idiomatic immediate-mode Zig GUI library rather than a thin C wrapper. C ABI types stay private, strings are ordinary UTF-8 slices, and `comptime` eliminates most callback and widget boilerplate.

## Callbacks and Contexts

Zig does not have capturing closures, so scoped containers (`row`, `column`, `scroll`, `key`) accept a context value alongside a plain Zig function:

- **Top-level `cpui.run`** accepts a single-item pointer (`*State` or `*const State`) or `{}` for stateless UIs. Requiring a pointer at the top level prevents accidentally copying application state by value.
- **Nested scopes** accept any value context—including `*State`, a small tuple such as `.{ self, index }`, or `{}` when no state is needed.
- **Error sets are optional.** A callback may return `void` when it cannot fail, or `!void` to propagate any Zig error set. Original Zig errors pass through unchanged.

```zig
const RowCtx = struct { *App, usize };

fn renderList(self: *App, ui: cpui.Ui) !void {
    try ui.scroll(.{ .gap = 6, .width = .fill, .height = .{ .fixed = 240 } }, self, renderItems);
}

fn renderItems(self: *App, ui: cpui.Ui) !void {
    for (self.items, 0..) |_, index| {
        try ui.key(index, RowCtx{ self, index }, renderRow);
    }
}

fn renderRow(ctx: RowCtx, ui: cpui.Ui) !void {
    const self, const index = ctx;
    try ui.textFmt("Item #{d}: {s}", .{ index, self.items[index] });
}
```

When a scope has no state, pass `{}` and omit the context parameter:

```zig
fn renderFooter(ui: cpui.Ui) !void {
    try ui.separator();
    try ui.text("Ready");
}

// Inside a parent callback:
try ui.column(.{ .gap = 4 }, {}, renderFooter);
```

## Zero-Allocation Formatting

`ui.textFmt` and `ui.headingFmt` format into a fixed stack buffer ([`FMT_BUFFER_BYTES`](../src/widgets.zig#L10), 512 bytes) using `std.fmt.bufPrint`. They never perform hidden heap allocations. If formatted output exceeds the stack buffer, they return `error.NoSpaceLeft`.

For arbitrarily long strings, format with an explicit allocator and pass the resulting slice to `ui.text`:

```zig
const line = try std.fmt.allocPrint(allocator, "Log: {s}", .{long_message});
defer allocator.free(line);
try ui.text(line);
```

## Comptime-Driven Widgets

### Enum Select

[`ui.select`](../src/widgets.zig#L166) binds directly to a mutable pointer to any non-empty Zig enum (`*E`). At `comptime`, it generates the C label table directly from `@typeInfo(E).@"enum".field_names` with zero heap allocation and supports sparse or custom enum tags:

```zig
if ((try ui.select(&self.appearance, .{})).changed) {
    try ui.setAppearance(self.appearance);
}
```

To customize display text without losing compile-time length checking, pass `.labels`:

```zig
_ = try ui.select(&self.appearance, .{
    .labels = &.{ "System", "Light", "Dark" },
});
```

When options are determined at runtime, use [`ui.selectIndex`](../src/widgets.zig#L204) with a `*usize` and a slice of at most [`MAX_SELECT_OPTIONS`](../src/widgets.zig#L12) UTF-8 labels.

### Generic Numeric Slider

[`ui.slider`](../src/widgets.zig#L140) accepts a mutable pointer to any runtime integer or float type (`*u8`, `*i32`, `*usize`, `*f32`, `*f64`) along with `min` and `max` of that same type:

```zig
_ = try ui.slider(&self.step, 1, 20, .{});
_ = try ui.slider(&self.volume, 0.0, 1.0, .{ .step = 0.05 });
```

Integer sliders default to a step of `1` when `.step` is `null` and round and clamp back into `min..=max` before writing to your variable.

## Memory Ownership and Errors

- **Explicit allocators on the Zig side:** Only [`ui.textInput`](../src/widgets.zig#L232) allocates Zig memory, using the `std.mem.Allocator` you pass for that `std.ArrayList(u8)`. It writes back only when the user edits the text; on `error.OutOfMemory`, the previous list contents and allocation remain intact.
- **Leak detection:** Pair `std.heap.DebugAllocator` with `defer` cleanup in Debug builds (see [the counter example](../examples/counter.zig#L49-L55)).
- **Error propagation:** Bridge failures use [`cpui.Error`](../src/ffi.zig#L9). Your own callback errors are preserved by [`callback.Context`](../src/callback.zig#L8) and returned from the enclosing scope or `cpui.run`.

## Boundaries vs. Pure-Zig GUI Libraries

While the Zig API avoids C boilerplate, three constraints come from wrapping Rust's CPUI:

1. **Build toolchain:** Building requires Rust and Cargo alongside Zig on a native Linux, macOS, or Windows host. Zig's single-command cross-OS compilation (`-Dtarget=...`) does not apply across operating systems.
2. **Internal allocations:** Your `std.mem.Allocator` governs Zig-owned state (such as `textInput` buffers), not CPUI's internal layout, text shaping, or rendering allocations inside Rust.
3. **Cross-ABI panics:** A panic inside the Rust bridge cannot unwind into Zig; it is caught at the FFI boundary and returned as `error.Panic`.
