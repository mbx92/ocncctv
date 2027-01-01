import { test } from 'node:test'
import assert from 'node:assert/strict'
import { allocateStock, freeForProject, planRabStock } from '../../server/utils/stockReserve.js'
import { planRabPurchase, purchaseLineFromItem } from '../../server/utils/rabPurchase.js'
import { actualGoodsCost, lotUnitCost, usesActualCost } from '../../server/utils/projectCost.js'
import { planLotUsage } from '../../server/utils/projectStockUse.js'
import { summarizeProjectRevenue } from '../../server/utils/projectRevenue.js'
import { buyNote, buyQuantityFor, shoppingListText } from '../../utils/rabStock.js'

const camera = { id: 1, name: 'HILOOK B121HE-UC', unit: 'pcs', unitsPerPurchase: 1, pricePerUnit: 380000, stockQuantity: 3 }
const cable = { id: 2, name: 'Kabel LAN Spectra Cat 5e FTP', unit: 'meter', purchaseUnit: 'roll', unitsPerPurchase: 100, pricePerUnit: 1700, stockQuantity: 145 }
const packagingList = [camera, cable]
const res = (free, projects = []) => ({ free, reserved: projects.reduce((a, p) => a + p.quantity, 0), projects })
const camLine = (quantity, over) => ({ id: 1, lineType: 'catalog', name: camera.name, unit: 'pcs', quantity, costPrice: 403000, ...over })
const cableLine = (quantity) => ({ id: 2, lineType: 'catalog', name: cable.name, unit: 'm', quantity, costPrice: 1750 })

test('stok dibagi: barang milik proyek dulu, lalu urutan deal', () => {
  const out = allocateStock(5, [{ projectId: 1, need: 4, own: 0 }, { projectId: 2, need: 3, own: 3 }])
  assert.equal(out.free, 0)
  assert.deepEqual(out.projects.map((p) => [p.projectId, p.quantity]), [[1, 2], [2, 3]])
  assert.equal(allocateStock(-6, [{ projectId: 1, need: 2 }]).free, 0)
  assert.equal(freeForProject(out, 1), 2)
})

const check = (lines, reservations, links = new Map()) => planRabStock(lines, { packagingList, links, reservations })

test('RAB: sebagian dari stok, sisanya dibeli', () => {
  const [row] = check([camLine(3)], new Map([[1, res(1, [{ projectId: 9, name: 'A', quantity: 2 }])]]))
  assert.deepEqual([row.fromStock, row.buy, row.state, row.reserved], [1, 2, 'partial', 2])
  assert.equal(row.buyValue, 806000)
})

test('RAB: kabel dihitung meter, dibeli per roll penuh', () => {
  const [row] = check([cableLine(100)], new Map([[2, res(45)]]))
  assert.deepEqual([row.fromStock, row.buy, row.buyUnit, row.leftover], [45, 1, 'roll', 45])
})

test('RAB: dua baris barang sama tidak memakai stok dua kali, jasa diabaikan', () => {
  const rows = check([camLine(2), camLine(2), { lineType: 'service', name: 'Pasang', quantity: 1 }], new Map([[1, res(3)]]))
  assert.deepEqual([rows[0].fromStock, rows[1].fromStock, rows[1].buy, rows[2]], [2, 1, 1, null])
})

const plan = (lines, stock, bought = new Map()) => planRabPurchase({
  scopeLines: lines, packagingList, links: new Map(), catalogMap: new Map(), purchasedByPackaging: bought, stockFor: stock
})
const has = (free, over = {}) => ({ free, own: 0, taken: 0, ownTaken: 0, reservedBy: [], ...over })

test('beli kebutuhan: hanya kekurangan setelah stok', () => {
  const { lines } = plan([camLine(3), cableLine(100)], new Map([[1, has(1)], [2, has(45)]]))
  assert.deepEqual(lines.map((l) => [l.fromStock, l.quantity, l.unit]), [[1, 2, 'pcs'], [45, 1, 'roll']])
  assert.equal(lines[1].unitPrice, 175000)
  assert.equal(plan([camLine(1)], new Map([[1, has(1)]])).lines[0].quantity, 0)
})

