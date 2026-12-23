import { daysBetween, ymd } from './dateText.js'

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
