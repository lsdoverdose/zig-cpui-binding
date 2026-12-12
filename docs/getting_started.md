# Getting started

Check the [build requirements](../README.md) first. The bundled [counter example](../examples/counter.zig) runs with `zig build run-counter`.

## Add CPUI to a Zig project

Start with a Zig package (`zig init` if you don't have one). Add this entry inside `.dependencies` in your project's `build.zig.zon`. Set `.path` to your local checkout of the bindings, relative to that manifest:

```zon
.cpui = .{ .path = "../zig-cpui-binding" },
```

Import the `cpui` module into your application's root module. Here is a complete build script for a small app:

```zig
const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const cpui = b.dependency("cpui", .{
        .target = target,
        .optimize = optimize,
    }).module("cpui");

    const app = b.addExecutable(.{
        .name = "hello_cpui",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "cpui", .module = cpui }},
        }),
    });
    b.installArtifact(app);
}
```

The module supplies its own link dependencies. You do not need to run Cargo separately or import a C header. After the first build, Zig caches the Cargo artifact and skips Cargo on Zig-only edits. To skip Cargo completely (for example, in a Rust-free environment), pass `.prebuilt = prebuilt_path` to `b.dependency("cpui", ...)` or `-Dprebuilt=/path/to/libcpui_zig_bridge.a` on the command line. Build on the target OS and CPU architecture; on Windows, pass `-Dtarget=x86_64-windows-msvc` (or `aarch64-windows-msvc`) if your Rust toolchain uses MSVC instead of GNU.

## First window

Put this in your app's entry point at `src/main.zig`:

```zig
const cpui = @import("cpui");

const Counter = struct {
    count: u64 = 0,

    fn render(self: *Counter, ui: cpui.Ui) !void {
        try ui.column(.{ .padding = 16, .gap = 8 }, self, contents);
    }

    fn contents(self: *Counter, ui: cpui.Ui) !void {
        try ui.headingFmt("Count: {d}", .{self.count});
        if ((try ui.button("Add one", .{ .variant = .primary })).clicked) {
            self.count +|= 1;
        }
    }
};

pub fn main() !void {
    var counter: Counter = .{};
    try cpui.run(.{ .title = "Counter", .width = 320, .height = 180 }, &counter, Counter.render);
}
```

```sh
zig build
./zig-out/bin/hello_cpui
```

## Rendering and state

- Call [`cpui.run`](../src/app.zig#L21) once per process, on the main thread. It borrows your state until the window closes or the app quits. The state must be a single-item pointer; the render function takes that same pointer type and a `cpui.Ui`, and returns `!void`.
- Use a [`Ui`](../src/ui.zig#L6) only on that thread and during the callback that receives it. In a `row`, `column`, or `key` callback, use the child `Ui`. Do not use its parent until the nested call returns, and do not save a `Ui` for a later render.
- A frame may call your render function more than once. Apply one-time effects in response to signals such as `clicked`, `changed`, or `submitted`, not on every render. A widget's `Response.rect` comes from the previous layout pass.

## API at a glance

| Call | Use |
| --- | --- |
| `cpui.run(options, state, render)` | Open a single window. Set its title, positive initial dimensions, and `.system`, `.light`, or `.dark` appearance. |
| `ui.row(options, state, render)`, `ui.column(...)`, `ui.scroll(...)` | Run a child callback with horizontal, vertical, or scrollable layout. Set nonnegative `padding` and `gap`, axis sizes (`.auto`, `.fill`, or `.{ .fixed = 120 }`), cross-axis `alignment`, and main-axis `justify`. |
| `ui.key(id, state, render)` | Scope widget identity to a stable `u64`. Prefer an item's ID over its index when a list can reorder. |
| `ui.text(label)`, `ui.heading(label)`, `ui.textFmt(...)`, `ui.headingFmt(...)` | Display borrowed UTF-8 text or format into a fixed stack buffer without heap allocation. |
| `ui.button(label, options)` | Add a button and read its `Response`. Set `disabled` or a `variant`: `.default`, `.primary`, `.outline`, `.ghost`, or `.danger`. |
| `ui.checkbox(label, &checked)` | Bind a checkbox to a caller-owned `bool` and read its `Response`. |
| `ui.slider(&value, min, max, options)` | Bind a slider to any mutable integer or float pointer (`*T`) within `min..=max`. |
| `ui.select(&enum_value, options)`, `ui.selectIndex(&index, labels, options)` | Bind a select dropdown to a Zig enum (`comptime` labels) or a runtime slice of UTF-8 labels. |
| `ui.progress(fraction)` | Show a progress bar for `fraction` (`0.0..=1.0`). |
| `ui.textInput(allocator, &value, options)` | Edit a `std.ArrayList(u8)` of UTF-8 bytes. Options include `placeholder`, `disabled`, `multiline`, and `autofocus`. |
| `ui.spacer()`, `ui.separator()` | Add flexible space or a visual divider. |
| `ui.setTitle(title)`, `ui.setAppearance(appearance)`, `ui.requestRepaint()`, `ui.quit()` | Update window title or appearance, schedule another render, or request a normal exit. Titles must be UTF-8 without NUL bytes. |

See the [Zig developer guide](zig_guide.md) for idiomatic patterns, and the [public module](../src/cpui.zig) and [response type](../src/response.zig#L17) for definitions.

### Text input and errors

Start with an empty `std.ArrayList(u8)` or fill it with valid UTF-8. Pass the allocator that owns the list's storage and free the list with that same allocator after `run` returns. The binding writes back only when the text changes. A write-back can invalidate an earlier slice into the list; if list growth fails, `error.OutOfMemory` leaves the old value intact. The [bundled example](../examples/counter.zig) shows how to keep the list and clean it up.

Bridge errors are defined in [`cpui.Error`](../src/ffi.zig#L6). Common failures are `InvalidUtf8` for invalid text, `InvalidArgument` for invalid dimensions or a NUL in a window title, and `RunFailed` when CPUI cannot start the event loop or window. For `RunFailed`, check stderr for the upstream diagnostic and make sure a display server and system fonts are available. A returned render error is propagated unchanged; if it escapes the top-level render callback, `run` exits with that error.
