const std = @import("std");

pub const Options = struct {
    columns: usize,
    graphics: bool,
    color: bool,
};

// Original 5×7 block letters. Two vertical pixels fit in one terminal cell.
const Glyph = [7]u5;
const rows = [_]usize{ 0, 0, 1, 2, 3, 3, 4, 5, 6 };
const glyph_columns = 7;

fn glyph(letter: u8) Glyph {
    return switch (letter) {
        'A' => .{ 0b01110, 0b11011, 0b11011, 0b11111, 0b11011, 0b11011, 0b11011 },
        'B' => .{ 0b11110, 0b11011, 0b11011, 0b11110, 0b11011, 0b11011, 0b11110 },
        'C' => .{ 0b01111, 0b11000, 0b11000, 0b11000, 0b11000, 0b11000, 0b01111 },
        'D' => .{ 0b11110, 0b11011, 0b11011, 0b11011, 0b11011, 0b11011, 0b11110 },
        'E' => .{ 0b11111, 0b11000, 0b11000, 0b11110, 0b11000, 0b11000, 0b11111 },
        'F' => .{ 0b11111, 0b11000, 0b11000, 0b11110, 0b11000, 0b11000, 0b11000 },
        'G' => .{ 0b01111, 0b11000, 0b11000, 0b11011, 0b11011, 0b11011, 0b01111 },
        'H' => .{ 0b11011, 0b11011, 0b11011, 0b11111, 0b11011, 0b11011, 0b11011 },
        'I' => .{ 0b11111, 0b01110, 0b01110, 0b01110, 0b01110, 0b01110, 0b11111 },
        'J' => .{ 0b00111, 0b00011, 0b00011, 0b00011, 0b11011, 0b11011, 0b01110 },
        'K' => .{ 0b11011, 0b11011, 0b11110, 0b11100, 0b11110, 0b11011, 0b11011 },
        'L' => .{ 0b11000, 0b11000, 0b11000, 0b11000, 0b11000, 0b11000, 0b11111 },
        'M' => .{ 0b10001, 0b11011, 0b11111, 0b10101, 0b11011, 0b11011, 0b11011 },
        'N' => .{ 0b11001, 0b11001, 0b11101, 0b11111, 0b11011, 0b11011, 0b11001 },
        'O' => .{ 0b01110, 0b11011, 0b11011, 0b11011, 0b11011, 0b11011, 0b01110 },
        'P' => .{ 0b11110, 0b11011, 0b11011, 0b11110, 0b11000, 0b11000, 0b11000 },
        'Q' => .{ 0b01110, 0b11011, 0b11011, 0b11011, 0b11111, 0b01110, 0b00011 },
        'R' => .{ 0b11110, 0b11011, 0b11011, 0b11110, 0b11100, 0b11010, 0b11011 },
        'S' => .{ 0b01111, 0b11000, 0b11000, 0b01110, 0b00011, 0b00011, 0b11110 },
        'T' => .{ 0b11111, 0b01110, 0b01110, 0b01110, 0b01110, 0b01110, 0b01110 },
        'U' => .{ 0b11011, 0b11011, 0b11011, 0b11011, 0b11011, 0b11011, 0b01110 },
        'V' => .{ 0b11011, 0b11011, 0b11011, 0b11011, 0b01010, 0b01110, 0b00100 },
        'W' => .{ 0b11011, 0b11011, 0b11011, 0b10101, 0b11111, 0b11011, 0b10001 },
        'X' => .{ 0b11011, 0b11011, 0b01110, 0b00100, 0b01110, 0b11011, 0b11011 },
        'Y' => .{ 0b11011, 0b11011, 0b01010, 0b01110, 0b01110, 0b01110, 0b01110 },
        'Z' => .{ 0b11111, 0b00011, 0b00110, 0b01100, 0b11000, 0b11000, 0b11111 },
        '0' => .{ 0b01110, 0b11011, 0b11011, 0b11111, 0b11011, 0b11011, 0b01110 },
        '1' => .{ 0b00110, 0b01110, 0b00110, 0b00110, 0b00110, 0b00110, 0b01111 },
        '2' => .{ 0b01110, 0b11011, 0b00011, 0b00110, 0b01100, 0b11000, 0b11111 },
        '3' => .{ 0b11110, 0b00011, 0b00011, 0b01110, 0b00011, 0b00011, 0b11110 },
        '4' => .{ 0b11011, 0b11011, 0b11011, 0b11111, 0b00011, 0b00011, 0b00011 },
        '5' => .{ 0b11111, 0b11000, 0b11000, 0b11110, 0b00011, 0b00011, 0b11110 },
        '6' => .{ 0b01111, 0b11000, 0b11000, 0b11110, 0b11011, 0b11011, 0b01110 },
        '7' => .{ 0b11111, 0b00011, 0b00011, 0b00110, 0b01100, 0b01100, 0b01100 },
        '8' => .{ 0b01110, 0b11011, 0b11011, 0b01110, 0b11011, 0b11011, 0b01110 },
        '9' => .{ 0b01110, 0b11011, 0b11011, 0b01111, 0b00011, 0b00011, 0b11110 },
        '-' => .{ 0, 0, 0, 0b11111, 0, 0, 0 },
        '_' => .{ 0, 0, 0, 0, 0, 0, 0b11111 },
        '.' => .{ 0, 0, 0, 0, 0, 0, 0b00110 },
        ' ' => @splat(0),
        else => .{ 0b01110, 0b11011, 0b00011, 0b00110, 0b00110, 0, 0b00110 },
    };
}

