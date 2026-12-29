//! Test-only JSON Lines driver. The host owns the full item objects and
//! assigns each original occurrence its zero-based preorder index.
const std = @import("std");
const sidebar = @import("vocs_sidebar");
const Json = std.json.Value;
const Allocator = std.mem.Allocator;
const Request = struct {
    id: []const u8,
    path: []const u8,
    sidebar: Json = .null,
};

fn readItems(a: Allocator, value: Json, depth: usize, serial: *usize) ![]const sidebar.Item {
    if (value != .array) return error.ExpectedArray;
    if (value.array.items.len != 0 and depth > (sidebar.Limits{}).depth) return error.TooDeep;
    const items = try a.alloc(sidebar.Item, value.array.items.len);
    for (items, value.array.items) |*item, obj| {
        if (obj != .object) return error.ExpectedItem;
        item.* = .{ .id = serial.* };
        serial.* += 1;
        if (obj.object.get("link")) |link| switch (link) {
            .null => {},
            .string => item.link = link.string,
            else => return error.ExpectedLink,
        };
        if (obj.object.get("items")) |children| {
            if (children != .null) item.items = try readItems(a, children, depth + 1, serial);
        }
    }
    return items;
}

fn readConfig(a: Allocator, value: Json) !sidebar.Config {
    var serial: usize = 0;
    switch (value) {
        .null => return .none,
        .array => return .{ .items = try readItems(a, value, 0, &serial) },
        .object => |record| {
            // The reference adapter serializes record keys in Object.keys order.
            const routes = try a.alloc(sidebar.Route, record.count());
            for (routes, record.keys(), record.values()) |*route, key, entry| {
                const obj = entry == .object;
                const items = if (obj) entry.object.get("items") orelse return error.MissingItems else entry;
                route.* = .{ .key = key, .items = try readItems(a, items, 0, &serial) };
                if (obj) {
                    if (entry.object.get("backLink")) |flag| switch (flag) {
                        .null => {},
                        .bool => route.back_link = flag.bool,
                        else => return error.ExpectedBoolean,
                    };
                }
            }
            return .{ .routes = routes };
        },
        else => return error.ExpectedSidebar,
    }
}

fn compareRow(a: Allocator, bytes: []const u8) ![]const u8 {
    const row = try std.json.parseFromSliceLeaky(Request, a, bytes, .{ .ignore_unknown_fields = true });
    const nav = try sidebar.resolve(a, try readConfig(a, row.sidebar), row.path, .{});
    defer nav.deinit();
    const groups = try a.alloc([]const usize, nav.groups.len);
    for (groups, nav.groups) |*ids, group| {
        switch (group) {
            .original => |id| ids.* = try a.dupe(usize, &.{id}),
            .loose => |leaves| {
                const handles = try a.alloc(usize, leaves.len);
                for (handles, leaves) |*handle, item| handle.* = item.id;
                ids.* = handles;
            },
        }
    }
    return std.json.Stringify.valueAlloc(a, .{
        .id = row.id,
        .key = nav.key,
        .backLink = nav.back_link,
        .groups = groups,
        .flat = nav.flat,
        .current = nav.current,
        .prev = nav.prev,
        .next = nav.next,
        .condensed = nav.condensed,
    }, .{});
}

pub fn main(init: std.process.Init) !void {
    const limit = 1 << 20;
    const buf = try init.arena.allocator().alloc(u8, limit + 1);
    var input = std.Io.File.stdin().readerStreaming(init.io, buf);
    var dst: [8192]u8 = undefined;
    var output = std.Io.File.stdout().writer(init.io, &dst);
    var line: usize = 1;
    while (true) : (line += 1) {
        errdefer std.debug.print("Failed sidebar row {d}\n", .{line});
        const bytes = try input.interface.takeDelimiter('\n') orelse break;
        if (bytes.len > limit) return error.StreamTooLong;
        var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
        defer arena.deinit();
        const result = try compareRow(arena.allocator(), bytes);
        try output.interface.writeAll(result);
        try output.interface.writeByte('\n');
        try output.interface.flush();
    }
}
