// Run with "bash tests/compare.sh [bridge|- [additional-input.jsonl]]".
import assert from 'node:assert/strict'
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { cases } from './cases.mjs'
import { createOracle } from './oracle.mjs'

const [work, bridge, extra] = process.argv.slice(2)
const encode = rows => rows.map(row => JSON.stringify(row)).join('\n') + '\n'
const decode = text => text.trimEnd().split('\n').map(line => JSON.parse(line))

const rows = cases()
assert.equal(rows.length, 89, 'Built-in sidebar fixture count')
if (extra) {
  for (const row of decode(readFileSync(extra, 'utf8'))) {
    if (!row.paths) rows.push(row)
    else row.paths.forEach((path, i) =>
      rows.push({ id: row.id + '-' + i, sidebar: row.sidebar, path, version: row.version }))
  }
}
assert.equal(new Set(rows.map(row => row.id)).size, rows.length, 'Duplicate input IDs')
const versionOf = row => row.version ?? '2.14.1'
const oracles = new Map()
for (const version of ['2.14.1', '2.8.5']) {
  const dir = join(work, version)
  execFileSync('bash', [join(import.meta.dirname, 'fetch.sh'), dir, version], { stdio: 'inherit' })
  oracles.set(version, await createOracle(join(dir, 'package')))
}
const expected = rows.map(row => {
  assert(oracles.has(versionOf(row)), 'Unsupported Vocs version for ' + row.id)
  const result = oracles.get(versionOf(row))(row)
  for (const [version, oracle] of oracles) {
    if (version === versionOf(row)) continue
    assert.deepEqual(oracle(row), result, 'Vocs version mismatch for ' + row.id)
  }
  return result
})
console.error('Vocs 2.14.1 and 2.8.5 agree on all fields for', rows.length, 'cases including',
  expected.filter(row => row.condensed).length, 'condensed sidebars')
const byId = new Map(expected.map(row => [row.id, row]))
// Independent sentinels catch a broken adapter even before a native comparison.
assert.deepEqual(byId.get('tree-3'), {
  id: 'tree-3', key: null, backLink: null, groups: [[0, 1], [2], [8, 9], [10], [11]],
  flat: [0, 2, 3, 5, 6, 7, 8, 9, 11], current: 5, prev: 3, next: 6, condensed: false,
})
assert.deepEqual(byId.get('route-0'), {
  id: 'route-0', key: '/api/', backLink: false, groups: [[3, 4]],
  flat: [3, 4], current: 3, prev: null, next: 4, condensed: false,
})
assert.equal(byId.get('route-2').key, '/')
assert.equal(byId.get('route-4').key, '/api/v2//')
assert.equal(byId.get('route-3').backLink, true)
assert.equal(byId.get('duplicate').current, 0)
assert.equal(byId.get('duplicate').next, 1)
assert.equal(byId.get('solo-miss').next, 0)
assert.equal(byId.get('flags').current, 1)
assert.equal(byId.get('flags').prev, 0)
assert.equal(byId.get('deep-25').condensed, false)
assert.equal(byId.get('deep-26').condensed, true)
assert.equal(byId.get('shallow-27').condensed, false)
assert.equal(byId.get('split').condensed, true)

function compare(actual) {
  assert.equal(actual.length, expected.length, 'Native output row count')
  expected.forEach((row, index) => assert.deepEqual(actual[index], row, 'Vocs mismatch for ' + row.id))
}
// Ensure mutations in every output field and dropped rows are rejected.
const mutations = [
  ['route-0', { id: '?' }], ['route-0', { key: '/api' }], ['route-0', { backLink: null }],
  ['tree-3', { groups: [[0], [1]] }], ['flags', { flat: [2, 3, 4] }],
  ['duplicate', { current: 1 }], ['tree-3', { prev: 4 }], ['solo-miss', { next: null }],
  ['deep-25', { condensed: true }],
]
for (const [id, change] of mutations) {
  const damaged = expected.map(row => row.id === id ? { ...row, ...change } : row)
  assert.throws(() => compare(damaged), e => e.code === 'ERR_ASSERTION' && e.expected === byId.get(id))
}
assert.throws(() => compare(expected.slice(1)), { code: 'ERR_ASSERTION' })
console.error('Vocs reference passed', expected.length, 'cases and', mutations.length + 1, 'negative controls')

if (bridge === '-') {
  process.stdout.write(encode(expected))
} else {
  const output = execFileSync(bridge, [], {
    input: encode(rows.map(({ id, sidebar, path }) => ({ id, sidebar, path }))),
    encoding: 'utf8', maxBuffer: 64 * 1024 * 1024,
    timeout: 60000, stdio: ['pipe', 'pipe', 'inherit'],
  })
  compare(decode(output))
  console.error('Native comparison passed', expected.length, 'cases')
}
