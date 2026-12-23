import test from 'node:test'
import assert from 'node:assert/strict'
import { countByStatus, packagingStatus, priceChange, shortNames } from '../../utils/stockView.js'

test('status barang jual: habis, menipis di bawah 10, ada', () => {
  assert.deepEqual([0, -1, 1, 9, 10].map((stockQuantity) => packagingStatus({ stockQuantity })), ['empty', 'empty', 'low', 'low', 'ok'])
  const g = countByStatus([{ stockQuantity: 0 }, { stockQuantity: 3 }, { stockQuantity: 20 }], packagingStatus)
  assert.deepEqual([g.ok.length, g.low.length, g.empty.length], [1, 1, 1])
})

test('perubahan harga supplier', () => {
  assert.equal(priceChange({ supplierPrice: 10, lastPrice: null }), null)
  assert.equal(priceChange({ supplierPrice: 500, lastPrice: 500 }).text, 'tetap')
  assert.equal(priceChange({ supplierPrice: 520, lastPrice: 500 }).text, 'naik 4%')
  assert.equal(priceChange({ supplierPrice: 490, lastPrice: 505 }).text, 'turun 3%')
  assert.equal(priceChange({ supplierPrice: 1001, lastPrice: 1000 }).text, 'naik di bawah 1%')
  assert.equal(priceChange({ supplierPrice: 5, lastPrice: 0 }).text, 'naik')
})

test('nama barang diringkas', () => {
  assert.equal(shortNames([{ name: 'A' }, { name: 'B' }]), 'A, B')
  assert.equal(shortNames([{ name: 'A' }, { name: 'B' }, { name: 'C' }]), 'A, B, 1 lainnya')
})
