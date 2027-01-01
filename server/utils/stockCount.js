import { eq, inArray } from 'drizzle-orm'
import { stockStatusFromQuantity } from './materialType.js'
import { createMissingPurchaseLots } from './stockRepair.js'

const MAX_QTY = 10_000_000
const fail = (statusMessage, statusCode = 400) => createError({ statusCode, statusMessage })
const clean = (value, max) => String(value || '').trim().slice(0, max)

/** Periksa masukan opname. Baris tanpa itemId adalah barang baru dan wajib punya nama. */
export function parseCountInput(body = {}) {
  const date = String(body.date || '')
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date) || Number.isNaN(Date.parse(date))) throw fail('Tanggal hitung tidak valid')
  if (!Array.isArray(body.lines) || !body.lines.length) throw fail('Isi jumlah fisik minimal satu barang')
  const seen = new Set()
  const lines = body.lines.map((line) => {
    if (!['packaging', 'material'].includes(line?.itemType)) throw fail('Jenis barang tidak valid')
    const counted = line.counted
    if (!Number.isInteger(counted) || counted < 0 || counted > MAX_QTY) throw fail('Jumlah fisik harus angka bulat, 0 atau lebih')
    const base = { itemType: line.itemType, counted }
    if (line.itemId != null) {
      const itemId = Number(line.itemId)
      if (!Number.isInteger(itemId) || itemId <= 0) throw fail('Barang tidak valid')
      const key = `${line.itemType}:${itemId}`
      if (seen.has(key)) throw fail('Ada barang yang dihitung dua kali')
      seen.add(key)
      return { ...base, itemId, expected: Number.isInteger(line.expected) ? line.expected : null }
    }
    const name = clean(line.name, 200)
    if (!name) throw fail('Nama barang baru wajib diisi')
    const key = `${line.itemType}:${name.toLowerCase()}`
    if (seen.has(key)) throw fail(`Barang baru "${name}" ditulis dua kali`)
    seen.add(key)
    const pricePerUnit = Math.round(Number(line.pricePerUnit) || 0)
    if (pricePerUnit < 0 || pricePerUnit > 2_000_000_000) throw fail(`Harga modal "${name}" tidak valid`)
    return { ...base, itemId: null, name, unit: clean(line.unit, 20) || 'pcs', pricePerUnit }
  })
  return { date, note: clean(body.note, 500) || null, lines }
}

/** Bandingkan hitungan dengan stok tercatat. Ditolak bila stok berubah sejak dihitung. */
export function compareCount(lines, { packaging, materials }) {
  const maps = { packaging: new Map(packaging.map((r) => [r.id, r])), material: new Map(materials.map((r) => [r.id, r])) }
  const names = { packaging: new Set(packaging.map((r) => r.name.trim().toLowerCase())), material: new Set(materials.map((r) => r.name.trim().toLowerCase())) }
  const moved = []
  const rows = lines.map((line) => {
    if (line.itemId == null) {
      if (names[line.itemType].has(line.name.toLowerCase())) throw fail(`"${line.name}" sudah terdaftar. Isi jumlahnya di daftar barang.`)
      return { itemType: line.itemType, itemId: null, name: line.name, unit: line.unit, pricePerUnit: line.pricePerUnit, before: 0, counted: line.counted, diff: line.counted, isNew: true }
    }
    const item = maps[line.itemType].get(line.itemId)
    if (!item) throw fail(`${line.itemType === 'packaging' ? 'Produk' : 'Perlengkapan'} #${line.itemId} tidak ditemukan`, 404)
    if (line.expected != null && line.expected !== item.stockQuantity) moved.push(`${item.name} (tadi ${line.expected}, sekarang ${item.stockQuantity})`)
    return { itemType: line.itemType, itemId: item.id, name: item.name, unit: item.unit, pricePerUnit: item.pricePerUnit, before: item.stockQuantity, counted: line.counted, diff: line.counted - item.stockQuantity, isNew: false }
  })
  if (moved.length) throw fail(`Stok berubah sejak dihitung: ${moved.slice(0, 3).join(', ')}${moved.length > 3 ? `, dan ${moved.length - 3} lainnya` : ''}. Periksa lagi jumlahnya.`, 409)
  return rows
}

