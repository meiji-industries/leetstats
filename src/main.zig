const std = @import("std");
const builtin = @import("builtin");
const banner = @import("banner.zig");
const c = @import("libc");
const linux = std.os.linux;
const macos = builtin.os.tag == .macos;

// On Intel macOS the SDK redirects statfs to the 64-bit inode ABI. Zig's
// C translator omits that symbol alias, but does import the modern struct.
const statfs = if (macos and builtin.cpu.arch == .x86_64)
    @extern(*const fn ([*:0]const u8, *c.struct_statfs) callconv(.c) c_int, .{ .name = "statfs$INODE64" })
else
    c.statfs;

const version = "1.4.0";
const width = 70;
const bar_width = 12;
const percent_width = 5;

const help =
    \\Usage: leetstats [--hostname NAME] [--no-banner] [--compact] [--no-color]
    \\
    \\Print load, disk usage, RAM, swap, and uptime on Linux and macOS.
    \\  --hostname NAME  Use NAME in the hostname banner.
    \\  --no-banner      Print only system stats.
    \\  --compact        Use plain hostname text and three stats lines.
    \\  --no-color       Print without ANSI colors.
    \\  --version        Print the version.
    \\  --help           Show this help.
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
    if (macos) return macosMemoryUsage();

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

fn readSysctl(comptime T: type, name: [*:0]const u8) !T {
    var value: T = undefined;
    var size: usize = @sizeOf(T);
    if (c.sysctlbyname(name, &value, &size, null, 0) != 0 or size != @sizeOf(T)) return error.ReadSysctl;
    return value;
}

fn macosMemoryUsage() !Memory {
    const total = try readSysctl(u64, "hw.memsize");
    const swap = try readSysctl(c.struct_xsw_usage, "vm.swapusage");
    var stats: c.vm_statistics64_data_t = undefined;
    var count: c.mach_msg_type_number_t = @sizeOf(c.vm_statistics64_data_t) / @sizeOf(c.integer_t);
    const host = c.mach_host_self();
    if (c.host_statistics64(host, c.HOST_VM_INFO64, @ptrCast(&stats), &count) != c.KERN_SUCCESS) return error.ReadMemory;
    const page_size = c.getpagesize();
    if (page_size <= 0) return error.ReadPageSize;
    // Anonymous pages minus purgeable pages, plus wired and compressed memory.
    const pages = (@as(u64, stats.internal_page_count) -| stats.purgeable_count) + stats.wire_count + stats.compressor_page_count;
    return .{
        .ram = .{ .used = @min(total, pages * @as(u64, @intCast(page_size))), .total = total },
        .swap = .{ .used = swap.xsu_used, .total = swap.xsu_total },
    };
}

fn macosRootUsed() ?u64 {
    // APFS can share free blocks across volumes. Read the root volume's usage.
    var attributes = std.mem.zeroes(c.struct_attrlist);
    attributes.bitmapcount = c.ATTR_BIT_MAP_COUNT;
    attributes.volattr = c.ATTR_VOL_INFO | c.ATTR_VOL_SPACEUSED;
    var result: [12]u8 align(4) = undefined;
    if (c.getattrlist("/", &attributes, &result, result.len, 0) != 0) return null;
    const endian = builtin.cpu.arch.endian();
    if (std.mem.readInt(u32, result[0..4], endian) < result.len) return null;
    return std.mem.readInt(u64, result[4..12], endian);
}

fn uptimeSeconds() !u64 {
    if (macos) {
        var timebase: c.mach_timebase_info_data_t = undefined;
        if (c.mach_timebase_info(&timebase) != c.KERN_SUCCESS) return error.ReadUptime;
        const nanoseconds = @as(u128, c.mach_continuous_time()) * timebase.numer / timebase.denom;
        return @intCast(nanoseconds / std.time.ns_per_s);
    }
    var boot_clock: linux.timespec = undefined;
    if (linux.clock_gettime(.BOOTTIME, &boot_clock) != 0) return error.ReadUptime;
    return @intCast(boot_clock.sec);
}

