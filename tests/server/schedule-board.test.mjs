import { test } from 'node:test'
import assert from 'node:assert/strict'
import { NO_TECHNICIAN, scheduleBoard } from '../../utils/scheduleBoard.js'

test('jadwal bersama muncul di jalur tiap teknisi, tanpa teknisi di urutan terakhir', () => {
  const board = scheduleBoard([
    { id: 1, time: '15:30', technicians: [] },
    { id: 2, time: '08:30', technicians: ['Rizky', 'Agus'] }
  ])
  assert.deepEqual(board.lanes.map((l) => l.name), ['Agus', 'Rizky', NO_TECHNICIAN])
  assert.equal(board.lanes[0].blocks[0].item.id, 2)
})

test('jadwal yang bertumpuk turun baris, yang tidak bertumpuk tetap sebaris', () => {
  const at = (id, time) => ({ id, time, technicians: ['Agus'] })
  const [lane] = scheduleBoard([at(1, '09:00'), at(2, '10:00'), at(3, '10:30')]).lanes
  assert.deepEqual(lane.blocks.map((b) => b.row), [0, 1, 0])
  assert.equal(lane.rows, 2)
})

test('garis jam melebar untuk jadwal pagi dan malam, tidak lewat tengah malam', () => {
  const board = scheduleBoard([{ id: 1, time: '06:15', technicians: [] }, { id: 2, time: '23:30', technicians: [] }])
  assert.equal(board.hours[0], 6)
  assert.equal(board.hours.at(-1), 24)
  assert.ok(board.lanes[0].blocks.every((b) => b.left >= 0 && b.left + b.width <= 100.001))
})

test('jadwal tanpa jam dipisah dari garis jam', () => {
  const board = scheduleBoard([{ id: 1, time: null, technicians: ['Agus'] }])
  assert.equal(board.lanes.length, 0)
  assert.equal(board.untimed.length, 1)
})
