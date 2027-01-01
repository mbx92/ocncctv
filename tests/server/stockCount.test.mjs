import { test } from 'node:test'
import assert from 'node:assert/strict'
import { compareCount, parseCountInput, planLotCorrection } from '../../server/utils/stockCount.js'

const items = {
  packaging: [{ id: 1, name: 'Kamera', unit: 'pcs', pricePerUnit: 400000, stockQuantity: -6 }],
  materials: [{ id: 1, name: 'RJ45', unit: 'pcs', pricePerUnit: 2600, stockQuantity: 144 }]
}
const parse = (lines) => parseCountInput({ date: '2027-01-02', lines }).lines
const goods = (over) => ({ itemType: 'packaging', itemId: 1, counted: 3, ...over })

test('selisih dihitung dari stok tercatat, termasuk yang minus', () => {
  const rows = compareCount(parse([goods(), { itemType: 'material', itemId: 1, counted: 140 }]), items)
  assert.deepEqual(rows.map((r) => r.diff), [9, -4])
})

test('masukan yang meragukan ditolak', () => {
  assert.throws(() => parse([goods({ counted: null })]), /angka bulat/)
  assert.throws(() => parse([goods({ counted: 1.5 })]), /angka bulat/)
  assert.throws(() => parse([goods(), goods({ counted: 4 })]), /dua kali/)
  assert.throws(() => parse([{ itemType: 'packaging', counted: 1 }]), /Nama barang baru/)
  assert.throws(() => compareCount(parse([{ itemType: 'packaging', name: 'kamera', counted: 1 }]), items), /sudah terdaftar/)
  assert.throws(() => compareCount(parse([goods({ itemId: 9 })]), items), /tidak ditemukan/)
  assert.throws(() => compareCount(parse([goods({ expected: 2 })]), items), /tadi 2, sekarang -6/)
})

test('sisa lot mengikuti hitungan', () => {
  const lots = [{ id: 2, receivedDate: '2026-12-04', remaining: 3 }, { id: 1, receivedDate: '2026-09-01', remaining: 2 }, { id: 3, receivedDate: '2026-01-01', remaining: 0 }]
  assert.deepEqual(planLotCorrection(lots, 5), { add: 0, take: [] })
  assert.deepEqual(planLotCorrection(lots, 8), { add: 3, take: [] })
  assert.deepEqual(planLotCorrection(lots, 1), { add: 0, take: [{ lotId: 1, quantity: 2 }, { lotId: 2, quantity: 2 }] })
})
