// Synthetic fixtures. The same rows feed the Vocs and native paths.
export function cases() {
  const rows = []
  const add = (id, path, sidebar) => rows.push({ id, path, sidebar })
  const link = (link, extra) => ({ text: link, link, ...extra })
  const section = (items, extra) => ({ text: 'Section', items, ...extra })

  add('absent', '/docs')
  add('empty', '/', [])
  add('no-routes', '/', {})
  add('empty-section', '/docs', [section([])])
  add('solo', '/', [link('/')])
  add('solo-miss', '/404', [link('/')])
  add('no-links', '/', [{}, { text: 'Title' }, section([link('')])])
  const tree = [
    link('/intro', { badge: 'New' }), { text: 'Break' },
    section([
      link('/a'), { items: [link('/b'), link('/c')] }, link('/d'),
    ], { link: '/api', collapsed: true }),
    link('/end'), link('/more'), { items: [] }, link('/last'),
  ]
  for (const [i, path] of ['/intro', '/api', '/a', '/b', '/c', '/d', '/end', '/more', '/last', '/absent'].entries())
    add('tree-' + i, path, tree)
  add('duplicate', '/a', [link('/a'), link('/a'), link('/other'), link('/a')])
  add('duplicate-parent', '/group', [section([link('/group')], { link: '/group' })])
  add('linked-empty-section', '/a', [link('/a'), section([], { link: '/b' }), link('/c')])
  add('loose', '/middle', [link(''), link('/middle'), {}, link(' '), link('/last')])
  add('labels', '/', [link('/', { text: '' }), { link: '/second' }, { text: '/' }])
  add('flags', '/off', [
    link('https://example.org', { external: true }),
    link('/off', { disabled: true, badge: { text: 'Draft', variant: 'warning' } }),
    link('#details'), link('mailto:help@example.org'), link('//example.org'),
  ])
  add('metadata', '/zero', [link('/zero', { id: 900, key: 'key', index: -1, tag: 'caller data' })])
  const special = ['/A', '/a/', '/a#x', '/a?x=1', '/%E9', '/東京/📜', '/é', '/e\u0301', '#only', 'relative', '']
  for (const [i, path] of [...special, '/a', '/a//', '/a?x=2', '/東京'].entries())
    add('literal-' + i, path, special.map(value => link(value)))

  const routes = {
    '/': [link('/')],
    '/api': [section([link('/api')])],
    '/api/': { items: [link('/api'), link('/api/x')], backLink: false },
    '/api/v2': { items: [link('/api/v2')], backLink: true },
    '/api/v2//': { items: [link('/api/v2/')] },
    '/東京/📜/': [link('/東京/📜')],
  }
  const paths = [
    '/api', '/api/x', '/apiary', '/api/v2', '/api/v2/', '/api/v2//', '/api/v2/x', '/api/v2//x',
    '/', '', 'relative', '/Api', '/api?x=1', '/api#intro', '/東京/📜', '/東京/📜/x', '/東京/別',
  ]
  for (const [i, path] of paths.entries()) {
    add('route-' + i, path, routes)
    add('reordered-' + i, path, Object.fromEntries(Object.entries(routes).reverse()))
  }
  add('empty-key', '/a', { '': [link('/a')] })
  add('relative-key', 'a', { a: [link('a')] })
  add('no-boundary', '/apiary', { '/api': [link('/api')] })
  add('no-fallback', '/other', { '/docs/': { backLink: true, items: [link('/docs')] } })
  add('empty-override', '/api', { '/': [link('/')], '/api': { items: [], backLink: true } })

  const leaves = n => Array.from({ length: n }, () => ({ text: 'Heading' }))
  for (const n of [24, 25, 26, 27]) {
    add('deep-' + n, '/', [section([section(leaves(n))])])
    add('shallow-' + n, '/', [section(leaves(n)), ...leaves(n)])
  }
  add('split', '/', [section([section(leaves(12)), section(leaves(13)), { items: [{ items: [] }] }])])
  add('hidden', '/', [section([section(leaves(26))], { disabled: true, collapsed: true })])
  let chain = link('/leaf')
  for (let i = 0; i < 32; ++i) chain = { items: [chain] }
  add('beyond-render-depth', '/leaf', [chain])
  return rows
}

if (import.meta.main) for (const row of cases()) console.log(JSON.stringify(row))