const Ink = enum {
    clear,
    cyan,
    teal,
    amber,

    fn escapes(self: Ink, background: bool) []const u8 {
        return switch (self) {
            .clear => if (background) "\x1b[49m" else "\x1b[39m",
            .cyan => if (background) "\x1b[48;2;85;255;255m" else "\x1b[38;2;85;255;255m",
            .teal => if (background) "\x1b[48;2;0;170;170m" else "\x1b[38;2;0;170;170m",
            .amber => if (background) "\x1b[48;2;255;255;85m" else "\x1b[38;2;255;255;85m",
        };
    }
};

fn filled(shape: Glyph, x: usize, y: usize) bool {
    return x < 5 and y < rows.len and shape[rows[y]] & (@as(u5, 1) << @intCast(4 - x)) != 0;
}

fn pixel(shape: Glyph, x: usize, y: usize, color: bool) Ink {
    if (filled(shape, x, y)) return if (x < 2 or y < 2) .cyan else .teal;
    if (color and x > 0 and y > 0 and filled(shape, x - 1, y - 1)) return .amber;
    return .clear;
}

fn normalize(letter: u8) u8 {
    return switch (std.ascii.toUpper(letter)) {
        'A'...'Z', '0'...'9', '-', '_', '.', ' ', '?' => |upper| upper,
        else => '?',
    };
}

pub fn draw(writer: *std.Io.Writer, hostname: []const u8, options: Options) !void {
    if (hostname.len == 0) return;
    if (!options.graphics or hostname.len > options.columns / glyph_columns) {
        for (hostname) |letter| try writer.writeByte(normalize(letter));
        try writer.writeAll("\n\n");
        return;
    }

    for (0..5) |row| {
        var foreground: Ink = .clear;
        var background: Ink = .clear;
        for (hostname, 0..) |letter, index| {
            const shape = glyph(normalize(letter));
            for (0..glyph_columns) |column| {
                // Leave no trailing spacer on the last letter.
                if (index == hostname.len - 1 and column == glyph_columns - 1) break;
                const top = pixel(shape, column, row * 2, options.color);
                const bottom = pixel(shape, column, row * 2 + 1, options.color);
                const character: []const u8 = if (top == .clear and bottom == .clear)
                    " "
                else if (top == .clear)
                    "▄"
                else if (bottom == .clear or (options.color and top != bottom))
                    "▀"
                else
                    "█";
                const fg = if (top == .clear) bottom else top;
                const bg: Ink = if (top != .clear and bottom != .clear and top != bottom) bottom else .clear;
                if (options.color and fg != foreground) try writer.writeAll(fg.escapes(false));
                if (options.color and bg != background) try writer.writeAll(bg.escapes(true));
                foreground = fg;
                background = bg;
                try writer.writeAll(character);
            }
        }
        if (options.color) try writer.writeAll("\x1b[0m");
        try writer.writeByte('\n');
    }
    try writer.writeByte('\n');
}
