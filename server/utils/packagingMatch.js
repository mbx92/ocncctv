// Mencocokkan barang RAB (katalog supplier) dengan barang stok.
export function normalizeKey(value) {
  return String(value || '').trim().toLowerCase().replace(/\s+/g, ' ')
}

/** Kunci untuk mengingat pilihan pencocokan. Kode dan nama dipakai bersama supaya kode kembar tidak tertukar. */
export function matchKeyOf(line) {
  return `${normalizeKey(line?.code)}|${normalizeKey(line?.name)}`
}

/** `links`: Map matchKey → packagingId, atau null bila sudah dipastikan tidak ada yang sama. */
export function findPackagingForLine(packagingList, line, links = new Map()) {
  if (line.packagingId) {
    return packagingList.find((row) => row.id === Number(line.packagingId)) || null
  }
  const key = matchKeyOf(line)
  if (links.has(key)) return packagingList.find((row) => row.id === links.get(key)) || null
  const name = normalizeKey(line.name)
  const code = normalizeKey(line.code)
  if (name) {
    const exact = packagingList.find((row) => normalizeKey(row.name) === name)
    if (exact) return exact
  }
  if (code && code.length >= 6) {
    const byCode = packagingList.find((row) => {
      const packagingName = normalizeKey(row.name)
      return packagingName === code || packagingName.includes(code)
    })
    if (byCode) return byCode
  }
  return null
}

const wordsOf = (value) => new Set(normalizeKey(value).split(/[^a-z0-9]+/).filter(Boolean))

/** Barang stok yang namanya mirip, paling mirip dulu. */
export function similarPackaging(packagingList, line, limit = 4) {
  const words = wordsOf(line?.name)
  if (!words.size) return []
  return packagingList
    .map((item) => {
      const other = wordsOf(item.name)
      const same = [...words].filter((w) => other.has(w)).length
      return { item, score: (2 * same) / (words.size + other.size || 1) }
    })
    .filter((row) => row.score >= 0.5)
    .sort((a, b) => b.score - a.score || a.item.id - b.item.id)
    .slice(0, limit)
    .map((row) => row.item)
}

export async function loadPackagingBase(db, schema) {
  const packagingList = await db.select().from(schema.packaging)
  const rows = await db.select().from(schema.packagingLinks)
  return { packagingList, links: new Map(rows.map((row) => [row.matchKey, row.packagingId])) }
}

export async function savePackagingLink(db, schema, line, packagingId) {
  await db
    .insert(schema.packagingLinks)
    .values({ matchKey: matchKeyOf(line), packagingId })
    .onConflictDoUpdate({ target: schema.packagingLinks.matchKey, set: { packagingId } })
}
