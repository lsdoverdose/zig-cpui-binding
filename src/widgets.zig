//! Widget operations for a scoped UI handle.
const std = @import("std");
const ffi = @import("ffi.zig");
const c = ffi.c;
const response = @import("response.zig");
const Response = response.Response;
const Ui = @import("ui.zig").Ui;

/// Maximum UTF-8 byte length formatted on the stack by `textFmt` and `headingFmt`.
pub const FMT_BUFFER_BYTES: usize = 512;
/// Maximum runtime option count accepted by `selectIndex` without heap allocation.
pub const MAX_SELECT_OPTIONS: usize = 64;

/// Visual style of a button.
pub const ButtonVariant = enum {
    /// Standard button appearance.
    default,
    /// Emphasized appearance for a primary action.
    primary,
    /// Outlined button appearance.
    outline,
    /// Minimal button appearance.
    ghost,
    /// Appearance for destructive actions.
    danger,
};

/// Appearance and interaction settings for a button.
pub const ButtonOptions = struct {
    /// Visual style.
    variant: ButtonVariant = .default,
    /// Prevent interaction with the button.
    disabled: bool = false,
};

/// Display and interaction settings for a text input.
pub const TextInputOptions = struct {
    /// Borrowed UTF-8 hint shown when the value is empty.
    placeholder: []const u8 = "",
    /// Prevent interaction with the input.
    disabled: bool = false,
    /// Allow the input to contain multiple lines.
    multiline: bool = false,
    /// Request focus when the input first appears.
    autofocus: bool = false,
};

/// Interaction settings for `slider`.
pub const SliderOptions = struct {
    /// Step increment. `null` defaults to 1 for integers and CPUI's default for floats.
    step: ?f64 = null,
    /// Prevent interaction with the slider.
    disabled: bool = false,
};

/// Interaction settings for `selectIndex`.
pub const SelectOptions = struct {
    /// Prevent interaction with the select widget.
    disabled: bool = false,
};

/// Options for `select` bound to a Zig enum `E`.
pub fn EnumSelectOptions(comptime E: type) type {
    const count = enumFieldCount(E);
    return struct {
        /// Optional UTF-8 labels in declaration order. Defaults to enum field names.
        labels: ?*const [count][]const u8 = null,
        /// Prevent interaction with the select widget.
        disabled: bool = false,
    };
}

/// Show a plain text label from a borrowed UTF-8 slice.
pub fn text(ui: Ui, label: []const u8) ffi.Error!void {
    return ffi.check(c.cpui_ffi_label(ffi.frame(ui), c.CPUI_TEXT, ffi.string(label)));
}

/// Format a plain text label into a stack buffer of `FMT_BUFFER_BYTES` bytes.
/// Returns `error.NoSpaceLeft` instead of allocating on the heap if the text does not fit.
pub fn textFmt(ui: Ui, comptime fmt: []const u8, args: anytype) (ffi.Error || std.fmt.BufPrintError)!void {
    var buffer: [FMT_BUFFER_BYTES]u8 = undefined;
    const formatted = try std.fmt.bufPrint(&buffer, fmt, args);
    return text(ui, formatted);
}

/// Show a heading from a borrowed UTF-8 slice.
pub fn heading(ui: Ui, label: []const u8) ffi.Error!void {
    return ffi.check(c.cpui_ffi_label(ffi.frame(ui), c.CPUI_HEADING, ffi.string(label)));
}

/// Format a heading into a stack buffer of `FMT_BUFFER_BYTES` bytes.
/// Returns `error.NoSpaceLeft` instead of allocating on the heap if the text does not fit.
pub fn headingFmt(ui: Ui, comptime fmt: []const u8, args: anytype) (ffi.Error || std.fmt.BufPrintError)!void {
    var buffer: [FMT_BUFFER_BYTES]u8 = undefined;
    const formatted = try std.fmt.bufPrint(&buffer, fmt, args);
    return heading(ui, formatted);
}

/// Insert flexible space along the current layout's main axis.
pub fn spacer(ui: Ui) ffi.Error!void {
    return ffi.check(c.cpui_ffi_spacer(ffi.frame(ui)));
}

/// Insert a visual divider.
pub fn separator(ui: Ui) ffi.Error!void {
    return ffi.check(c.cpui_ffi_separator(ffi.frame(ui)));
}

