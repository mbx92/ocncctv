// Papan jadwal di Dashboard: jadwal satu hari dikelompokkan per teknisi di garis jam.
// Data jadwal hanya punya jam mulai, jadi lebar kotak (BLOCK_MINUTES) hanya untuk tampilan.
export const BLOCK_MINUTES = 90
const DAY_START = 8
const DAY_END = 18
export const NO_TECHNICIAN = 'Belum ada teknisi'

export function minutesOf(time) {
  const m = /^(\d{1,2}):(\d{2})/.exec(time || '')
  return m ? Number(m[1]) * 60 + Number(m[2]) : null
}

/** @returns {{ start: number, end: number, hours: number[], lanes: object[], untimed: object[] }} */
export function scheduleBoard(items) {
  const timed = items.filter((i) => minutesOf(i.time) != null)
  const untimed = items.filter((i) => minutesOf(i.time) == null)
  const starts = timed.map((i) => minutesOf(i.time))
  const startHour = Math.min(DAY_START, ...starts.map((m) => Math.floor(m / 60)))
  const endHour = Math.min(24, Math.max(DAY_END, ...starts.map((m) => Math.ceil((m + BLOCK_MINUTES) / 60))))
  const start = startHour * 60
  const end = endHour * 60
  const span = end - start

  const byName = new Map()
  for (const item of timed) {
    for (const name of item.technicians?.length ? item.technicians : [NO_TECHNICIAN]) {
      if (!byName.has(name)) byName.set(name, [])
      byName.get(name).push(item)
    }
  }
  const lanes = [...byName].map(([name, list]) => {
    // Jadwal yang bertumpuk turun ke baris berikutnya di jalur yang sama.
    const rowEnds = []
    const blocks = [...list].sort((a, b) => minutesOf(a.time) - minutesOf(b.time)).map((item) => {
      const from = minutesOf(item.time)
      const to = Math.min(from + BLOCK_MINUTES, end)
      let row = rowEnds.findIndex((e) => e <= from)
      if (row < 0) row = rowEnds.push(0) - 1
      rowEnds[row] = to
      return { item, from, to, row, left: ((from - start) / span) * 100, width: ((to - from) / span) * 100 }
    })
    return { name, blocks, rows: rowEnds.length }
  })
  lanes.sort((a, b) => (a.name === NO_TECHNICIAN) - (b.name === NO_TECHNICIAN) || a.name.localeCompare(b.name, 'id'))
  const hours = Array.from({ length: endHour - startHour + 1 }, (_, i) => startHour + i)
  return { start, end, hours, lanes, untimed }
}
