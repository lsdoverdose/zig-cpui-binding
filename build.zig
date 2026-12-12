//! Build the native CPUI bridge and export the Zig `cpui` module.

const std = @import("std");
const builtin = @import("builtin");

const ZIG_VERSION = "0.17.1";
const UNIX_ARCHIVE = "libcpui_zig_bridge.a";
const MSVC_ARCHIVE = "cpui_zig_bridge.lib";

const MACOS_FRAMEWORKS = [_][]const u8{
    "AppKit",
    "Carbon",
    "CoreFoundation",
    "CoreGraphics",
    "CoreText",
    "CoreVideo",
    "Foundation",
    "IOSurface",
    "QuartzCore",
    "UniformTypeIdentifiers",
};

const WINDOWS_LIBS = [_][]const u8{
    "advapi32",
    "bcrypt",
    "comctl32",
    "comdlg32",
    "dwmapi",
    "gdi32",
    "imm32",
    "kernel32",
    "ntdll",
    "ole32",
    "oleaut32",
    "propsys",
    "shell32",
    "shlwapi",
    "uiautomationcore",
    "user32",
    "userenv",
    "uxtheme",
    "winmm",
    "ws2_32",
};

const Platform = struct {
    rust_target: []const u8,
    archive_name: []const u8,
};

