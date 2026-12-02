const std = @import("std");
const c = @import("libc");
const linux = std.os.linux;

const version = "1.1.0";
const width = 70;
const bar_width = 12;
const percent_width = 5;

const help =
    \\Usage: sys-status [--compact] [--no-color]
    \\
    \\Print Linux load, disk usage, RAM, swap, process count, and uptime.
    \\  --compact   Print a three-line summary.
    \\  --no-color  Print without ANSI colors.
    \\  --version   Print the version.
    \\  --help      Show this help.
    \\
;

const Palette = struct {
    teal: []const u8 = "",
    cyan: []const u8 = "",
    gray: []const u8 = "",
    yellow: []const u8 = "",
    reset: []const u8 = "",

    const color: Palette = .{
        .teal = "\x1b[38;2;0;170;170m",
        .cyan = "\x1b[38;2;85;255;255m",
        .gray = "\x1b[38;2;135;135;135m",
        .yellow = "\x1b[38;2;255;255;85m",
        .reset = "\x1b[0m",
    };
};

const Usage = struct {
    used: u64,
    total: u64,

    fn ratio(self: Usage) f64 {
        return asFloat(self.used) / asFloat(@max(self.total, 1));
    }

    fn format(self: Usage, buffer: []u8) ![]const u8 {
        var used_buffer: [32]u8 = undefined;
        var total_buffer: [32]u8 = undefined;
        return std.fmt.bufPrint(buffer, "{s} / {s}", .{
            try sizeText(&used_buffer, self.used),
            try sizeText(&total_buffer, self.total),
        });
    }
};

const Memory = struct { ram: Usage, swap: Usage };

fn asFloat(value: anytype) f64 {
    return @floatFromInt(value);
}

fn sizeText(buffer: []u8, size: u64) ![]const u8 {
    const units = [_][]const u8{ "KiB", "MiB", "GiB", "TiB", "PiB", "EiB" };
    var unit: usize = units.len - 1;
    while (unit > 0 and size < @as(u64, 1) << @intCast((unit + 1) * 10)) unit -= 1;
    const value = asFloat(size) / asFloat(@as(u64, 1) << @intCast((unit + 1) * 10));
    return if (unit == 0)
        std.fmt.bufPrint(buffer, "{d:.0} {s}", .{ value, units[unit] })
    else
        std.fmt.bufPrint(buffer, "{d:.1} {s}", .{ value, units[unit] });
}

fn memoryUsage() !Memory {
    const file = c.fopen("/proc/meminfo", "r") orelse return error.OpenMeminfo;
    defer _ = c.fclose(file);
    var buffer: [4096]u8 = undefined;
    const length = c.fread(&buffer, 1, buffer.len, file);
    if (c.ferror(file) != 0) return error.ReadMeminfo;

    const Key = enum { MemTotal, MemAvailable, SwapTotal, SwapFree };
    var sizes: [std.meta.fieldNames(Key).len]?u64 = @splat(null);
    var lines = std.mem.splitScalar(u8, buffer[0..length], '\n');
    while (lines.next()) |line| {
        const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
        const key = std.meta.stringToEnum(Key, line[0..colon]) orelse continue;
        var words = std.mem.tokenizeAny(u8, line[colon + 1 ..], " \t");
        const kibibytes = words.next() orelse return error.InvalidMeminfo;
        sizes[@backingInt(key)] = try std.fmt.parseInt(u64, kibibytes, 10) *| 1024;
    }
    const ram = sizes[@backingInt(Key.MemTotal)] orelse return error.MissingMemTotal;
    const available = sizes[@backingInt(Key.MemAvailable)] orelse return error.MissingMemAvailable;
    const swap = sizes[@backingInt(Key.SwapTotal)] orelse return error.MissingSwapTotal;
    const swap_free = sizes[@backingInt(Key.SwapFree)] orelse return error.MissingSwapFree;
    return .{
        .ram = .{ .used = ram -| available, .total = ram },
        .swap = .{ .used = swap -| swap_free, .total = swap },
    };
}

