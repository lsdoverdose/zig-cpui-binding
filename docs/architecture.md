# Architecture

The Zig API calls CPUI through a small Rust static library. Upstream CPUI owns the event loop, layout, widgets, and CPU rendering. The binding adapts those operations to Zig without exposing Rust types or adding a second widget tree.

## Module boundaries

| Layer | Responsibility |
| --- | --- |
| [Zig API](../src/cpui.zig) | Re-exports the [window runner](../src/app.zig), [scoped UI](../src/ui.zig), [layout](../src/layout.zig), [widgets](../src/widgets.zig), and [responses](../src/response.zig). |
| [Zig callback adapter](../src/callback.zig) | Specializes a C-callable thunk at compile time for each Zig callback and state type. Stores a Zig callback error until it can be returned on the Zig side. |
| [Private C ABI](../include/cpui_ffi.h) | Defines status codes, borrowed byte ranges, frame handles, synchronous callbacks, and value structs. Zig translates this header at build time; [Rust mirrors its ABI types](../bridge/src/abi.rs). |
| [Rust bridge](../bridge/src/lib.rs) | Connects the [event loop](../bridge/src/app.rs), [frame scopes](../bridge/src/frame.rs), [containers](../bridge/src/layout.rs), [widgets](../bridge/src/widgets.rs), and [text input](../bridge/src/text_input.rs) to upstream CPUI. |

[The build script](../build.zig) maps native Linux (glibc), macOS, and Windows desktop targets (`x86_64` and `aarch64`) to their Rust triples, runs Cargo with `--locked` (cached against tracked bridge source inputs), and links the static archive and platform libraries or frameworks into consumers of the `cpui` module. Passing `-Dprebuilt=<path>` links an existing static archive directly and skips Cargo. [The Cargo manifest](../bridge/Cargo.toml) pins CPUI; [the lockfile](../bridge/Cargo.lock) pins its transitive dependencies across platforms. The C ABI is private and is not a compatibility promise for other consumers.

## Ownership across the boundary

- **Frames and callbacks:** Rust lends an opaque frame handle to Zig for the duration of a synchronous callback. The root frame and each nested frame borrow upstream UI state. Rust rejects reentry through a live ancestor while its child is active. This check does not make an expired handle safe to use. Zig owns application state throughout; the bridge does not retain the state pointer after the call that borrowed it returns.
- **Strings and allocation:** Zig passes UTF-8 slices by pointer and length. Rust validates them and does not retain a view of Zig's bytes. Text input copies the current bytes into a reusable Rust `String` for each render, then calls back to Zig only if the text changes. Zig uses the caller's allocator to write the edit into the application's list. That allocator does not control upstream CPUI allocations. The [counter example](../examples/counter.zig) uses a stack buffer for formatting and a `DebugAllocator` for the editable list.
- **Errors:** Rust returns status codes rather than unwinding into Zig. A caught Rust panic maps to `error.Panic`; it is not a Zig panic. A returned Zig callback error travels through a status code, and the Zig adapter restores the original error value.

## Extending a binding

Use an upstream CPUI operation rather than implementing another widget in Zig. Define the minimal call in the C header, keep its Rust declaration and types in sync, and put the Zig wrapper in the corresponding module. Keep any borrowed data valid through the call and only read output fields once the status is successful. For editable widgets, cover both successful write-back and failure without mutating the caller's value.

## Checks

```sh
zig build test
zig build test -Doptimize=safe
zig build test-native
```

The first two commands run Zig unit and [linked tests](../tests/binding.zig) and exercise real CPUI widgets [offscreen](../bridge/tests/offscreen.rs), including clicks and text edits. They need system fonts but no display server. The [native smoke test](../tests/native.zig) requires a graphical session and checks window exit and callback error propagation through the real event loop.
