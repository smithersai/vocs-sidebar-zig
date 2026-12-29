const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const lib = b.addModule("vocs_sidebar", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    const tests = b.addTest(.{ .root_module = lib });
    b.step("test", "Check sidebar navigation").dependOn(&b.addRunArtifact(tests).step);

    const bridge = b.addExecutable(.{
        .name = "sidebar-jsonl",
        .root_module = b.createModule(.{
            .root_source_file = b.path("tests/bridge.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "vocs_sidebar", .module = lib }},
        }),
    });
    b.step("bridge", "Build the Vocs reference test driver").dependOn(&b.addInstallArtifact(bridge, .{}).step);
}
