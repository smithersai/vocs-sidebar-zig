// Test-only adapter for pinned Vocs. No reimplementation of navigation rules.
import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { pathToFileURL } from 'node:url'
import { compileFunction } from 'node:vm'

const hashes = {
  'internal/sidebar.js': '5cec1e46e2b0dfc4552d64f63702cf999e93f33f88d99e984d4b2635a9925260',
  'react/useSidebar.js': '9067948b43b3501105f64870dc0cd70f89b795e40e3a3d2dac89a37f2c7f3673',
  'react/internal/Pagination.client.js': 'c886aec90cdfd608c38a68295bddfade68cb00bc4a6db5bec6b4967f605c46b9',
}
const components = {
  '2.14.1': { line: 30, sha: '1ab892a8e48c017b9b1bf31e23770f070a1765fded6ef9a475885f1c18be15c2' },
  '2.8.5': { line: 102, sha: 'ce101be3c6c6afaaff17a3b52afdbd0fb0aea8ac5c8edbde553d40954d1cfde1' },
}

// Symbols survive flatten's object spread, don't collide with caller metadata,
// and let us distinguish copied links even when all visible fields are identical.
const identity = Symbol('preorder')
function tag(config) {
  let index = 0
  const visit = items => items.map(item => {
    const tagged = { ...item, [identity]: index++ }
    if (item.items) tagged.items = visit(item.items)
    return tagged
  })
  if (!config) return config
  if (Array.isArray(config)) return visit(config)
  return Object.fromEntries(Object.entries(config).map(([key, value]) => [
    key, Array.isArray(value) ? visit(value) : { ...value, items: visit(value.items) },
  ]))
}

export async function createOracle(packageDir) {
  const meta = JSON.parse(readFileSync(join(packageDir, 'package.json'), 'utf8'))
  assert.deepEqual([meta.name, meta.license], ['vocs', 'MIT'])
  assert(Object.hasOwn(components, meta.version), 'Unsupported Vocs version')
  const component = components[meta.version]
  const source = {}
  for (const [name, sha] of Object.entries({ ...hashes, 'react/internal/Sidebar.js': component.sha })) {
    const bytes = readFileSync(join(packageDir, 'dist', name))
    assert.equal(createHash('sha256').update(bytes).digest('hex'), sha, 'Unexpected Vocs bytes in ' + name)
    source[name] = bytes.toString('utf8').split('\n')
  }
  const core = await import(pathToFileURL(join(packageDir, 'dist/internal/sidebar.js')))
  assert.deepEqual(Object.keys(core), ['flatten', 'fromConfig', 'length'])
  // Keep the published expressions intact. Supply only the hook inputs and an
  // eager single-render useMemo. Helpers below take 1-based inclusive lines.
  const load = (name, first, last, params, capture = '') => compileFunction(
    ['"use strict";', ...source[name].slice(first - 1, last), capture].join('\n'),
    params, { filename: name, lineOffset: first - 2 },
  )
  const select = load('react/useSidebar.js', 6, 8, ['useRouter', 'useConfig', 'useMemo', 'Sidebar'])
  const paginate = load('react/internal/Pagination.client.js', 13, 18,
    ['useRouter', 'useSidebar', 'React', 'Sidebar'], 'return { items, currentIndex, prev, next };')
  const density = load('react/internal/Sidebar.js', component.line, component.line + 1,
    ['useSidebar', 'React', 'Sidebar_core'], 'return condenseSidebar;')
  const React = { useMemo: compute => compute() }
  const number = item => {
    assert(Number.isSafeInteger(item[identity]), 'Missing original item identity')
    return item[identity]
  }
  const optional = item => item == null ? null : number(item)
  return ({ id, sidebar, path }) => {
    assert.equal(typeof id, 'string')
    assert.equal(typeof path, 'string')
    const useRouter = () => ({ path })
    const selected = select(useRouter, () => ({ sidebar: tag(sidebar) }), React.useMemo, core)
    const useSidebar = () => selected
    const { items, currentIndex, prev, next } = paginate(useRouter, useSidebar, React, core)
    return {
      id, key: selected.key ?? null, backLink: selected.backLink ?? null,
      groups: selected.items.map(group => identity in group ? [number(group)] : group.items.map(number)),
      flat: items.map(number), current: optional(items[currentIndex]), prev: optional(prev), next: optional(next),
      condensed: density(useSidebar, React, core),
    }
  }
}
