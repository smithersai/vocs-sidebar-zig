# Vocs sidebar navigation in Zig

Use `vocs_sidebar` to choose a documentation sidebar, group loose pages
into sections and find the previous and next pages. The module returns
handles into your existing UI data. It follows the navigation rules in
Vocs 2.14.1 and 2.8.5 and uses only the Zig standard library.

## Run a pager

Use Zig 0.17.1, Git, Bash and GNU sed on x86-64 Linux. Start in an empty
writable scratch directory. The example builds offline after cloning.

```sh
git clone https://github.com/smithersai/vocs-sidebar-zig.git
cp -R vocs-sidebar-zig/examples/pager .
cd pager
zig build
./zig-out/bin/pager
```

Expect exit code 0 and one line of standard output.

```text
Guide < Install > Build
```

The current path is `/guide/install`. The linked section heading is the
previous page. Move to `/guide/build` without changing the sidebar.

```sh
sed -i '/const path =/s/install/build/' main.zig
zig build
./zig-out/bin/pager
```

Expect `Install < Build > Publish`. Now set the node budget one below the
size of the selected tree.

```sh
sed -i 's/\.nodes = 4/.nodes = 3/' main.zig
zig build
./zig-out/bin/pager
```

Expect exit code 2, empty standard output and `TooManyNodes` on standard
error. Count the section itself as well as its three children. Restore
the original consumer and check that the first line returns.

```sh
cp ../vocs-sidebar-zig/examples/pager/main.zig .
zig build
./zig-out/bin/pager
cd ../vocs-sidebar-zig
zig build test --summary all
```

If Zig cannot locate the dependency, check that `pager` and
`vocs-sidebar-zig` are siblings. Build in the copied `pager` directory.

## Import the module

For an existing sibling project, add this entry to `.dependencies` in
`build.zig.zon`.

```zig
.vocs_sidebar = .{ .path = "../vocs-sidebar-zig" },
```

After creating your executable in `build.zig`, import the module.

```zig
const dep = b.dependency("vocs_sidebar", .{ .target = target, .optimize = optimize });
exe.root_module.addImport("vocs_sidebar", dep.module("vocs_sidebar"));
```

Give each original item a stable `usize` ID. The [complete consumer](examples/pager/main.zig)
uses these IDs to read labels from its own table.

```zig
const sidebar = @import("vocs_sidebar");
const config: sidebar.Config = .{ .items = &.{
    .{ .id = 12, .link = "/guide" },
    .{ .id = 38, .link = "/api" },
} };
const nav = try sidebar.resolve(allocator, config, "/guide", .{});
defer nav.deinit();
// nav.current.? == 12, nav.next.? == 38, nav.prev == null
```

## How the selection works

Pass a resolved [Config](src/root.zig) and the router's path. Use valid
UTF-8 strings. The module compares bytes exactly, without validation,
URL decoding, case folding or query and fragment removal.

| Input | Selection |
| --- | --- |
| `.none` | Empty navigation |
| `.items` | Use the array at every path |
| `.routes` | Pick the longest matching original key from a slice of `Route` values |

Use one route per record key in source order. Each route supplies
`key`, `items` and optional `back_link`. Set `back_link` to `null` for an
array value or an omitted flag. Explicit `false` survives selection.
For matching, remove one trailing slash from the key and require either
an exact path or a slash at the next position. For example, `/api/`
beats `/api` for `/api` and `/api/x`. Neither matches `/apiary`. The key
`/` matches absolute paths and the empty path. An empty key is ignored.
The winning key keeps its original spelling. An unmatched route has no
key, back link or pages.

An `Item` has an `id` and optional `link` and `items` fields. Keep labels,
badges, collapsed state, disabled flags and other metadata with the
original item in the host. The result describes these UI decisions.

- `groups` preserves top-level sections as `.original` handles, including
  sections with an empty child array. Consecutive items with no child
  array form one `.loose` slice. Render that slice as an untitled section.
  Nested children retain their original structure.
- `flat` lists handles with nonempty links in depth-first order, parent
  before child. It includes external and disabled links. Render link
  properties from each handle while leaving its children out of the pager.
- `current`, `prev` and `next` are optional handles. The first exact link
  match wins. At either end the missing neighbor is null. A path absent
  from the link list has no current or previous page and points forward
  to the first link, if any.
- `condensed` becomes true when more than 25 items occur at depth two
  or deeper after grouping. Count unlinked headings and empty sections
  too. A top-level section has depth zero.

The host resolves configuration, maps handles to its own objects and
renders the results. Keep active-link matching, anchor tracking, responsive
layout, collapse controls, back navigation and keyboard events in the UI.
The pager's exact current match can differ from a highlighted route.

## Ownership and errors

Keep input slices stable during resolution. The result owns the outer
`groups` and `flat` slices. Its route key and loose items borrow input
storage. Keep the referenced data and allocator alive until you call
`nav.deinit()` once. An error releases all temporary storage and returns
no partial navigation.

`Limits` defaults to 65,536 original nodes in the selected sidebar
and depth 64, with top-level items at depth zero. Lower either budget to
accept less work. Synthetic groups consume no budget. Only the selected
tree is traversed. The route-key scan is separate from the node budget.

| Error | Recovery |
| --- | --- |
| `InvalidLimits` | Use limits at or below the defaults |
| `TooDeep` | Remove cycles or reduce nesting |
| `TooManyNodes` | Include all sections and unlinked items in the budget or split the sidebar into routes |
| `OutOfMemory` | Supply enough space for the section and link lists |

## Check compatibility

From the library checkout, run the native tests and standalone consumer.
The consumer check uses Bash, GNU sed, diff and a temporary directory.

```sh
zig fmt --check build.zig build.zig.zon src tests examples
zig build test --summary all
zig build test -Doptimize=ReleaseSafe --summary all
bash tests/starter.sh
```

For the reference comparison, use Node 24.22.2, npm, tar and network
access to the public npm registry. No account or token is required.

```sh
bash tests/compare.sh
```

Expect 89 native comparisons and ten negative controls. The [fetch script](tests/fetch.sh)
downloads the [Vocs 2.14.1](https://www.npmjs.com/package/vocs/v/2.14.1)
and [2.8.5](https://www.npmjs.com/package/vocs/v/2.8.5) archives with
lifecycle scripts disabled. It checks each SHA-512 integrity value before
extracting files. The [reference adapter](tests/oracle.mjs) checks the
individual file hashes, imports the published sidebar helpers and runs
the selection, pagination and density expressions with fixed hook inputs.
It compares both versions with each other and the Zig module on the
[same inputs](tests/cases.mjs). These tests exercise navigation decisions
without rendering React or a browser. The test driver runs only from a
checkout. Vocs is MIT licensed and is never linked into the Zig module.

## Upgrade and cleanup

Version 0.1.0 is the first release. There is no persisted state to
migrate. Before upgrading, record the current checkout revision, the
consumer's input and its output. Switch the library checkout to the new
revision, rebuild the unchanged consumer and compare the output. Repeat
the route change, failure and recovery above. If any result changes
unexpectedly, restore the recorded revision and rebuild the consumer.
To clean up, remove only the scratch `pager` and `vocs-sidebar-zig`
directories created for this exercise.

Released under the [MIT license](LICENSE).