/// Show a progress bar filled to `fraction` (clamped by CPUI to `0.0..=1.0`).
pub fn progress(ui: Ui, fraction: f64) ffi.Error!void {
    return ffi.check(c.cpui_ffi_progress(ffi.frame(ui), fraction));
}

/// Show a button with a borrowed UTF-8 label and report its events.
pub fn button(ui: Ui, label: []const u8, options: ButtonOptions) ffi.Error!Response {
    var raw: c.CpuiResponse = undefined;
    try ffi.check(c.cpui_ffi_button(ffi.frame(ui), ffi.string(label), .{
        .variant = switch (options.variant) {
            .default => c.CPUI_BUTTON_DEFAULT,
            .primary => c.CPUI_BUTTON_PRIMARY,
            .outline => c.CPUI_BUTTON_OUTLINE,
            .ghost => c.CPUI_BUTTON_GHOST,
            .danger => c.CPUI_BUTTON_DANGER,
        },
        .disabled = @intFromBool(options.disabled),
    }, &raw));
    return response.fromC(raw);
}

/// Show a checkbox with a borrowed UTF-8 label. Update `checked` only on success.
pub fn checkbox(ui: Ui, label: []const u8, checked: *bool) ffi.Error!Response {
    var raw: c.CpuiResponse = undefined;
    var raw_checked: u8 = @intFromBool(checked.*);
    try ffi.check(c.cpui_ffi_checkbox(ffi.frame(ui), ffi.string(label), &raw_checked, &raw));
    checked.* = raw_checked != 0;
    return response.fromC(raw);
}

/// Show a slider bound to any mutable integer or float pointer (`*T`) within `min..=max`.
/// Integer values default to a step of 1 and are rounded back to `T` on success.
pub fn slider(
    ui: Ui,
    value: anytype,
    min: NumericChild(@TypeOf(value)),
    max: NumericChild(@TypeOf(value)),
    options: SliderOptions,
) ffi.Error!Response {
    const T = NumericChild(@TypeOf(value));
    var current = toSliderF64(T, value.*);
    const min_f = toSliderF64(T, min);
    const max_f = toSliderF64(T, max);
    const step = options.step orelse if (@typeInfo(T) == .int) @as(f64, 1.0) else @as(f64, 0.0);
    var raw: c.CpuiResponse = undefined;
    try ffi.check(c.cpui_ffi_slider(ffi.frame(ui), &current, .{
        .min = min_f,
        .max = max_f,
        .step = step,
        .disabled = @intFromBool(options.disabled),
    }, &raw));
    value.* = fromSliderF64(T, current, min, max);
    return response.fromC(raw);
}

/// Show a select widget bound to a mutable Zig enum pointer (`*E`).
/// Enum field names are used as labels at comptime unless `options.labels` overrides them.
pub fn select(
    ui: Ui,
    value: anytype,
    options: EnumSelectOptions(EnumChild(@TypeOf(value))),
) ffi.Error!Response {
    const E = EnumChild(@TypeOf(value));
    const count = comptime enumFieldCount(E);
    var index = enumToIndex(E, value.*);
    var raw: c.CpuiResponse = undefined;
    if (options.labels) |custom| {
        var c_labels: [count]c.CpuiString = undefined;
        for (custom, 0..) |label, i| c_labels[i] = ffi.string(label);
        try ffi.check(c.cpui_ffi_select(
            ffi.frame(ui),
            &index,
            .{ .ptr = &c_labels, .len = count },
            .{ .disabled = @intFromBool(options.disabled) },
            &raw,
        ));
    } else {
        const default_labels = comptime defaultEnumLabels(E);
        try ffi.check(c.cpui_ffi_select(
            ffi.frame(ui),
            &index,
            .{ .ptr = &default_labels, .len = count },
            .{ .disabled = @intFromBool(options.disabled) },
            &raw,
        ));
    }
    value.* = try indexToEnum(E, index);
    return response.fromC(raw);
}

