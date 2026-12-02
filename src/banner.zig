const std = @import("std");

pub const Options = struct {
    columns: usize,
    graphics: bool,
    color: bool,
};

const row_count = 5;
const max_glyph_width = 10;
const first_character = '!';
const last_character = '~';
const offsets_start = 45;
const glyph_data_start = 233;
const spacing = 1;
const font = @embedFile("body-count-c.tdf");

const Cell = struct {
    character: u8 = ' ',
    color: u8 = 0,
};

const Glyph = struct {
    columns: usize = 0,
    rows: [row_count][max_glyph_width]Cell = @splat(@splat(.{})),
};

fn decodeGlyph(character: u8) Glyph {
    const offset = offsets_start + 2 * @as(usize, character - first_character);
    const glyph_offset = std.mem.readInt(u16, font[offset..][0..2], .little);
    if (glyph_offset == 0xffff) return .{};
    var pos = glyph_data_start + @as(usize, glyph_offset);
    var result: Glyph = .{ .columns = font[pos] };
    pos += 2;
    var row: usize = 0;
    var col: usize = 0;
    while (font[pos] != 0) {
        const code = font[pos];
        pos += 1;
        if (code == '\r') {
            row += 1;
            col = 0;
        } else {
            result.rows[row][col] = .{ .character = if (code < ' ') ' ' else code, .color = font[pos] };
            pos += 1;
            col += 1;
        }
    }
    return result;
}

const glyphs = blk: {
    @setEvalBranchQuota(100_000);
    var result: [last_character - first_character + 1]Glyph = undefined;
    for (&result, first_character..) |*glyph, character| glyph.* = decodeGlyph(@intCast(character));
    break :blk result;
};

fn normalize(character: u8) u8 {
    return switch (std.ascii.toUpper(character)) {
        'A'...'Z', '0'...'9', '-', '_', '.', ' ', '?' => |upper| upper,
        else => '?',
    };
}

const space: Glyph = .{ .columns = 4 };

fn glyphFor(character: u8) *const Glyph {
    if (character == ' ') return &space;
    const result = &glyphs[character - first_character];
    return if (result.columns == 0) &glyphs['?' - first_character] else result;
}

const palette = [16][3]u8{
    .{ 0, 0, 0 },     .{ 0, 0, 170 },    .{ 0, 170, 0 },    .{ 0, 170, 170 },
    .{ 170, 0, 0 },   .{ 170, 0, 170 },  .{ 170, 85, 0 },   .{ 170, 170, 170 },
    .{ 85, 85, 85 },  .{ 85, 85, 255 },  .{ 85, 255, 85 },  .{ 85, 255, 255 },
    .{ 255, 85, 85 }, .{ 255, 85, 255 }, .{ 255, 255, 85 }, .{ 255, 255, 255 },
};

fn writeCell(writer: *std.Io.Writer, character: u8) !void {
    switch (character) {
        ' '...'~' => try writer.writeByte(character),
        0xb0 => try writer.writeAll("░"),
        0xb1 => try writer.writeAll("▒"),
        0xb2 => try writer.writeAll("▓"),
        0xdb => try writer.writeAll("█"),
        0xdc => try writer.writeAll("▄"),
        0xdd => try writer.writeAll("▌"),
        0xde => try writer.writeAll("▐"),
        0xdf => try writer.writeAll("▀"),
        else => try writer.writeByte(' '),
    }
}

pub fn draw(writer: *std.Io.Writer, hostname: []const u8, options: Options) !void {
    if (hostname.len == 0) return;
    var columns = (hostname.len - 1) * spacing;
    for (hostname) |letter| columns += glyphFor(normalize(letter)).columns;
    if (!options.graphics or columns > options.columns) {
        for (hostname) |letter| try writer.writeByte(normalize(letter));
        try writer.writeAll("\n\n");
        return;
    }

    for (0..row_count) |row| {
        var cells: [70]Cell = @splat(.{});
        var cursor: usize = 0;
        for (hostname, 0..) |letter, index| {
            if (index > 0) cursor += spacing;
            const glyph = glyphFor(normalize(letter));
            @memcpy(cells[cursor..][0..glyph.columns], glyph.rows[row][0..glyph.columns]);
            cursor += glyph.columns;
        }
        while (cursor > 0 and cells[cursor - 1].character == ' ' and cells[cursor - 1].color == 0) cursor -= 1;

        var previous_color: ?u8 = null;
        for (cells[0..cursor]) |cell| {
            if (options.color and previous_color != cell.color) {
                const fg = palette[cell.color & 15];
                const bg = palette[cell.color >> 4];
                try writer.print("\x1b[38;2;{d};{d};{d}m\x1b[48;2;{d};{d};{d}m", .{
                    fg[0], fg[1], fg[2], bg[0], bg[1], bg[2],
                });
                previous_color = cell.color;
            }
            try writeCell(writer, cell.character);
        }
        if (options.color) try writer.writeAll("\x1b[0m");
        try writer.writeByte('\n');
    }
    try writer.writeByte('\n');
}

test "Body Count C preserves the original Go glyphs" {
    var buffer: [1024]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buffer);
    try draw(&writer, "Go", .{ .columns = 70, .graphics = true, .color = false });
    try std.testing.expectEqualStrings(
        "▀▀▀▀▀█░▒ ▄██▀▀██▄\n" ++
            "▓▒░▐▌▀▀▀ ▀▀▀▐▌███\n" ++
            "▒░█ ▄▄▄▄ ▓▒░▐▌██░\n" ++
            "░██  ▒░  ▒░█▐▌█░▒\n" ++
            "▀██▄▄███ ▀██▄▄░▒▀\n\n",
        writer.buffered(),
    );
}
