#!/usr/bin/env bash
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
if [[ $# == 0 ]]; then
  (cd "$here/.." && zig build bridge)
  set -- "$here/../zig-out/bin/sidebar-jsonl"
fi
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
node "$here/compare.mjs" "$work" "$@"
