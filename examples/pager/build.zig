const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const dep = b.dependency("vocs_sidebar", .{ .target = target, .optimize = optimize });
    const exe = b.addExecutable(.{
        .name = "pager",
        .root_module = b.createModule(.{
            .root_source_file = b.path("main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "vocs_sidebar", .module = dep.module("vocs_sidebar") }},
        }),
    });
    b.installArtifact(exe);
}