/// Show a select widget backed by a runtime slice of at most `MAX_SELECT_OPTIONS` UTF-8 labels.
/// Returns `error.InvalidArgument` if `labels` is empty, exceeds `MAX_SELECT_OPTIONS`, or
/// `selected.* >= labels.len`.
pub fn selectIndex(
    ui: Ui,
    selected: *usize,
    labels: []const []const u8,
    options: SelectOptions,
) ffi.Error!Response {
    if (labels.len == 0 or labels.len > MAX_SELECT_OPTIONS or selected.* >= labels.len) {
        return error.InvalidArgument;
    }
    var c_labels: [MAX_SELECT_OPTIONS]c.CpuiString = undefined;
    for (labels, 0..) |label, i| c_labels[i] = ffi.string(label);
    var index = selected.*;
    var raw: c.CpuiResponse = undefined;
    try ffi.check(c.cpui_ffi_select(
        ffi.frame(ui),
        &index,
        .{ .ptr = &c_labels, .len = labels.len },
        .{ .disabled = @intFromBool(options.disabled) },
        &raw,
    ));
    selected.* = index;
    return response.fromC(raw);
}

/// Show a text input backed by a caller-owned list of UTF-8 bytes.
/// The list's allocator is used only to copy edits back into that list. If
/// growth fails, this returns `error.OutOfMemory` and leaves the list unchanged.
/// The placeholder and list are borrowed only for this call. Neither the
/// current value nor the edited bytes require a NUL terminator.
pub fn textInput(
    ui: Ui,
    allocator: std.mem.Allocator,
    value: *std.ArrayList(u8),
    options: TextInputOptions,
) ffi.Error!Response {
    var raw: c.CpuiResponse = undefined;
    var output: TextOutput = .{ .allocator = allocator, .value = value };
    try ffi.check(c.cpui_ffi_text_input(ffi.frame(ui), ffi.string(value.items), .{
        .placeholder = ffi.string(options.placeholder),
        .disabled = @intFromBool(options.disabled),
        .multiline = @intFromBool(options.multiline),
        .autofocus = @intFromBool(options.autofocus),
    }, .{ .context = &output, .write = writeText }, &raw));
    return response.fromC(raw);
}

fn NumericChild(comptime Ptr: type) type {
    const info = @typeInfo(Ptr);
    if (info != .pointer or info.pointer.size != .one or info.pointer.attrs.@"const") {
        @compileError("slider value must be a mutable single-item pointer to an integer or float");
    }
    return switch (@typeInfo(info.pointer.child)) {
        .int, .float => info.pointer.child,
        else => @compileError("slider value must point to a runtime integer or float"),
    };
}

fn EnumChild(comptime Ptr: type) type {
    const info = @typeInfo(Ptr);
    if (info != .pointer or info.pointer.size != .one or info.pointer.attrs.@"const") {
        @compileError("select value must be a mutable single-item pointer to an enum");
    }
    const child = info.pointer.child;
    if (@typeInfo(child) != .@"enum" or @typeInfo(child).@"enum".field_names.len == 0) {
        @compileError("select value must point to a non-empty enum");
    }
    return child;
}

fn enumFieldCount(comptime E: type) usize {
    return @typeInfo(E).@"enum".field_names.len;
}

fn defaultEnumLabels(comptime E: type) [enumFieldCount(E)]c.CpuiString {
    const names = @typeInfo(E).@"enum".field_names;
    var labels: [names.len]c.CpuiString = undefined;
    inline for (names, 0..) |name, i| {
        labels[i] = ffi.string(name);
    }
    return labels;
}

fn enumToIndex(comptime E: type, value: E) usize {
    const names = @typeInfo(E).@"enum".field_names;
    inline for (names, 0..) |name, i| {
        if (value == @field(E, name)) return i;
    }
    unreachable;
}

fn indexToEnum(comptime E: type, index: usize) ffi.Error!E {
    const names = @typeInfo(E).@"enum".field_names;
    inline for (names, 0..) |name, i| {
        if (index == i) return @field(E, name);
    }
    return error.UnexpectedStatus;
}

fn toSliderF64(comptime T: type, value: T) f64 {
    return switch (@typeInfo(T)) {
        .int => @floatFromInt(value),
        .float => @floatCast(value),
        else => unreachable,
    };
}

fn fromSliderF64(comptime T: type, value: f64, min: T, max: T) T {
    return switch (@typeInfo(T)) {
        .int => blk: {
            const min_f = toSliderF64(T, min);
            const max_f = toSliderF64(T, max);
            const clamped = @max(min_f, @min(max_f, @round(value)));
            break :blk @intFromFloat(clamped);
        },
        .float => @floatCast(value),
        else => unreachable,
    };
}

