export const SYSTEM_CATEGORY_COLORS = {
  material: '#0f766e',
  packaging: '#0369a1',
  tool: '#57534e',
  electricity: '#b45309',
  machine: '#475569',
  rnd: '#7e22ce',
  technician: '#047857',
  pribadi: '#be123c',
  other: '#64748b'
}

export const CATEGORY_COLOR_POOL = [
  '#0f766e',
  '#0369a1',
  '#57534e',
  '#b45309',
  '#475569',
  '#7e22ce',
  '#047857',
  '#64748b',
  '#be123c',
  '#c2410c',
  '#a16207',
  '#4d7c0f',
  '#0e7490',
  '#1d4ed8',
  '#4338ca',
  '#a21caf',
  '#be185d',
  '#b91c1c',
  '#ea580c',
  '#ca8a04',
  '#16a34a',
  '#0284c7',
  '#4f46e5',
  '#c026d3',
  '#db2777',
  '#65a30d',
  '#0891b2',
  '#7c3aed',
  '#e11d48',
  '#9a3412',
  '#155e75',
  '#1e3a8a',
  '#6b21a8',
  '#9d174d',
  '#854d0e',
  '#365314',
  '#164e63',
  '#1e40af',
  '#86198f',
  '#9f1239'
]

export function categoryNameOf(categories, key) {
  return (categories || []).find((c) => c.key === key)?.name || key || '—'
}
