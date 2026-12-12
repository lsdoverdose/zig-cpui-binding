//! Desktop smoke test. Run with `zig build test-native` in a graphical session.

const std = @import("std");
const cpui = @import("cpui");

const Probe = struct {
    should_fail: bool,
    renders: usize = 0,

    fn render(self: *Probe, ui: cpui.Ui) !void {
        self.renders += 1;
        try ui.column(.{ .padding = 12 }, self, contents);
    }

    fn contents(self: *Probe, ui: cpui.Ui) !void {
        try ui.heading("CPUI native smoke test");
        if (self.should_fail) return error.ProbeFailure;
        try ui.quit();
    }
};

pub fn main(init: std.process.Init.Minimal) !void {
    var args = init.args.iterate();
    _ = args.skip();
    var probe: Probe = .{ .should_fail = args.next() != null };
    const result = cpui.run(.{ .title = "CPUI Smoke Test", .width = 320, .height = 160 }, &probe, Probe.render);
    if (probe.should_fail) {
        if (result) |_| {
            return error.ExpectedCallbackFailure;
        } else |err| {
            if (err != error.ProbeFailure) return err;
        }
        if (probe.renders != 1) return error.UnexpectedRenderCount;
    } else {
        try result;
    }
    if (probe.renders == 0) return error.MissingRender;
}
