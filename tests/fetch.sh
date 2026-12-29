#!/usr/bin/env bash
# Download a pinned registry artifact without installing Vite, Waku or any scripts.
set -euo pipefail
work=${1:?usage: bash fetch.sh NEW_DIRECTORY [VERSION]}
version=${2:-2.14.1}
case "$version" in
  2.14.1) sri='sha512-Pj5pFmRfHZ8cN50LKkU4nM6wbRkrQgqx6HtJCKs/RW4AcD98pkVm9dVEPgQqoKdJwNr6XJhlRjDEgK1g9o8U/g==' ;;
  2.8.5) sri='sha512-Jme9HKxFGHBc0qXedjxjgyYlo+dvexOVd2fqgsB7Z7KT8hIsMgLd6r8+nEPIOnpKsY1VqxS08QHNdA9A54tB+w==' ;;
  *) echo 'Unsupported Vocs version' >&2; exit 2 ;;
esac
mkdir -m 700 -- "$work"
cd "$work"
npm pack --silent --json --ignore-scripts --registry=https://registry.npmjs.org/ \
  --fetch-retries=1 --fetch-timeout=25000 "vocs@$version" >pack.json
node - "$version" "$sri" <<'NODE'
const assert = require('node:assert/strict')
const { readFileSync } = require('node:fs')
const { createHash } = require('node:crypto')
const [pkg] = require('./pack.json')
const [version, sri] = process.argv.slice(2)
assert.equal(pkg.name, 'vocs')
assert.equal(pkg.version, version)
assert.equal(pkg.filename, 'vocs-' + version + '.tgz')
assert.equal(pkg.integrity, sri)
assert.equal('sha512-' + createHash('sha512').update(readFileSync(pkg.filename)).digest('base64'), sri)
console.error('Verified', pkg.id, sri)
NODE
tar -xzf "vocs-$version.tgz" package/package.json package/LICENSE \
  package/dist/internal/sidebar.js package/dist/react/useSidebar.js \
  package/dist/react/internal/Sidebar.js package/dist/react/internal/Pagination.client.js
