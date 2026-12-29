const std = @import("std");
const t = std.testing;
const sidebar = @import("root.zig");
const Item = sidebar.Item;
const Config = sidebar.Config;
const resolve = sidebar.resolve;
const max: sidebar.Limits = .{};

fn leaf(id: usize, link: []const u8) Item {
    return .{ .id = id, .link = link };
}

fn section(id: usize, items: []const Item) Item {
    return .{ .id = id, .items = items };
}

fn empty(config: Config, path: []const u8) !void {
    const nav = try resolve(t.allocator, config, path, .{ .nodes = 0, .depth = 0 });
    defer nav.deinit();
    try t.expect(nav.key == null);
    try t.expect(nav.back_link == null);
    try t.expect(nav.groups.len == 0 and nav.flat.len == 0);
    try t.expect(nav.prev == null and nav.current == null and nav.next == null);
    try t.expect(!nav.condensed);
}

test "absent, unmatched and empty inputs return empty navigation" {
    try empty(.none, "/");
    try empty(.{ .items = &.{} }, "");
    try empty(.{ .routes = &.{} }, "/");
    try empty(.{ .routes = &.{.{ .key = "", .items = &.{leaf(2, "/")} }} }, "/");
    const config: Config = .{ .routes = &.{.{ .key = "/api/", .back_link = true, .items = &.{leaf(5, "/api")} }} };
    for ([_][]const u8{ "/apiary", "/API", "/api?x", "/api#x", "/ap", "api" }) |path| try empty(config, path);
}

test "match the longest original prefix with one optional trailing slash" {
    const config: Config = .{ .routes = &.{
        .{ .key = "/api", .items = &.{leaf(7, "/api")} },
        .{ .key = "/api/", .items = &.{leaf(8, "/api")}, .back_link = false },
        .{ .key = "/api//", .items = &.{leaf(9, "/api/")} },
        .{ .key = "/api/東京/", .items = &.{}, .back_link = true },
        .{ .key = "/", .items = &.{leaf(10, "/")} },
    } };
    const Case = struct { path: []const u8, key: []const u8, back: ?bool, expected: []const usize };
    const cases = [_]Case{
        .{ .path = "/api", .key = "/api/", .back = false, .expected = &.{8} },
        .{ .path = "/api/v1", .key = "/api/", .back = false, .expected = &.{8} },
        .{ .path = "/api/", .key = "/api//", .back = null, .expected = &.{9} },
        .{ .path = "/api//v1", .key = "/api//", .back = null, .expected = &.{9} },
        .{ .path = "/api/東京", .key = "/api/東京/", .back = true, .expected = &.{} },
        .{ .path = "/api/東京/📜", .key = "/api/東京/", .back = true, .expected = &.{} },
        .{ .path = "/apiary", .key = "/", .back = null, .expected = &.{10} },
        .{ .path = "", .key = "/", .back = null, .expected = &.{10} },
    };
    for (cases) |case| {
        const nav = try resolve(t.allocator, config, case.path, .{});
        defer nav.deinit();
        try t.expectEqualStrings(case.key, nav.key.?);
        try t.expectEqual(case.back, nav.back_link);
        try t.expectEqualSlices(usize, case.expected, nav.flat);
    }
    try empty(config, "relative");
}

test "group only adjacent root leaves and keep linked parents ahead of descendants" {
    const items = [_]Item{
        leaf(91, "/start"),
        .{ .id = 52 },
        section(13, &.{}),
        .{ .id = 62, .link = "/guide", .items = &.{
            leaf(14, "/install"),
            section(3, &.{ leaf(0, "/build"), leaf(53, "https://example.org") }),
            leaf(83, ""),
        } },
        leaf(12, " "),
        leaf(2, "/end"),
        section(11, &.{leaf(9, "/after")}),
    };
    const nav = try resolve(t.allocator, .{ .items = &items }, "/build", .{});
    defer nav.deinit();
    try t.expect(nav.key == null and nav.back_link == null);
    try t.expectEqual(5, nav.groups.len);
    try t.expectEqual(2, nav.groups[0].loose.len);
    try t.expect(nav.groups[0].loose.ptr == items[0..2].ptr);
    try t.expectEqual(13, nav.groups[1].original);
    try t.expectEqual(62, nav.groups[2].original);
    try t.expectEqual(2, nav.groups[3].loose.len);
    try t.expect(nav.groups[3].loose.ptr == items[4..6].ptr);
    try t.expectEqual(11, nav.groups[4].original);
    try t.expectEqualSlices(usize, &.{ 91, 62, 14, 0, 53, 12, 2, 9 }, nav.flat);
    try t.expectEqual(14, nav.prev.?);
    try t.expectEqual(0, nav.current.?);
    try t.expectEqual(53, nav.next.?);
}

