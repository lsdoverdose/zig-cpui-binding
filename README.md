# CPUI for Zig

Zig bindings for [CPUI](https://cpui.io), a CPU-rendered, immediate-mode desktop UI toolkit. Your Zig code owns application state and describes the UI in a render callback. CPUI handles the native window, input, layout, and drawing.

The bindings use CPUI 0.2.1 and cover a single window, rows, columns, scroll containers, stable widget IDs, formatted labels, buttons, checkboxes, generic numeric sliders, comptime enum selects, progress bars, and UTF-8 text input. They do not expose the full upstream widget catalog or multi-window API.

## Quick start

You need:

- **Zig 0.17.1** and **Rust/Cargo 1.100 or newer** on a native **Linux (glibc), macOS, or Windows** host (`x86_64` or `aarch64`). Cross-OS and cross-architecture builds are not supported.
- **Linux:** a host C toolchain with `libgcc_s`, `pkg-config`, Wayland and Fontconfig development libraries, and at least one installed font.
- **macOS:** Xcode Command Line Tools and the installed Rust target (`aarch64-apple-darwin` or `x86_64-apple-darwin`).
- **Windows:** an installed Rust target matching the Zig target ABI. Zig defaults to `gnu` (`*-pc-windows-gnu`); pass `-Dtarget=x86_64-windows-msvc` or `-Dtarget=aarch64-windows-msvc` when using the MSVC Rust toolchain.

> **Verification status:** `x86_64-linux-gnu` is tested end to end (unit, offscreen, and Wayland native smoke tests). macOS and Windows link rules are configured from upstream CPUI dependencies and have not yet been verified on native macOS or Windows hosts.

From this checkout, run:

```sh
zig build run-counter
```

The [counter example](examples/counter.zig) shows how to update state on a click, bind a checkbox to a `bool`, and edit text using a caller-provided allocator. `zig build` builds and installs the example without opening a window. Cargo is cached by Zig and skipped on subsequent Zig-only rebuilds; pass `-Dprebuilt=/path/to/libcpui_zig_bridge.a` (or `.lib` on Windows MSVC) to link a prebuilt bridge archive without Cargo at all.

## Documentation

- [Getting started](docs/getting_started.md): add the `cpui` module to a Zig project, build your first window, and see the API summary.
- [Zig developer guide](docs/zig_guide.md): idiomatic Zig patterns—value contexts, zero-allocation formatting, `comptime` enum selects, generic sliders, and explicit allocator boundaries.
- [Architecture](docs/architecture.md): module boundaries, the private C ABI, and how to test a new binding.

Run `zig build test` for the Zig and CPUI offscreen tests. It does not require a display server.
