const std = @import("std");
const sidebar = @import("vocs_sidebar");

const labels = [_][]const u8{ "Guide", "Install", "Build", "Publish" };

fn label(id: ?usize) []const u8 {
    return if (id) |i| labels[i] else "-";
}

pub fn main(init: std.process.Init) !u8 {
    const config: sidebar.Config = .{ .routes = &.{
        .{ .key = "/guide", .items = &.{
            .{ .id = 0, .link = "/guide", .items = &.{
                .{ .id = 1, .link = "/guide/install" },
                .{ .id = 2, .link = "/guide/build" },
                .{ .id = 3, .link = "/guide/publish" },
            } },
        } },
    } };
    const path = "/guide/install";
    const nav = sidebar.resolve(init.gpa, config, path, .{ .nodes = 4 }) catch |err| {
        std.debug.print("{s}\n", .{@errorName(err)});
        return 2;
    };
    defer nav.deinit();

    const line = try std.fmt.allocPrint(init.gpa, "{s} < {s} > {s}\n", .{
        label(nav.prev), label(nav.current), label(nav.next),
    });
    defer init.gpa.free(line);
    try std.Io.File.stdout().writeStreamingAll(init.io, line);
    return 0;
}
