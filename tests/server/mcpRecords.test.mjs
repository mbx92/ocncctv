import test from 'node:test'
import assert from 'node:assert/strict'
import { assertNewDeposit, assertNewSystemProject, assertNewTermin, assertNotRecorded, contractTerms, purchaseBody, purchaseTotal, systemCostKindOf, systemProjectBody } from '../../server/utils/mcpRecords.js'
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

test('setoran modal ganda: hanya setoran dalam 3 hari yang diperiksa', async () => {
  let asked
  const api = async (path, { query }) => { asked = { path, ...query }; return { transactions: [{ id: 4, date: '2026-12-08', notes: null, amount: 335000 }] } }
  await assert.rejects(assertNewDeposit(api, { tanggal: '2026-12-07', nominal: 335000 }), /setoran modal Rp 335\.000 .*#4 2026-12-08 "tanpa catatan"/)
  assert.deepEqual(asked, { path: '/api/capital', type: 'deposit', dateFrom: '2026-12-04', dateTo: '2026-12-10' })
  await assertNewDeposit(api, { tanggal: '2026-12-07', nominal: 335001 })
  await assertNewDeposit(api, { tanggal: '2026-12-07', nominal: 335000, tetap_catat: true })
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

test('proyek sistem: hanya kunci yang diisi yang dikirim; nama dan klien kembar ditolak', () => {
  assert.deepEqual(systemProjectBody({ id: 1, tahap: 'uat', catatan: undefined }), { stage: 'uat' })
  assert.throws(() => systemProjectBody({ id: 1 }), /Tidak ada yang diubah/)
  const ada = [{ id: 4, name: 'Sistem BUMDes', customerName: 'Pemecutan' }]
  assert.throws(() => assertNewSystemProject(ada, { nama: 'sistem bumdes ', klien: 'PEMECUTAN' }), /#4/)
  assertNewSystemProject(ada, { nama: 'Sistem BUMDes', klien: 'Desa lain' })
  assert.throws(() => assertNewTermin([{ id: 9, label: 'DP', amount: 5000 }], 'dp'), /#9, Rp 5\.000/)
})

test('kontrak sistem: termin harus pas, persen selalu berjumlah 100', () => {
  const kosong = { stage: 'prospect', quotes: [], execution: { payments: [] } }
  const termin = (...n) => n.map((nominal, i) => ({ nama: `T${i}`, nominal }))
  const persen = (total, list) => contractTerms(kosong, { nilai_kontrak: total, termin: list }).map((t) => t.percent)
  assert.deepEqual(persen(3, termin(1, 1, 1)), [33.33, 33.34, 33.33])
  const tujuh = persen(45_500_000, termin(20_000_000, 5_500_000, 19_999_999, 1))
  assert.equal(Math.round(tujuh.reduce((s, p) => s + p, 0) * 100), 10000)
  assert.ok(tujuh.every((p) => p >= 0))
  assert.throws(() => persen(10, termin(4, 5)), /tidak sama/)
  assert.throws(() => persen(10, [{ nama: 'DP', nominal: 5 }, { nama: 'dp', nominal: 5 }]), /sudah ada/)
  const coba = (over) => () => contractTerms({ ...kosong, ...over }, { nilai_kontrak: 1, termin: termin(1) })
  assert.throws(coba({ quotes: [{}] }), /di aplikasi/)
  assert.throws(coba({ execution: { payments: [{}] } }), /di aplikasi/)
  assert.throws(coba({ businessModel: 'investment' }), /investasi/)
  assert.throws(coba({ stage: 'cancelled' }), /batal/)
})