test('beli kebutuhan: yang sudah dibeli tidak diminta lagi', () => {
  const unit = plan([camLine(3)], new Map([[1, has(1)]]), new Map([[1, { quantity: 2, stocked: 0 }]]))
  assert.deepEqual([unit.lines[0].remaining, unit.lines[0].quantity], [1, 0])
  const roll = plan([cableLine(100)], new Map([[2, has(145, { own: 100 })]]), new Map([[2, { quantity: 1, stocked: 1 }]]))
  assert.equal(roll.lines.length, 0)
  assert.equal(roll.skippedLines.length, 1)
})

test('isian nota: harga wajib, mengurangi stok menambah yang dibeli', () => {
  const line = { name: 'Kamera', remaining: 3, fromStock: 1, metersPerRoll: null }
  assert.throws(() => purchaseLineFromItem(line, { quantity: 2 }), /harga nota/)
  assert.throws(() => purchaseLineFromItem(line, { quantity: 0, unitPrice: 5 }), /Jumlah beli/)
  assert.equal(purchaseLineFromItem(line, { quantity: 2, unitPrice: 5, fromStock: 1 }).stockQuantity, 0)
  assert.equal(purchaseLineFromItem(line, { quantity: 3, unitPrice: 5, fromStock: 0 }).stockQuantity, 0)
  assert.equal(purchaseLineFromItem(line, { quantity: 5, unitPrice: 5, fromStock: 1 }).stockQuantity, 3)
  assert.equal(buyQuantityFor(line, 0), 3)
  const roll = { remaining: 100, metersPerRoll: 100, fromStock: 45 }
  assert.deepEqual([buyQuantityFor(roll, 45), buyQuantityFor(roll, 100)], [1, 0])
  assert.equal(buyNote(roll, 45, 1), 'kurang 55 m, sisa 45 m masuk stok')
})

test('modal nyata: nota, stok lama, lalu perkiraan RAB untuk sisanya', () => {
  const cost = actualGoodsCost({
    needs: [
      { packagingId: 1, quantity: 3, unitCost: 403000, cost: 1209000 },
      { packagingId: 2, quantity: 100, unitCost: 1750, cost: 175000 },
      { packagingId: null, quantity: 1, unitCost: 90000, cost: 90000 }
    ],
    uses: [{ packagingId: 1, quantity: 2, unitCost: 390000, own: true }, { packagingId: 2, quantity: 45, unitCost: 1700, own: false }],
    held: [{ packagingId: 2, quantity: 100, unitCost: 1600 }]
  })
  assert.deepEqual(cost, { bought: 780000 + 88000, stock: 76500, estimate: 403000 + 90000, total: 1437500 })
})

test('harga lot memuat bagian ongkir, dan hanya proyek 2027 memakai modal nyata', () => {
  assert.equal(lotUnitCost({ quantityIn: 10 }, { amount: 100000 }, { totalAmount: 220000, shippingFee: 20000, platformFee: 0 }), 11000)
  assert.equal(lotUnitCost({ quantityIn: 10, unitCost: 7000 }, null, null, { pricePerUnit: 9000 }), 7000)
  assert.equal(usesActualCost({ createdAt: '2026-12-31' }), false)
  assert.equal(usesActualCost({ createdAt: '2027-01-01' }), true)
  const lines = [{ lineType: 'catalog', quantity: 1, costPrice: 100, salePrice: 200 }]
  assert.equal(summarizeProjectRevenue(lines, []).profit, 100)
  assert.equal(summarizeProjectRevenue(lines, [], 0, 0, 0, 0, { total: 80 }).profit, 120)
})

test('kelebihan lot proyek lain boleh dipakai, yang ditahan tidak', () => {
  const lots = [{ id: 1, originProjectId: 5, receivedDate: '2027-01-02', remaining: 100 }]
  const base = { lots, need: 80, stock: 100, projectId: 6, openProjectIds: new Set([5]) }
  assert.deepEqual(planLotUsage({ ...base, holds: new Map([[5, 55]]) }), [{ lotId: 1, quantity: 45 }])
  assert.deepEqual(planLotUsage(base), [])
})

test('daftar belanja: satuan beli, tanpa harga, yang 0 dilewati', () => {
  const items = [{ name: 'HILOOK B121HE-UC ', quantity: 2, unit: 'pcs' }, { name: 'Kabel', quantity: 1, unit: 'roll' }, { name: 'HDD', quantity: 0, unit: 'pcs' }]
  assert.equal(shoppingListText(items), 'HILOOK B121HE-UC, 2 pcs\nKabel, 1 roll')
})
