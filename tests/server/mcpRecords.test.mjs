import test from 'node:test'
import assert from 'node:assert/strict'
import { assertNotRecorded, purchaseBody, purchaseTotal, systemCostKindOf } from '../../server/utils/mcpRecords.js'
import { repricePurchase } from '../../server/utils/supplierPurchase.js'

const stock = {
  packaging: [{ id: 1, name: 'Kamera', unitsPerPurchase: 1 }, { id: 2, name: 'Kabel LAN', unitsPerPurchase: 305 }],
  materials: [{ id: 1, name: 'RJ45', unitsPerPurchase: 50 }]
}
const buy = (over) => purchaseBody({ tanggal: '2026-12-04', supplier: 'X', barang: [{ produk_id: 1, qty: 2, harga: 400000 }, { produk_id: 2, qty: 1, harga: 900000 }, { perlengkapan_id: 1, qty: 2, harga: 135000 }], ...over }, stock)

test('pembelian: semua masuk stok bila tanpa proyek; untuk proyek hanya kabel roll', () => {
  assert.deepEqual(buy().lines.map((l) => l.stockQuantity), [2, 1, 2])
  assert.deepEqual(buy({ proyek_id: 9 }).lines.map((l) => l.stockQuantity), [0, 1, 0])
  assert.equal(buy({ proyek_id: 9, barang: [{ produk_id: 1, qty: 3, harga: 1, qty_masuk_stok: 1 }] }).lines[0].stockQuantity, 1)
  assert.equal(purchaseTotal(buy({ ongkir: 10000, biaya_platform: 2500 })), 1982500)
})

test('pembelian: barang harus jelas dan ada', () => {
  assert.throws(() => buy({ barang: [{ qty: 1, harga: 1 }] }), /salah satu/)
  assert.throws(() => buy({ barang: [{ produk_id: 1, perlengkapan_id: 1, qty: 1, harga: 1 }] }), /salah satu/)
  assert.throws(() => buy({ barang: [{ produk_id: 99, qty: 1, harga: 1 }] }), /tidak ditemukan/)
})

test('catatan ganda: nominal sama dalam 3 hari ditolak', async () => {
  let asked
  const api = async (_path, { query }) => { asked = query; return [{ id: 7, date: '2026-12-02', description: 'Token', amount: 203000 }] }
  await assert.rejects(assertNotRecorded(api, { tanggal: '2026-12-01', nominal: 203000 }), /#7 2026-12-02/)
  assert.deepEqual(asked, { dateFrom: '2026-11-28', dateTo: '2026-12-04' })
  await assertNotRecorded(api, { tanggal: '2026-12-01', nominal: 203001 })
  await assertNotRecorded(api, { tanggal: '2026-12-01', nominal: 203000, tetap_catat: true })
})

test('bagi hasil rekan di proyek sistem bukan biaya proyek', () => {
  assert.equal(systemCostKindOf('partner_share', 3), 'partner_payout')
  assert.equal(systemCostKindOf('partner_share', null), null)
  assert.equal(systemCostKindOf('other', 3), null)
})

test('koreksi harga: total, ongkir, dan harga pokok dihitung ulang', () => {
  const purchase = { shippingFee: 10000, platformFee: 0 }
  const lines = [{ id: 1, quantity: 1, unitPrice: 750000 }, { id: 2, quantity: 2, unitPrice: 100000 }]
  const out = repricePurchase(purchase, lines, { lines: [{ lineId: 1, unitPrice: 650000 }] })
  assert.equal(out.totalAmount, 860000)
  assert.deepEqual(out.lines.map((l) => l.amount), [650000, 200000])
  assert.equal(repricePurchase(purchase, lines, { shippingFee: 0 }).totalAmount, 950000)
  assert.throws(() => repricePurchase(purchase, lines, { lines: [{ lineId: 3, unitPrice: 1 }] }), /bukan bagian/)
})
