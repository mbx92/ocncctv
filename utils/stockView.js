// Tampilan stok: status barang jual dan perubahan harga katalog.
export const PACKAGING_LOW_STOCK = 10

/** 'empty' | 'low' | 'ok' untuk barang jual (perlengkapan menyimpan statusnya sendiri). */
export function packagingStatus(item) {
  const qty = Math.round(Number(item?.stockQuantity) || 0)
  if (qty <= 0) return 'empty'
  return qty < PACKAGING_LOW_STOCK ? 'low' : 'ok'
}

export const STOCK_STATUS_OPTIONS = [
  { value: '', label: 'Semua status' },
  { value: 'ok', label: 'Ada' },
  { value: 'low', label: 'Menipis' },
  { value: 'empty', label: 'Habis' }
]

/** "Switch PoE, kabel HDMI" atau "Switch PoE, kabel HDMI, 3 lainnya". */
export function shortNames(rows, max = 2) {
  const names = rows.slice(0, max).map((r) => r.name)
  if (rows.length > max) names.push(`${rows.length - max} lainnya`)
  return names.join(', ')
}

/** Kartu Ada/Menipis/Habis menghitung jumlah per status. */
export function countByStatus(rows, statusOf) {
  const out = { ok: [], low: [], empty: [] }
  for (const row of rows || []) (out[statusOf(row)] || out.ok).push(row)
  return out
}

/** Perubahan harga supplier: { text, class }, atau null bila belum ada harga sebelumnya. */
export function priceChange(item) {
  if (item?.lastPrice == null) return null
  const last = Number(item.lastPrice)
  const now = Number(item.supplierPrice) || 0
  if (now === last) return { text: 'tetap', class: 'text-ink-500' }
  const pct = last > 0 ? Math.round((Math.abs(now - last) / last) * 100) : 0
  const amount = last > 0 ? ` ${pct < 1 ? 'di bawah 1' : pct}%` : ''
  return now > last ? { text: `naik${amount}`, class: 'text-red-600' } : { text: `turun${amount}`, class: 'text-emerald-700' }
}
