import test from 'node:test'
import assert from 'node:assert/strict'
import { saleCogs } from '../../server/utils/salesAggregate.js'
import { summarizeProjectRevenue } from '../../server/utils/projectRevenue.js'

const miniPc = { lineType: 'product', quantity: 1, costPrice: 3586660, salePrice: 5500000 }

test('proyek tanpa RAB memakai modal barang di proyeknya', () => {
  const finance = { rab: null, summary: summarizeProjectRevenue([miniPc], []) }
  assert.equal(saleCogs({ productId: 20, customOrderId: null }, finance), 3586660)
})

test('perlengkapan terpakai ikut, upah dan pengeluaran proyek tidak (sudah jadi biaya operasional)', () => {
  const finance = {
    rab: null,
    summary: summarizeProjectRevenue(
      [
        { lineType: 'product', quantity: 6, costPrice: 1750, salePrice: 5000 },
        { lineType: 'product', quantity: 1, costPrice: 25000, salePrice: 50000 },
        { lineType: 'service', quantity: 1, costPrice: 0, salePrice: 50000 }
      ],
      [{ amount: 100000 }],
      10400,
      50000,
      20000
    )
  }
  assert.equal(saleCogs({ productId: 12, customOrderId: null }, finance), 45900)
})

test('proyek dengan RAB tetap memakai modal proyeknya', () => {
  const finance = { rab: { id: 1 }, summary: { goodsCost: 4288000 } }
  assert.equal(saleCogs({ productId: 1, customOrderId: 1 }, finance, { total: 999 }), 4288000)
})

test('RAB yang tidak tertaut ke proyek memakai modal RAB-nya', () => {
  assert.equal(saleCogs({ productId: null, customOrderId: 5 }, null, { total: 700 }), 700)
  assert.equal(saleCogs({ productId: 9, customOrderId: 5 }, { rab: null, summary: { goodsCost: 0 } }, { total: 700 }), 700)
})

test('penjualan tanpa proyek dan RAB modalnya nol', () => {
  assert.equal(saleCogs({ productId: null, customOrderId: null }, null), 0)
})