const TextOutput = struct {
    allocator: std.mem.Allocator,
    value: *std.ArrayList(u8),
};

/// Synchronous sink: the bridge has released its borrow of the old list, and
/// the edited UTF-8 bytes are valid only until this function returns.
fn writeText(context: ?*anyopaque, raw: c.CpuiString) callconv(.c) c.CpuiStatus {
    const output: *TextOutput = @ptrCast(@alignCast(context orelse return c.CPUI_INVALID_ARGUMENT));
    const bytes: []const u8 = if (raw.len == 0) "" else if (raw.ptr != null) raw.ptr[0..raw.len] else return c.CPUI_INVALID_ARGUMENT;
    output.value.replaceRange(output.allocator, 0, output.value.items.len, bytes) catch return c.CPUI_OUT_OF_MEMORY;
    return c.CPUI_OK;
}

test "text sink copies shorter, empty, and longer UTF-8 ranges without a sentinel" {
    const allocator = std.testing.allocator;
    var list: std.ArrayList(u8) = try .initCapacity(allocator, 3);
    defer list.deinit(allocator);
    list.appendSliceAssumeCapacity("old");
    var output: TextOutput = .{ .allocator = allocator, .value = &list };

    const short = [_]u8{ 0xc3, 0xa9 };
    try std.testing.expectEqual(c.CPUI_OK, writeText(&output, .{ .ptr = &short, .len = short.len }));
    try std.testing.expectEqualStrings("é", list.items);

    try std.testing.expectEqual(c.CPUI_OK, writeText(&output, .{ .ptr = null, .len = 0 }));
    try std.testing.expectEqualStrings("", list.items);

    const edited = "中文\x00edited text";
    var longer: [edited.len]u8 = undefined;
    @memcpy(&longer, edited);
    try std.testing.expectEqual(c.CPUI_OK, writeText(&output, .{ .ptr = &longer, .len = longer.len }));
    longer[0] = 'X';
    try std.testing.expectEqualStrings(edited, list.items);
}

test "text sink leaves the old list intact after allocation failure" {
    var failing = std.testing.FailingAllocator.init(std.testing.allocator, .{ .fail_index = 1, .resize_fail_index = 0 });
    const allocator = failing.allocator();
    var list: std.ArrayList(u8) = try .initCapacity(allocator, 3);
    defer list.deinit(allocator);
    list.appendSliceAssumeCapacity("old");
    const before = list.items;
    const capacity = list.capacity;
    var output: TextOutput = .{ .allocator = allocator, .value = &list };

    try std.testing.expectEqual(c.CPUI_OUT_OF_MEMORY, writeText(&output, ffi.string("a longer edit")));
    try std.testing.expectEqualStrings("old", list.items);
    try std.testing.expectEqual(before.ptr, list.items.ptr);
    try std.testing.expectEqual(capacity, list.capacity);
}

test "slider numeric conversions round and clamp integers safely" {
    try std.testing.expectEqual(@as(f64, 42.0), toSliderF64(u8, 42));
    try std.testing.expectEqual(@as(u8, 7), fromSliderF64(u8, 6.6, 0, 10));
    try std.testing.expectEqual(@as(u8, 10), fromSliderF64(u8, 12.4, 0, 10));
    try std.testing.expectEqual(@as(i32, -5), fromSliderF64(i32, -9.0, -5, 5));
    try std.testing.expectEqual(@as(f32, 0.25), fromSliderF64(f32, 0.25, 0.0, 1.0));
}

test "enum select builds comptime labels and maps sparse enum tags" {
    const Mode = enum(u8) { slow = 2, fast = 9 };
    const labels = comptime defaultEnumLabels(Mode);
    try std.testing.expectEqualStrings("slow", labels[0].ptr[0..labels[0].len]);
    try std.testing.expectEqualStrings("fast", labels[1].ptr[0..labels[1].len]);
    try std.testing.expectEqual(@as(usize, 0), enumToIndex(Mode, .slow));
    try std.testing.expectEqual(@as(usize, 1), enumToIndex(Mode, .fast));
    try std.testing.expectEqual(Mode.fast, try indexToEnum(Mode, 1));
    try std.testing.expectError(error.UnexpectedStatus, indexToEnum(Mode, 2));
}
