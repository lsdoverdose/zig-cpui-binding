//! Private C ABI connecting the Zig facade to CPUI.

mod abi;
mod app;
mod frame;
mod layout;
mod text_input;
mod widgets;

#[cfg(test)]
#[path = "../tests/offscreen.rs"]
mod offscreen_tests;
