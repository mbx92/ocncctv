// Batas ukuran jawaban tool supaya tidak membanjiri percakapan.
export const MCP_CHAR_LIMIT = 25_000

const HIDDEN_KEY = /(token|secret|password|apikey|hash|imagekey|objectkey|filekey|storagekey|color)$/i

/** Buang nilai kosong, rahasia, dan data tampilan yang tidak berguna untuk Claude. */
export function cleanForMcp(value) {
  if (Array.isArray(value)) return value.map(cleanForMcp)
  if (!value || typeof value !== 'object' || value instanceof Date) return value
  const out = {}
  for (const [key, item] of Object.entries(value)) {
    if (item === null || item === undefined || item === '' || HIDDEN_KEY.test(key)) continue
    out[key] = cleanForMcp(item)
  }
  return out
}

export function pickFields(row, keys) {
  return Object.fromEntries(keys.map((k) => [k, row[k]]))
}

/** Satu halaman daftar. Bila terlalu panjang, jumlah baris dikurangi (bukan teksnya dipotong). */
export function pageOf(rows, { limit, offset, total = rows.length, sliced = false, extra = {} }) {
  let items = cleanForMcp(sliced ? rows : rows.slice(offset, offset + limit))
  const build = () => {
    const next = offset + items.length
    return { total, ...extra, offset, jumlah: items.length, ...(next < total && items.length ? { offset_berikutnya: next } : {}), data: items }
  }
  while (items.length > 1 && JSON.stringify(build()).length > MCP_CHAR_LIMIT) {
    items = items.slice(0, Math.ceil(items.length / 2))
  }
  return build()
}

function trimArrays(value, max) {
  if (Array.isArray(value)) {
    const kept = value.slice(0, max).map((v) => trimArrays(v, max))
    return value.length > max ? [...kept, `(+${value.length - max} lainnya tidak ditampilkan)`] : kept
  }
  if (!value || typeof value !== 'object' || value instanceof Date) return value
  return Object.fromEntries(Object.entries(value).map(([k, v]) => [k, trimArrays(v, max)]))
}

/** Data rinci: daftar di dalamnya dipendekkan bila hasilnya terlalu panjang. */
export function detailOf(data) {
  const clean = cleanForMcp(data)
  let out = clean
  for (let max = 50; max >= 3 && JSON.stringify(out).length > MCP_CHAR_LIMIT; max = Math.floor(max / 2)) {
    out = trimArrays(clean, max)
  }
  return out
}

const words = (v) => String(v || '').toLowerCase().split(/\s+/).filter(Boolean)

/** Semua kata pencarian harus ada di salah satu kolom. */
export function matchesQuery(row, query, keys) {
  const text = keys.map((k) => row[k] ?? '').join(' ').toLowerCase()
  return words(query).every((w) => text.includes(w))
}
