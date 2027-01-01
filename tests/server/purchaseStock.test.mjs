import test from 'node:test'
import assert from 'node:assert/strict'
import { netStockChanges } from '../../server/utils/supplierPurchase.js'

const items = { 'packaging:1': { unit: 'pcs' }, 'packaging:2': { unit: 'meter', unitsPerPurchase: 305 }, 'material:1': { unit: 'pcs', unitsPerPurchase: 50 } }
const net = (a, b) => netStockChanges(a, b, (type, id) => items[`${type}:${id}`])
const product = (packagingId, stockQuantity) => ({ itemType: 'packaging', packagingId, stockQuantity })
const supply = (stockQuantity) => ({ itemType: 'material', materialId: 1, stockQuantity })

test('simpan ulang tanpa ubah qty tidak mengubah stok', () => {
  assert.deepEqual(net([product(1, 5), supply(2)], [product(1, 5), supply(2)]), [])
  assert.deepEqual(net([product(1, 5)], [product(1, 2), product(1, 3)]), [])
})

test('ubah qty, ganti barang, dan hapus memakai satuan stok', () => {
  assert.deepEqual(net([product(2, 1)], [product(2, 3)]), [{ itemType: 'packaging', itemId: 2, delta: 610 }])
  assert.deepEqual(net([product(1, 4)], [supply(1)]).map((r) => r.delta), [-4, 50])
  assert.deepEqual(net([supply(2)], []).map((r) => r.delta), [-100])
})
