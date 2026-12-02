const std = @import("std");
const builtin = @import("builtin");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{
        .default_target = if (builtin.os.tag == .macos) .{} else .{ .os_tag = .linux, .abi = .musl },
    });
    const optimize = b.standardOptimizeOption(.{});
    const macos = target.result.os.tag == .macos;
    const libc = b.addTranslateC(.{
        .root_source_file = b.path("src/libc.h"),
        .target = target,
        .optimize = optimize,
    });
    if (macos) {
        const sdk = b.option([]const u8, "macos-sdk", "Path to the macOS SDK") orelse
            @panic("pass -Dmacos-sdk=\"$(xcrun --show-sdk-path)\" when building for macOS");
        libc.addSystemIncludePath(.{ .cwd_relative = b.pathJoin(&.{ sdk, "usr", "include" }) });
    }

    const exe = b.addExecutable(.{
        .name = "sys-status",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "libc", .module = libc.createModule() }},
        }),
        .linkage = if (macos) .dynamic else .static,
    });
    b.installArtifact(exe);
}
