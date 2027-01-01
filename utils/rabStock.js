// Tampilan hasil cek stok per baris RAB (lihat server/utils/stockReserve.js).
const n = (value) => (Number(value) || 0).toLocaleString('id-ID')

/** { text, note, badge } untuk satu baris, atau null bila tidak ada yang perlu ditampilkan. */
export function stockLabel(row) {
  if (!row) return null
  if (row.state === 'stock') return { text: 'Dari stok', note: `${n(row.free)}${row.perRoll ? ' m' : ''} tersedia`, badge: 'bg-green-100 text-green-700' }
  const text = `Beli ${n(row.buy)}${row.perRoll ? ` ${row.buyUnit}` : ''}`
  if (row.state === 'partial') return { text, note: `${n(row.fromStock)}${row.perRoll ? ' m' : ''} dari stok`, badge: 'bg-accent-100 text-accent-700' }
  if (row.state === 'reserved') return { text, note: `${n(row.reserved)}${row.perRoll ? ' m' : ''} di gudang, sudah dipesan`, badge: 'bg-amber-100 text-amber-800' }
  // Nama belum dikenal, tetapi ada barang mirip yang stoknya tersedia.
  if (!row.skipped && row.suggestions?.some((s) => s.free > 0)) return { text, note: 'ada yang mirip di stok', badge: 'bg-amber-100 text-amber-800' }
  return { text, note: 'stok kosong', badge: 'bg-accent-100 text-accent-700' }
}

export function summarizeStock(rows) {
  const list = (rows || []).filter(Boolean)
  if (!list.length) return null
  return {
    fromStock: list.filter((r) => r.fromStock > 0).length,
    stockValue: list.reduce((sum, r) => sum + r.stockValue, 0),
    buyValue: list.reduce((sum, r) => sum + r.buyValue, 0)
  }
}

/** "Kabel dibeli roll penuh, sisa 45 m kembali ke stok." */
export function leftoverNote(rows) {
  const left = (rows || []).filter((r) => r?.leftover > 0)
  if (!left.length) return ''
  return `Dibeli per ${left[0].buyUnit} penuh, sisa ${n(left.reduce((sum, r) => sum + r.leftover, 0))} m masuk stok.`
}

/** Jumlah yang dibeli bila `fromStock` diambil dari stok (kabel: roll penuh). */
export function buyQuantityFor(line, fromStock) {
  const short = Math.max((Number(line.remaining) || 0) - Math.max(Math.round(Number(fromStock) || 0), 0), 0)
  return line.metersPerRoll ? Math.ceil(short / line.metersPerRoll) : short
}

/** "butuh 3, 1 dari stok" atau "kurang 55 m, sisa 45 m masuk stok" di bawah nama barang yang dibeli. */
export function buyNote(line, fromStock, quantity) {
  const used = Math.max(Math.round(Number(fromStock) || 0), 0)
  const bought = line.alreadyPurchased ? `sudah ada ${n(line.alreadyPurchased)}${line.metersPerRoll ? ' m' : ''}` : ''
  if (line.metersPerRoll) {
    const short = Math.max(line.remaining - used, 0)
    const left = (Number(quantity) || 0) * line.metersPerRoll - short
    return [`kurang ${n(short)} m`, bought, left > 0 && `sisa ${n(left)} m masuk stok`].filter(Boolean).join(', ')
  }
  const source = used ? `${n(used)} dari stok` : line.stockAvailable ? `${n(line.stockAvailable)} di stok tidak dipakai` : line.reservedBy?.length ? 'stok dipesan proyek lain' : 'stok kosong'
  const extra = (Number(quantity) || 0) - Math.max(line.remaining - used, 0)
  return [`butuh ${n(line.requiredQuantity)}`, bought, source, extra > 0 && `lebih ${n(extra)} masuk stok`].filter(Boolean).join(', ')
}

/** Daftar belanja untuk supplier, satu barang per baris: "HILOOK B121HE-UC, 2 pcs". */
export function shoppingListText(items) {
  return items
    .filter((item) => item.quantity > 0 && String(item.name || '').trim())
    .map((item) => `${String(item.name).trim()}, ${n(item.quantity)}${item.unit ? ` ${item.unit}` : ''}`)
    .join('\n')
}
