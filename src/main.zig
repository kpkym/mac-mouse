const std = @import("std");
const c = @cImport({
    @cInclude("CoreGraphics/CoreGraphics.h");
    @cInclude("CoreFoundation/CoreFoundation.h");
});

const Config = struct {
    reverse_mouse_scroll: bool = true,
};

var event_tap: c.CFMachPortRef = undefined;
var skip_next: bool = false;

fn scrollCallback(
    _: c.CGEventTapProxy,
    event_type: c.CGEventType,
    event: c.CGEventRef,
    _: ?*anyopaque,
) callconv(.c) c.CGEventRef {
    // Re-enable tap if macOS disabled it due to timeout
    if (event_type == c.kCGEventTapDisabledByTimeout) {
        c.CGEventTapEnable(event_tap, true);
        return event;
    }

    // Skip synthetic events we posted ourselves
    if (skip_next) {
        skip_next = false;
        return event;
    }

    // Only process scroll wheel events
    if (event_type != c.kCGEventScrollWheel) {
        return event;
    }

    const is_continuous = c.CGEventGetIntegerValueField(event, c.kCGScrollWheelEventIsContinuous);
    if (is_continuous == 0) {
        const delta: i32 = @intCast(c.CGEventGetIntegerValueField(event, c.kCGScrollWheelEventDeltaAxis1));
        const delta2: i32 = @intCast(c.CGEventGetIntegerValueField(event, c.kCGScrollWheelEventDeltaAxis2));

        const new_event = c.CGEventCreateScrollWheelEvent(null, c.kCGScrollEventUnitLine, 2, -delta, -delta2);
        if (new_event != null) {
            skip_next = true;
            c.CGEventPost(c.kCGSessionEventTap, new_event);
            c.CFRelease(new_event);
        }
        return null;
    }

    return event;
}

fn readConfigFile(path: []const u8) ?[4096]u8 {
    const file = std.fs.openFileAbsolute(path, .{}) catch return null;
    defer file.close();
    var buf: [4096]u8 = undefined;
    const n = file.readAll(&buf) catch return null;
    // Zero out the rest so we can slice by finding the boundary
    @memset(buf[n..], 0);
    return buf;
}

fn parseConfig(allocator: std.mem.Allocator) Config {
    var config = Config{};

    // Try config paths in priority order:
    // 1. ./config.toml
    // 2. $KPK_CONFIG_DIR/mac-mouse/config.toml
    // 3. ~/.config/mac-mouse/config.toml
    const paths = [_]?[]const u8{
        if (std.fs.cwd().realpathAlloc(allocator, "config.toml") catch null) |p| p else null,
        if (std.posix.getenv("KPK_CONFIG_DIR")) |dir|
            (std.fmt.allocPrint(allocator, "{s}/mac-mouse/config.toml", .{dir}) catch null)
        else
            null,
        if (std.posix.getenv("HOME")) |home|
            (std.fmt.allocPrint(allocator, "{s}/.config/mac-mouse/config.toml", .{home}) catch null)
        else
            null,
    };
    defer for (&paths) |p| {
        if (p) |path| allocator.free(path);
    };

    var content: []const u8 = &.{};
    var buf: [4096]u8 = undefined;
    for (&paths) |p| {
        const path = p orelse continue;
        if (readConfigFile(path)) |b| {
            buf = b;
            content = std.mem.sliceTo(&buf, 0);
            std.debug.print("Config loaded from: {s}\n", .{path});
            break;
        }
    }

    var lines = std.mem.splitScalar(u8, content, '\n');
    while (lines.next()) |line| {
        const trimmed = std.mem.trim(u8, line, " \t\r");
        if (trimmed.len == 0 or trimmed[0] == '#') continue;

        if (std.mem.indexOf(u8, trimmed, "=")) |eq_pos| {
            const key = std.mem.trim(u8, trimmed[0..eq_pos], " \t");
            const value = std.mem.trim(u8, trimmed[eq_pos + 1 ..], " \t");

            if (std.mem.eql(u8, key, "reverse_mouse_scroll")) {
                config.reverse_mouse_scroll = std.mem.eql(u8, value, "true");
            }
        }
    }

    return config;
}

pub fn main() !void {
    var gpa: std.heap.GeneralPurposeAllocator(.{}) = .init;
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    const config = parseConfig(allocator);

    if (!config.reverse_mouse_scroll) {
        std.debug.print("Scroll reversal disabled in config. Exiting.\n", .{});
        return;
    }

    const event_mask: c.CGEventMask = @as(c.CGEventMask, 1) << @intCast(c.kCGEventScrollWheel);

    event_tap = c.CGEventTapCreate(
        c.kCGSessionEventTap,
        c.kCGHeadInsertEventTap,
        c.kCGEventTapOptionDefault,
        event_mask,
        &scrollCallback,
        null,
    );

    if (event_tap == null) {
        std.debug.print("Failed to create event tap.\n", .{});
        std.debug.print("Grant Accessibility permission: System Settings > Privacy & Security > Accessibility\n", .{});
        std.process.exit(1);
    }

    const run_loop_source = c.CFMachPortCreateRunLoopSource(c.kCFAllocatorDefault, event_tap, 0);
    c.CFRunLoopAddSource(c.CFRunLoopGetCurrent(), run_loop_source, c.kCFRunLoopCommonModes);
    c.CGEventTapEnable(event_tap, true);

    std.debug.print("mac-mouse running. Mouse wheel scroll is now reversed.\n", .{});
    std.debug.print("Trackpad scrolling is unchanged.\n", .{});
    std.debug.print("Press Ctrl+C to stop.\n", .{});

    c.CFRunLoopRun();
}
