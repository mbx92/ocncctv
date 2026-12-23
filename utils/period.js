import { daysBetween, ymd } from './dateText.js'
import { addDays } from './subscriptions.js'

const MONTHS = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember']

// Pilihan tanggal untuk filter daftar.
export const PERIOD_OPTIONS = [
  { value: '', label: 'Semua tanggal' },
  { value: 'month', label: 'Bulan ini' },
  { value: 'last', label: 'Bulan lalu' },
  { value: '30', label: '30 hari terakhir' },
  { value: 'year', label: 'Tahun ini' },
  { value: 'range', label: 'Pilih tanggal…' }
]

function previousMonth(today) {
  const [y, m] = today.split('-').map(Number)
  return m === 1 ? `${y - 1}-12` : `${y}-${String(m - 1).padStart(2, '0')}`
}

export function inPeriod(value, period, { today, from = '', to = '' }) {
  if (!period) return true
  const date = ymd(value)
  if (period === 'month') return date.slice(0, 7) === today.slice(0, 7)
  if (period === 'last') return date.slice(0, 7) === previousMonth(today)
  if (period === 'year') return date.slice(0, 4) === today.slice(0, 4)
  if (period === '30') return !!date && daysBetween(date, today) >= 0 && daysBetween(date, today) < 30
  return (!from || date >= from) && (!to || date <= to)
}

/** Judul periode: "Desember 2026", "Tahun 2026", "Semua tanggal". */
export function periodTitle(period, today) {
  if (period === 'month' || period === 'last') {
    const [y, m] = (period === 'month' ? today : previousMonth(today)).split('-')
    return `${MONTHS[Number(m) - 1]} ${y}`
  }
  if (period === 'year') return `Tahun ${today.slice(0, 4)}`
  if (period === '30') return '30 hari terakhir'
  return period === 'range' ? 'Tanggal pilihan' : 'Semua tanggal'
}

/** Keterangan kecil di bawah angka: "bulan ini", "tahun ini". */
export function periodNote(period) {
  return { month: 'bulan ini', last: 'bulan lalu', year: 'tahun ini', 30: '30 hari terakhir', range: 'tanggal pilihan' }[period] || 'semua tanggal'
}

/** Batas tanggal untuk laporan: 'month', '30', 'year'. */
export function reportRange(period, today) {
  if (period === '30') return { dateFrom: addDays(today, -29), dateTo: today }
  if (period === 'year') return { dateFrom: `${today.slice(0, 4)}-01-01`, dateTo: today }
  return { dateFrom: `${today.slice(0, 7)}-01`, dateTo: today }
}

/** "1 sampai 23 Desember 2026"; bulan dan tahun ditulis sekali bila sama. */
export function rangeText(from, to) {
  const part = (value) => {
    const s = ymd(value)
    if (!s) return null
    const [y, m, d] = s.split('-').map(Number)
    return { y, m, d, text: `${d} ${MONTHS[m - 1]} ${y}` }
  }
  const a = part(from)
  const b = part(to)
  if (!a && !b) return 'Semua tanggal'
  if (!a) return `Sampai ${b.text}`
  if (!b) return `Sejak ${a.text}`
  if (ymd(from) === ymd(to)) return b.text
  if (a.y !== b.y) return `${a.text} sampai ${b.text}`
  return a.m === b.m ? `${a.d} sampai ${b.text}` : `${a.d} ${MONTHS[a.m - 1]} sampai ${b.text}`
}

/** "2026-12" jadi "Desember 2026". */
export function monthName(key) {
  const [y, m] = String(key).split('-')
  return `${MONTHS[Number(m) - 1]} ${y}`
}
