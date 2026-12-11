import test from 'node:test'
import assert from 'node:assert/strict'
import { stockDelta } from '../../server/utils/productionStock.js'

test('stockDelta: hasil selalu bilangan bulat untuk kolom stok integer', () => {
  assert.equal(stockDelta(-1.5), -2)
  assert.equal(stockDelta(1.5), 2)
  assert.equal(stockDelta(0.4), 0)
  assert.equal(stockDelta(-2.6), -3)
  assert.equal(stockDelta(7), 7)
})

test('stockDelta: pengurangan dan pengembalian stok simetris', () => {
  for (const qty of [0.5, 1.5, 2.5, 3.49, 10.5]) {
    assert.equal(stockDelta(-qty) + stockDelta(qty), 0, `qty ${qty}`)
  }
})

test('stockDelta: nilai kosong / tidak valid jadi 0', () => {
  assert.equal(stockDelta(undefined), 0)
  assert.equal(stockDelta(null), 0)
  assert.equal(stockDelta('abc'), 0)
})