fn uptime(buffer: []u8) ![]const u8 {
    const seconds = try uptimeSeconds();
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
    if (statfs("/", &fs) != 0) return error.ReadRoot;
    const block_size = if (macos) @max(fs.f_bsize, 512) else if (fs.f_frsize > 0) fs.f_frsize else fs.f_bsize;
    const used_from_blocks = (fs.f_blocks -| fs.f_bfree) *| block_size;
    const disk: Usage = .{
        .used = if (macos and used_from_blocks > 0) macosRootUsed() orelse used_from_blocks else used_from_blocks,
        .total = fs.f_blocks *| block_size,
    };
    // As in df, the percentage excludes space reserved from unprivileged users.
    const available = fs.f_bavail *| block_size;
    const disk_ratio = asFloat(disk.used) / asFloat(@max(disk.used +| available, 1));
    const disk_percent: u32 = @intFromFloat(@ceil(disk_ratio * 100));

    const memory = try memoryUsage();
    const ram_percent: u32 = @intFromFloat(@round(memory.ram.ratio() * 100));
    const swap_percent: u32 = @intFromFloat(@round(memory.swap.ratio() * 100));
    var times_buffer: [96]u8 = undefined;
    const times = try std.fmt.bufPrint(&times_buffer, "{d:.2} / {d:.2} / {d:.2}", .{ load[0], load[1], load[2] });
    var uptime_buffer: [48]u8 = undefined;
    const up = try uptime(&uptime_buffer);
    var header_buffer: [80]u8 = undefined;
    const title = try std.fmt.bufPrint(&header_buffer, "[ {s} ]", .{up});

    if (compact) {
        try writer.print("{s}\n", .{title});
        try writer.print("LOAD {s}\nDISK {d}%  ·  RAM {d}%  ·  SWAP ", .{ times, disk_percent, ram_percent });
        if (memory.swap.total == 0) {
            try writer.writeAll("off\n");
        } else {
            try writer.print("{d}%\n", .{swap_percent});
        }
        return;
    }

    try writer.print("{s}┌─{s}{s}{s}", .{ colors.teal, colors.yellow, title, colors.teal });
    try writer.splatBytesAll("─", (width - 3) -| title.len);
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
    try writer.print("{s}└", .{colors.teal});
    try writer.splatBytesAll("─", width - 2);
    try writer.print("┘{s}\n", .{colors.reset});
}

fn output(fd: c_int, text: []const u8) bool {
    var remaining = text;
    while (remaining.len != 0) {
        const written = c.write(fd, remaining.ptr, remaining.len);
        if (written <= 0) {
            if (std.posix.errno(written) == .INTR) continue;
            return false;
        }
        remaining = remaining[@intCast(written)..];
    }
    return true;
}

fn terminalWidth() usize {
    var dimensions: c.struct_winsize = undefined;
    if (c.ioctl(c.STDOUT_FILENO, c.TIOCGWINSZ, &dimensions) == 0 and dimensions.ws_col > 0) {
        return dimensions.ws_col;
    }
    return width;
}

fn shortHostname(buffer: *[256]u8) []const u8 {
    if (c.gethostname(buffer, buffer.len) != 0) return "";
    return std.mem.sliceTo(std.mem.sliceTo(buffer, 0), '.');
}

pub fn main(init: std.process.Init.Minimal) u8 {
    var args = init.args.iterate();
    _ = args.next();
    var compact = false;
    var no_color = false;
    var no_banner = false;
    var hostname: ?[]const u8 = null;
    while (args.next()) |arg| {
        if (std.mem.eql(u8, arg, "--compact")) {
            compact = true;
        } else if (std.mem.eql(u8, arg, "--no-color")) {
            no_color = true;
        } else if (std.mem.eql(u8, arg, "--no-banner")) {
            no_banner = true;
        } else if (std.mem.eql(u8, arg, "--hostname")) {
            hostname = args.next() orelse "";
        } else if (std.mem.startsWith(u8, arg, "--hostname=")) {
            hostname = arg["--hostname=".len..];
        } else if (std.mem.eql(u8, arg, "--help") or std.mem.eql(u8, arg, "-h")) {
            return if (output(c.STDOUT_FILENO, help)) 0 else 1;
        } else if (std.mem.eql(u8, arg, "--version")) {
            return if (output(c.STDOUT_FILENO, "leetstats " ++ version ++ "\n")) 0 else 1;
        } else {
            _ = output(c.STDERR_FILENO, "leetstats: unknown option (see --help)\n");
            return 2;
        }
    }
    if (hostname) |name| {
        if (name.len == 0 or name.len > 253 or std.mem.startsWith(u8, name, "--")) {
            _ = output(c.STDERR_FILENO, "leetstats: --hostname needs a name of 1 to 253 bytes\n");
            return 2;
        }
    }

    const tty = c.isatty(c.STDOUT_FILENO) != 0;
    const term = c.getenv("TERM");
    const dumb = term != null and std.mem.eql(u8, std.mem.span(term), "dumb");
    const columns = if (tty) terminalWidth() else width;
    compact = compact or columns < width;
    const color = tty and !dumb and !no_color and c.getenv("NO_COLOR") == null;
    const colors: Palette = if (color) .color else .{};

    var buffer: [16 * 1024]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    if (!no_banner and (tty or hostname != null)) {
        var local_name: [256]u8 = @splat(0);
        banner.draw(&writer, hostname orelse shortHostname(&local_name), .{
            .columns = @min(columns, width),
            .graphics = !compact and (!tty or !dumb),
            .color = color,
        }) catch return 1;
    }
    render(&writer, compact, colors) catch |err| {
        var message: [128]u8 = undefined;
        const text = std.fmt.bufPrint(&message, "leetstats: {s}\n", .{@errorName(err)}) catch unreachable;
        _ = output(c.STDERR_FILENO, text);
        return 1;
    };
    return if (output(c.STDOUT_FILENO, writer.buffered())) 0 else 1;
}