fn processCount() !usize {
    const proc = c.opendir("/proc") orelse return error.OpenProc;
    defer _ = c.closedir(proc);
    var count: usize = 0;
    while (c.readdir(proc)) |entry| {
        const name = std.mem.sliceTo(&entry.*.d_name, 0);
        for (name) |byte| {
            if (byte < '0' or byte > '9') break;
        } else {
            count += 1;
        }
    }
    return count;
}

fn uptime(buffer: []u8) ![]const u8 {
    var boot_clock: linux.timespec = undefined;
    if (linux.clock_gettime(.BOOTTIME, &boot_clock) != 0) return error.ReadUptime;
    const seconds: u64 = @intCast(boot_clock.sec);
    const days = seconds / 86_400;
    const hours = seconds / 3_600 % 24;
    const minutes = seconds / 60 % 60;
    if (days > 0) return std.fmt.bufPrint(buffer, "{d}d {d}h {d}m", .{ days, hours, minutes });
    if (hours > 0) return std.fmt.bufPrint(buffer, "{d}h {d}m", .{ hours, minutes });
    if (minutes > 0) return std.fmt.bufPrint(buffer, "{d}m {d}s", .{ minutes, seconds % 60 });
    return std.fmt.bufPrint(buffer, "{d}s", .{seconds});
}

fn row(writer: *std.Io.Writer, colors: Palette, label: []const u8, value: []const u8, ratio: ?f64, percent: ?u32) !void {
    try writer.print("{s}│{s} {s}{s: <7}{s} ", .{ colors.teal, colors.reset, colors.cyan, label, colors.reset });
    if (percent) |reading| {
        try writer.print("{d: >3}% ", .{reading});
    } else {
        try writer.splatByteAll(' ', percent_width);
    }
    if (ratio) |reading| {
        const filled: usize = @intFromFloat(@ceil(@min(reading, 1) * bar_width));
        if (filled > 0) {
            try writer.writeAll(if (reading >= 0.85) colors.yellow else colors.cyan);
            try writer.splatBytesAll("▓", filled);
        }
        try writer.writeAll(colors.teal);
        try writer.splatBytesAll("░", bar_width - filled);
    } else {
        try writer.writeAll(colors.gray);
        try writer.splatBytesAll("·", bar_width);
    }
    const value_columns = try std.unicode.utf8CountCodepoints(value);
    try writer.print("{s}  {s}", .{ colors.reset, value });
    try writer.splatByteAll(' ', (width - bar_width - percent_width - 16) -| value_columns);
    try writer.print("   {s}│{s}\n", .{ colors.teal, colors.reset });
}

