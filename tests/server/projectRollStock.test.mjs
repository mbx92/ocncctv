import { test } from 'node:test'
import assert from 'node:assert/strict'
import { planLotUsage } from '../../server/utils/projectRollStock.js'

const lots = [
  { id: 1, originProjectId: 8, receivedDate: '2026-09-29', remaining: 100 },
  { id: 2, originProjectId: 16, receivedDate: '2026-12-04', remaining: 300 },
  { id: 3, originProjectId: 20, receivedDate: '2026-01-01', remaining: 100 }
]
const plan = (over) => planLotUsage({ lots, need: 400, stock: 500, projectId: 16, openProjectIds: new Set([16, 20]), ...over })

test('lot proyek sendiri dulu, lalu sisa proyek yang sudah selesai', () => {
  assert.deepEqual(plan(), [{ lotId: 2, quantity: 300 }, { lotId: 1, quantity: 100 }])
  assert.deepEqual(plan({ need: 80 }), [{ lotId: 2, quantity: 80 }])
})

test('lot proyek lain yang masih berjalan tidak diambil', () => {
  assert.equal(plan({ need: 900 }).some((p) => p.lotId === 3), false)
})

test('tidak melebihi stok yang tercatat', () => {
  assert.deepEqual(plan({ stock: 50 }), [{ lotId: 2, quantity: 50 }])
  assert.deepEqual(plan({ stock: -2 }), [])
})
