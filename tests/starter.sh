#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
ln -s "$PWD" "$tmp/vocs-sidebar-zig"
cd "$tmp"
cp -R vocs-sidebar-zig/examples/pager .
cd pager
check() {
    zig build
    ./zig-out/bin/pager >actual
    printf '%s\n' "$1" | diff -u - actual
}
check 'Guide < Install > Build'
sed -i '/const path =/s/install/build/' main.zig
check 'Install < Build > Publish'
sed -i 's/\.nodes = 4/.nodes = 3/' main.zig
zig build
status=0
./zig-out/bin/pager >actual 2>err || status=$?
test "$status" = 2
test ! -s actual
printf 'TooManyNodes\n' | diff -u - err
cp ../vocs-sidebar-zig/examples/pager/main.zig .
check 'Guide < Install > Build'
echo 'Verified sibling import, changed route, node limit and recovery'