pub fn build(b: *std.Build) void {
    if (comptime !std.mem.eql(u8, builtin.zig_version_string, ZIG_VERSION))
        @compileError("CPUI bindings require Zig " ++ ZIG_VERSION);

    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const platform = resolvePlatform(b.graph.host.result, target.result);

    const translated = b.addTranslateC(.{
        .root_source_file = b.path("include/cpui_ffi.h"),
        .target = target,
        .optimize = optimize,
    }).createModule();
    const binding_options: std.Build.Module.CreateOptions = .{
        .root_source_file = b.path("src/cpui.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "cpui_ffi", .module = translated }},
    };
    const cpui = b.addModule("cpui", binding_options);
    const cargo = cargoCommand(b, "build", platform.rust_target, optimize);
    cargo.addArg("--target-dir");
    const cargo_dir = cargo.addOutputDirectoryArg2("cargo", .{ .make_absolute = true });
    const profile = if (optimize == .debug) "debug" else "release";
    const archive_path = b.fmt("{s}/{s}/{s}", .{ platform.rust_target, profile, platform.archive_name });
    cpui.addObjectFile(cargo_dir.join(b.allocator, archive_path) catch @panic("out of memory"));
    linkPlatform(cpui, target.result);

    const counter = b.addExecutable(.{
        .name = "counter",
        .root_module = consumer(b, "examples/counter.zig", cpui),
    });
    b.installArtifact(counter);
    b.step("run-counter", "Run the native counter example").dependOn(&b.addRunArtifact(counter).step);

    const test_step = b.step("test", "Run Zig tests and CPUI offscreen integration tests");
    addTests(b, test_step, b.createModule(binding_options), cpui);
    const cargo_test = cargoCommand(b, "test", platform.rust_target, optimize);
    cargo_test.addArgs(&.{ "--lib", "--target-dir" });
    cargo_test.addDirectoryArg2(cargo_dir, .{ .make_absolute = true });
    test_step.dependOn(&cargo_test.step);
    addNativeSmoke(b, cpui);
}

fn resolvePlatform(host: std.Target, target: std.Target) Platform {
    // Allow choosing gnu or msvc on Windows while still rejecting cross-OS/arch builds.
    if (target.os.tag != host.os.tag or target.cpu.arch != host.cpu.arch) {
        std.process.fatal("CPUI bindings require a native host OS and CPU architecture", .{});
    }
    return switch (target.os.tag) {
        .linux => resolveLinux(target),
        .macos => resolveMacos(target),
        .windows => resolveWindows(target),
        else => std.process.fatal("CPUI bindings support Linux, macOS, and Windows desktop targets", .{}),
    };
}

fn resolveLinux(target: std.Target) Platform {
    if (target.abi != .gnu) {
        std.process.fatal("Linux CPUI bindings require a glibc target", .{});
    }
    return switch (target.cpu.arch) {
        .x86_64 => .{ .rust_target = "x86_64-unknown-linux-gnu", .archive_name = UNIX_ARCHIVE },
        .aarch64 => .{ .rust_target = "aarch64-unknown-linux-gnu", .archive_name = UNIX_ARCHIVE },
        else => std.process.fatal("Linux CPUI bindings support x86_64 and aarch64", .{}),
    };
}

fn resolveMacos(target: std.Target) Platform {
    return switch (target.cpu.arch) {
        .x86_64 => .{ .rust_target = "x86_64-apple-darwin", .archive_name = UNIX_ARCHIVE },
        .aarch64 => .{ .rust_target = "aarch64-apple-darwin", .archive_name = UNIX_ARCHIVE },
        else => std.process.fatal("macOS CPUI bindings support x86_64 and aarch64", .{}),
    };
}

fn resolveWindows(target: std.Target) Platform {
    return switch (target.abi) {
        .gnu => switch (target.cpu.arch) {
            .x86_64 => .{ .rust_target = "x86_64-pc-windows-gnu", .archive_name = UNIX_ARCHIVE },
            .aarch64 => .{ .rust_target = "aarch64-pc-windows-gnu", .archive_name = UNIX_ARCHIVE },
            else => std.process.fatal("Windows CPUI bindings support x86_64 and aarch64", .{}),
        },
        .msvc => switch (target.cpu.arch) {
            .x86_64 => .{ .rust_target = "x86_64-pc-windows-msvc", .archive_name = MSVC_ARCHIVE },
            .aarch64 => .{ .rust_target = "aarch64-pc-windows-msvc", .archive_name = MSVC_ARCHIVE },
            else => std.process.fatal("Windows CPUI bindings support x86_64 and aarch64", .{}),
        },
        else => std.process.fatal("Windows CPUI bindings support gnu and msvc ABIs", .{}),
    };
}

fn linkPlatform(cpui: *std.Build.Module, target: std.Target) void {
    switch (target.os.tag) {
        .linux => {
            cpui.linkSystemLibrary("wayland-client", .{});
            cpui.linkSystemLibrary("gcc_s", .{ .use_pkg_config = .no });
        },
        .macos => {
            for (MACOS_FRAMEWORKS) |framework| cpui.linkFramework(framework, .{});
            cpui.linkSystemLibrary("objc", .{ .use_pkg_config = .no });
        },
        .windows => {
            for (WINDOWS_LIBS) |lib| cpui.linkSystemLibrary(lib, .{ .use_pkg_config = .no });
        },
        else => unreachable,
    }
}

fn cargoCommand(
    b: *std.Build,
    command: []const u8,
    rust_target: []const u8,
    optimize: std.builtin.Optimize,
) *std.Build.Step.Run {
    const run = b.addSystemCommand(&.{ "cargo", command, "--locked", "--target", rust_target });
    // Cargo owns incremental dependency tracking for every Rust source and toolchain change.
    run.has_side_effects = true;
    run.addArg("--manifest-path");
    run.addFileArg2(b.path("bridge/Cargo.toml"), .{ .make_absolute = true });
    if (optimize != .debug) run.addArg("--release");
    return run;
}

fn consumer(b: *std.Build, path: []const u8, cpui: *std.Build.Module) *std.Build.Module {
    return b.createModule(.{
        .root_source_file = b.path(path),
        .target = cpui.resolved_target.?,
        .optimize = cpui.optimize.?,
        .imports = &.{.{ .name = "cpui", .module = cpui }},
    });
}

fn addTests(
    b: *std.Build,
    step: *std.Build.Step,
    units: *std.Build.Module,
    cpui: *std.Build.Module,
) void {
    const unit = b.addTest(.{ .name = "cpui-unit", .root_module = units });
    const linked = b.addTest(.{
        .name = "cpui-linked",
        .root_module = consumer(b, "tests/binding.zig", cpui),
    });
    step.dependOn(&b.addRunArtifact(unit).step);
    step.dependOn(&b.addRunArtifact(linked).step);
}

fn addNativeSmoke(b: *std.Build, cpui: *std.Build.Module) void {
    const probe = b.addExecutable(.{
        .name = "cpui-native",
        .root_module = consumer(b, "tests/native.zig", cpui),
    });
    const clean_exit = b.addRunArtifact(probe);
    const callback_failure = b.addRunArtifact(probe);
    callback_failure.addArg("fail");
    const step = b.step("test-native", "Test native window exit and callback errors (requires a display)");
    step.dependOn(&clean_exit.step);
    step.dependOn(&callback_failure.step);
}
