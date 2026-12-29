//! Route selection and page navigation for resolved Vocs sidebars.
const std = @import("std");
const Allocator = std.mem.Allocator;

/// Keep display data in the host, indexed by this application-defined handle.
/// A present but empty items slice still denotes a section.
pub const Item = struct {
    id: usize,
    link: ?[]const u8 = null,
    items: ?[]const Item = null,
};

pub const Route = struct {
    key: []const u8,
    items: []const Item,
    back_link: ?bool = null,
};

pub const Config = union(enum) {
    none,
    items: []const Item,
    routes: []const Route,
};

/// Keep original sections intact. Consecutive top-level leaves form a
/// synthetic section whose slice borrows the original items.
pub const Group = union(enum) {
    original: usize,
    loose: []const Item,
};

/// Top-level items have depth zero. Synthetic sections consume no budget.
pub const Limits = struct {
    nodes: usize = 65_536,
    depth: usize = 64,
};

pub const Error = Allocator.Error || error{ InvalidLimits, TooManyNodes, TooDeep };

/// Owns only the two outer slices. The key and loose items are borrowed.
/// Pagination fields are original handles, not positions in flat.
pub const Navigation = struct {
    key: ?[]const u8,
    back_link: ?bool,
    groups: []const Group,
    flat: []const usize,
    current: ?usize,
    prev: ?usize,
    next: ?usize,
    condensed: bool,
    allocator: Allocator,

    pub fn deinit(self: Navigation) void {
        self.allocator.free(self.flat);
        self.allocator.free(self.groups);
    }
};

fn select(config: Config, path: []const u8) Route {
    var best: Route = .{ .key = "", .items = &.{} };
    switch (config) {
        .none => {},
        .items => |items| best.items = items,
        .routes => |routes| for (routes) |route| {
            // All matching keys are prefixes of the same path (or that path
            // plus a slash), so byte length gives the same order as JS length.
            const key = route.key;
            if (key.len <= best.key.len) continue;
            const prefix = if (key[key.len - 1] == '/') key[0 .. key.len - 1] else key;
            if (!std.mem.startsWith(u8, path, prefix)) continue;
            if (path.len == prefix.len or path[prefix.len] == '/') best = route;
        },
    }
    return best;
}

fn groupItems(allocator: Allocator, items: []const Item) Allocator.Error![]const Group {
    var groups: std.ArrayList(Group) = .empty;
    errdefer groups.deinit(allocator);
    var i: usize = 0;
    while (i < items.len) {
        const start = i;
        i += 1;
        if (items[start].items != null) {
            try groups.append(allocator, .{ .original = items[start].id });
        } else {
            while (i < items.len and items[i].items == null) i += 1;
            try groups.append(allocator, .{ .loose = items[start..i] });
        }
    }
    return groups.toOwnedSlice(allocator);
}

const ceiling: Limits = .{};

/// Choose the longest matching route, group its roots and follow its links
/// in preorder. A path absent from the links has the first link as its next
/// page. On success call deinit exactly once, even for an empty result.
pub fn resolve(allocator: Allocator, config: Config, path: []const u8, limits: Limits) Error!Navigation {
    if (limits.depth > ceiling.depth or limits.nodes > ceiling.nodes) return error.InvalidLimits;
    const selected = select(config, path);
    if (selected.items.len > limits.nodes) return error.TooManyNodes;

    const groups = try groupItems(allocator, selected.items);
    errdefer allocator.free(groups);
    var links: std.ArrayList(usize) = .empty;
    errdefer links.deinit(allocator);

    // Each frame is the unvisited suffix of one sibling list. Only loose
    // leaves move during grouping, from depth 0 to 1, below the cutoff.
    var stack: [ceiling.depth + 1][]const Item = undefined;
    stack[0] = selected.items;
    var depth: usize = 0;
    var remaining = limits.nodes;
    var deep: usize = 0;
    var index: ?usize = null;
    while (true) {
        const siblings = stack[depth];
        if (siblings.len == 0) {
            if (depth == 0) break;
            depth -= 1;
            continue;
        }
        if (remaining == 0) return error.TooManyNodes;
        remaining -= 1;
        if (depth >= 2) deep += 1;
        const item = siblings[0];
        stack[depth] = siblings[1..];
        const link = item.link orelse "";
        if (link.len != 0) {
            if (index == null and std.mem.eql(u8, link, path)) index = links.items.len;
            try links.append(allocator, item.id);
        }
        if (item.items) |children| {
            if (children.len == 0) continue;
            if (depth == limits.depth) return error.TooDeep;
            depth += 1;
            stack[depth] = children;
        }
    }

    const flat = try links.toOwnedSlice(allocator);
    const next = if (index) |i| i + 1 else 0;
    return .{
        .key = if (selected.key.len == 0) null else selected.key,
        .back_link = selected.back_link,
        .groups = groups,
        .flat = flat,
        .current = if (index) |i| flat[i] else null,
        .prev = if (index != null and index.? > 0) flat[index.? - 1] else null,
        .next = if (next < flat.len) flat[next] else null,
        .condensed = deep > 25,
        .allocator = allocator,
    };
}

test {
    _ = @import("tests.zig");
}