fn render(writer: *std.Io.Writer, compact: bool, colors: Palette) !void {
    var load: [3]f64 = undefined;
    if (c.getloadavg(&load, load.len) != load.len) return error.ReadLoad;
    const cpus = @max(c.sysconf(c._SC_NPROCESSORS_ONLN), 1);

    var fs: c.struct_statfs = undefined;
    if (c.statfs("/", &fs) != 0) return error.ReadRoot;
    const block_size = if (fs.f_frsize > 0) fs.f_frsize else fs.f_bsize;
    const disk: Usage = .{
        .used = (fs.f_blocks -| fs.f_bfree) *| block_size,
        .total = fs.f_blocks *| block_size,
    };
    // As in df, the percentage excludes space reserved from unprivileged users.
    const available = fs.f_bavail *| block_size;
    const disk_ratio = asFloat(disk.used) / asFloat(@max(disk.used +| available, 1));
    const disk_percent: u32 = @intFromFloat(@ceil(disk_ratio * 100));

    const memory = try memoryUsage();
    const ram_percent: u32 = @intFromFloat(@round(memory.ram.ratio() * 100));
    const swap_percent: u32 = @intFromFloat(@round(memory.swap.ratio() * 100));
    const processes = try processCount();

    var times_buffer: [96]u8 = undefined;
    const times = try std.fmt.bufPrint(&times_buffer, "{d:.2} / {d:.2} / {d:.2}", .{ load[0], load[1], load[2] });
    var uptime_buffer: [48]u8 = undefined;
    const up = try uptime(&uptime_buffer);

    if (compact) {
        try writer.print("LOAD {s}\nDISK {d}%  ·  RAM {d}%  ·  SWAP ", .{ times, disk_percent, ram_percent });
        if (memory.swap.total == 0) {
            try writer.writeAll("off\n");
        } else {
            try writer.print("{d}%\n", .{swap_percent});
        }
        try writer.print("PROCS {d}  ·  UPTIME {s}\n", .{ processes, up });
        return;
    }

    const title = "[ SYS STATUS ]";
    try writer.print("{s}┌─{s}{s}{s}", .{ colors.teal, colors.yellow, title, colors.teal });
    try writer.splatBytesAll("─", width - title.len - 3);
    try writer.print("┐{s}\n", .{colors.reset});

    var value: [128]u8 = undefined;
    try row(writer, colors, "LOAD", try std.fmt.bufPrint(&value, "{s}   •   {d} CPUs", .{ times, cpus }), load[0] / asFloat(cpus), null);
    try row(writer, colors, "DISK", try disk.format(&value), disk_ratio, disk_percent);
    try row(writer, colors, "RAM", try memory.ram.format(&value), memory.ram.ratio(), ram_percent);
    if (memory.swap.total == 0) {
        try row(writer, colors, "SWAP", "off", null, null);
    } else {
        try row(writer, colors, "SWAP", try memory.swap.format(&value), memory.swap.ratio(), swap_percent);
    }
    try row(writer, colors, "PROCS", try std.fmt.bufPrint(&value, "{d}", .{processes}), null, null);
    try row(writer, colors, "UPTIME", up, null, null);
    try writer.print("{s}└", .{colors.teal});
    try writer.splatBytesAll("─", width - 2);
    try writer.print("┘{s}\n", .{colors.reset});
}

fn output(stream: *c.FILE, text: []const u8) bool {
    return c.fwrite(text.ptr, 1, text.len, stream) == text.len and c.fflush(stream) == 0;
}

pub fn main(init: std.process.Init.Minimal) u8 {
    var args = init.args.iterate();
    _ = args.next();
    var compact = false;
    var no_color = false;
    while (args.next()) |arg| {
        if (std.mem.eql(u8, arg, "--compact")) {
            compact = true;
        } else if (std.mem.eql(u8, arg, "--no-color")) {
            no_color = true;
        } else if (std.mem.eql(u8, arg, "--help") or std.mem.eql(u8, arg, "-h")) {
            return if (output(c.stdout.?, help)) 0 else 1;
        } else if (std.mem.eql(u8, arg, "--version")) {
            return if (output(c.stdout.?, "sys-status " ++ version ++ "\n")) 0 else 1;
        } else {
            _ = output(c.stderr.?, "sys-status: unknown option (see --help)\n");
            return 2;
        }
    }

    const tty = c.isatty(c.STDOUT_FILENO) != 0;
    const term = c.getenv("TERM");
    const dumb = term != null and std.mem.eql(u8, std.mem.span(term), "dumb");
    if (tty) {
        var dimensions: c.struct_winsize = undefined;
        if (c.ioctl(c.STDOUT_FILENO, c.TIOCGWINSZ, &dimensions) == 0 and dimensions.ws_col > 0 and dimensions.ws_col < width) {
            compact = true;
        }
    }
    const colors: Palette = if (tty and !dumb and !no_color and c.getenv("NO_COLOR") == null) .color else .{};

    var buffer: [4096]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    render(&writer, compact, colors) catch |err| {
        var message: [128]u8 = undefined;
        const text = std.fmt.bufPrint(&message, "sys-status: {s}\n", .{@errorName(err)}) catch unreachable;
        _ = output(c.stderr.?, text);
        return 1;
    };
    return if (output(c.stdout.?, writer.buffered())) 0 else 1;
}