/**
 * Samakan sisa lot dengan hitungan: kekurangan diambil dari lot terlama,
 * kelebihan menjadi lot baru (add).
 */
export function planLotCorrection(lots, counted) {
  const open = lots.filter((lot) => lot.remaining > 0).sort((a, b) => String(a.receivedDate).localeCompare(String(b.receivedDate)) || a.id - b.id)
  let over = open.reduce((sum, lot) => sum + lot.remaining, 0) - counted
  if (over <= 0) return { add: Math.abs(over), take: [] }
  const take = []
  for (const lot of open) {
    if (over <= 0) break
    const quantity = Math.min(lot.remaining, over)
    take.push({ lotId: lot.id, quantity })
    over -= quantity
  }
  return { add: 0, take }
}

// for('update') menahan perubahan stok lain sampai opname selesai.
async function loadItems(tx, schema, lines, lock) {
  const ids = (type) => lines.filter((l) => l.itemType === type && l.itemId).map((l) => l.itemId)
  const all = async (table, wanted) => {
    if (lock && wanted.length) await tx.select({ id: table.id }).from(table).where(inArray(table.id, wanted)).orderBy(table.id).for('update')
    return tx.select().from(table)
  }
  return { packaging: await all(schema.packaging, ids('packaging')), materials: await all(schema.materials, ids('material')) }
}

export async function previewStockCount(db, schema, { lines }) {
  return compareCount(lines, await loadItems(db, schema, lines, false))
}

export async function applyStockCount(tx, schema, { date, note, username, lines }) {
  const items = await loadItems(tx, schema, lines, true)
  const rows = compareCount(lines, items)
  const [count] = await tx.insert(schema.stockCounts).values({ date, note, username }).returning()

  for (const row of rows.filter((r) => r.isNew)) {
    const values = { name: row.name, unit: row.unit, pricePerUnit: row.pricePerUnit, stockQuantity: 0 }
    const [created] = row.itemType === 'packaging'
      ? await tx.insert(schema.packaging).values(values).returning()
      : await tx.insert(schema.materials).values(values).returning()
    row.itemId = created.id
    if (row.itemType === 'material') items.materials.push(created)
  }

  const goods = rows.filter((r) => r.itemType === 'packaging')
  if (goods.length) {
    const ids = goods.map((r) => r.itemId)
    await createMissingPurchaseLots(tx, schema, ids)
    const lots = await tx.select().from(schema.packagingLots).where(inArray(schema.packagingLots.packagingId, ids))
    const moves = lots.length ? await tx.select().from(schema.packagingLotMoves).where(inArray(schema.packagingLotMoves.lotId, lots.map((l) => l.id))) : []
    const used = new Map()
    for (const move of moves) used.set(move.lotId, (used.get(move.lotId) || 0) + move.quantity)
    for (const row of goods) {
      const own = lots.filter((l) => l.packagingId === row.itemId).map((l) => ({ ...l, remaining: l.quantityIn - (used.get(l.id) || 0) }))
      const { add, take } = planLotCorrection(own, row.counted)
      if (add) await tx.insert(schema.packagingLots).values({ packagingId: row.itemId, source: 'opening', quantityIn: add, unitCost: row.pricePerUnit, receivedDate: date })
      if (take.length) await tx.insert(schema.packagingLotMoves).values(take.map((t) => ({ ...t, date, affectsStock: true, stockCountId: count.id })))
      await tx.update(schema.packaging).set({ stockQuantity: row.counted }).where(eq(schema.packaging.id, row.itemId))
    }
  }

  for (const row of rows.filter((r) => r.itemType === 'material')) {
    const item = items.materials.find((m) => m.id === row.itemId)
    await tx
      .update(schema.materials)
      .set({ stockQuantity: row.counted, stockStatus: stockStatusFromQuantity(row.counted, item.lowStockQuantity) })
      .where(eq(schema.materials.id, row.itemId))
  }

  await tx.insert(schema.stockCountLines).values(rows.map(({ diff: _diff, ...row }) => ({ ...row, countId: count.id })))
  return { count, lines: rows }
}