test "first exact duplicate wins and a miss points at the first link" {
    const config: Config = .{ .items = &.{
        .{ .id = 5 },
        leaf(23, ""),
        leaf(12, "/a"),
        leaf(17, "/a#intro"),
        leaf(2, "/a"),
        leaf(3, "/a?x=1"),
        leaf(40, "/é"),
    } };
    const Case = struct { path: []const u8, prev: ?usize, current: ?usize, next: ?usize };
    const cases = [_]Case{
        .{ .path = "/a", .prev = null, .current = 12, .next = 17 },
        .{ .path = "/a#intro", .prev = 12, .current = 17, .next = 2 },
        .{ .path = "/a?x=1", .prev = 2, .current = 3, .next = 40 },
        .{ .path = "/é", .prev = 3, .current = 40, .next = null },
        .{ .path = "/e\u{301}", .prev = null, .current = null, .next = 12 },
        .{ .path = "/a/", .prev = null, .current = null, .next = 12 },
        .{ .path = "", .prev = null, .current = null, .next = 12 },
    };
    for (cases) |case| {
        const nav = try resolve(t.allocator, config, case.path, .{});
        defer nav.deinit();
        try t.expectEqual(case.prev, nav.prev);
        try t.expectEqual(case.current, nav.current);
        try t.expectEqual(case.next, nav.next);
    }
}

test "only depth two and deeper count, including empty and unlinked sections" {
    var headings: [26]Item = undefined;
    for (&headings, 0..) |*item, id| item.* = .{ .id = id };
    const shallow = try resolve(t.allocator, .{ .items = &.{section(26, &headings)} }, "/", .{});
    defer shallow.deinit();
    try t.expect(!shallow.condensed);
    const exact = try resolve(t.allocator, .{ .items = &.{section(26, &.{section(27, headings[0..25])})} }, "/", .{});
    defer exact.deinit();
    try t.expect(!exact.condensed);
    headings[24].items = &.{section(28, &.{})};
    const split = try resolve(t.allocator, .{ .items = &.{
        section(26, &.{section(27, headings[0..12])}),
        section(29, &.{section(30, headings[12..25])}),
    } }, "/", .{});
    defer split.deinit();
    try t.expect(split.condensed);
    try t.expectEqual(0, split.flat.len);
}

test "limit only the selected original nodes and reject partial outputs" {
    const roots = [_]Item{ leaf(3, "/a"), section(4, &.{leaf(8, "/b")}) };
    const config: Config = .{ .routes = &.{
        .{ .key = "/a", .items = &roots },
        .{ .key = "/b", .items = &roots },
    } };
    const nav = try resolve(t.allocator, config, "/a", .{ .nodes = 3, .depth = 1 });
    defer nav.deinit();
    try t.expectEqualSlices(usize, &.{ 3, 8 }, nav.flat);
    try t.expectError(error.TooManyNodes, resolve(t.allocator, config, "/b", .{ .nodes = 2 }));
    try t.expectError(error.TooManyNodes, resolve(t.allocator, config, "/b", .{ .nodes = 1 }));
    try t.expectError(error.TooDeep, resolve(t.allocator, config, "/b", .{ .depth = 0 }));
    try t.expectError(error.InvalidLimits, resolve(t.allocator, .none, "/", .{ .nodes = max.nodes + 1 }));
    try t.expectError(error.InvalidLimits, resolve(t.allocator, .none, "/", .{ .depth = max.depth + 1 }));
}

test "depth ceiling, empty groups at that ceiling and cyclic input" {
    var chain: [max.depth + 1]Item = undefined;
    for (chain[0..max.depth], 0..) |*item, i| item.* = section(i, chain[i + 1 ..][0..1]);
    chain[max.depth] = .{ .id = 81, .link = "/", .items = &.{} };
    const config: Config = .{ .items = chain[0..1] };
    const nav = try resolve(t.allocator, config, "/", .{});
    defer nav.deinit();
    try t.expectEqual(81, nav.current.?);
    try t.expect(nav.prev == null and nav.next == null);
    chain[max.depth].items = chain[0..1];
    try t.expectError(error.TooDeep, resolve(t.allocator, config, "/", .{}));
}

test "one loose section at the node ceiling" {
    const items = try t.allocator.alloc(Item, max.nodes + 1);
    defer t.allocator.free(items);
    for (items, 0..) |*item, i| item.* = .{ .id = i };
    const nav = try resolve(t.allocator, .{ .items = items[0..max.nodes] }, "/", .{ .depth = 0 });
    defer nav.deinit();
    try t.expectEqual(1, nav.groups.len);
    try t.expectEqual(max.nodes, nav.groups[0].loose.len);
    try t.expect(!nav.condensed);
    try t.expectError(error.TooManyNodes, resolve(t.allocator, .{ .items = items }, "/", .{}));
}

fn exercise(allocator: std.mem.Allocator) !void {
    var items: [70]Item = undefined;
    for (&items, 0..) |*item, i| {
        item.* = leaf(i, "/page");
        if (i % 2 == 1) item.items = &.{};
    }
    const nav = try resolve(allocator, .{ .items = &items }, "/page", .{});
    defer nav.deinit();
    try t.expectEqual(items.len, nav.groups.len);
    try t.expectEqual(items.len, nav.flat.len);
}

test "all allocation failures free both group and link storage" {
    try t.checkAllAllocationFailures(t.allocator, exercise, .{});
}
