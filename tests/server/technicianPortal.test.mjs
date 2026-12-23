import { test } from 'node:test'
import assert from 'node:assert/strict'
import { paidPeriod, scopeOf, technicianPayStatus, upcomingProjects } from '../../utils/technicianPortal.js'

test('upah per periode menghitung proyek sekali', () => {
  const rows = [
    { date: '2026-12-01', amount: 500000, relatedProductId: 1 },
    { date: '2026-12-20', amount: 700000, relatedProductId: 1 },
    { date: '2026-11-30', amount: 900000, relatedProductId: 2 },
    { date: '2026-12-21', amount: 100000, relatedProductId: null }
  ]
  assert.deepEqual(paidPeriod(rows, '2026-12-01'), { amount: 1300000, count: 1 })
  assert.deepEqual(paidPeriod(rows, '2026-01-01'), { amount: 2200000, count: 2 })
})

test('lingkup kerja tidak membawa harga dan baris 0 dibuang', () => {
  const out = scopeOf([
    { name: 'Kamera', quantity: 8, unit: 'pcs', costPrice: 1, salePrice: 2, lineType: 'catalog' },
    { name: 'Pasang', quantity: 1, lineType: 'service', salePrice: 9 },
    { name: 'Batal', quantity: 0 }
  ])
  assert.equal(out.length, 2)
  assert.deepEqual(Object.keys(out[0]).sort(), ['code', 'name', 'quantity', 'service', 'unit'])
  assert.equal(out[1].unit, 'paket')
})

test('pekerjaan berikutnya: berjalan dulu, selesai tidak ikut', () => {
  const list = [
    { id: 1, status: 'done' },
    { id: 2, status: 'waiting', plannedStartDate: '2026-12-28' },
    { id: 3, status: 'waiting' },
    { id: 4, status: 'in_progress' },
    { id: 5, status: 'waiting', plannedStartDate: '2026-12-24' }
  ]
  assert.deepEqual(upcomingProjects(list).map((p) => p.id), [4, 5, 2, 3])
})

test('status upah', () => {
  assert.equal(technicianPayStatus({ wageAmount: 10, paidAmount: 4, unpaidAmount: 6 }).label, 'Sebagian dibayar')
  assert.equal(technicianPayStatus({ wageAmount: 10, paidAmount: 10, unpaidAmount: 0 }).label, 'Sudah dibayar')
})
