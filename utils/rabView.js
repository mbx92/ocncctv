import { daysBetween, relativeDay, ymd } from './dateText.js'

// Penawaran terkirim yang belum dijawab selama ini perlu ditanyakan lagi.
export const RAB_FOLLOW_UP_DAYS = 5

const isStale = (row, today) => row.status === 'sent' && daysBetween(row.date, today) >= RAB_FOLLOW_UP_DAYS

/** Empat angka di atas daftar RAB. */
export function rabSummary(orders, today) {
  const rows = orders || []
  const total = (list) => list.reduce((sum, r) => sum + (Number(r.totalSale) || 0), 0)
  const by = (status) => rows.filter((r) => r.status === status)
  const sent = by('sent')
  const deal = by('deal')
  const answered = deal.length + by('lost').length
  const dealMonth = deal.filter((r) => ymd(r.dealDate || r.date).slice(0, 7) === String(today).slice(0, 7))
  return {
    waiting: { amount: total(sent), count: sent.length },
    dealMonth: { amount: total(dealMonth), count: dealMonth.length },
    rate: { percent: answered ? Math.round((deal.length / answered) * 100) : null, deal: deal.length, answered },
    stale: sent.filter((r) => isStale(r, today)).length
  }
}

/** Keterangan kecil di bawah tanggal RAB. */
export function rabAge(row, today) {
  if (row.status === 'deal') return { text: 'jadi proyek', bad: false }
  if (row.status === 'lost') return { text: 'ditutup', bad: false }
  return { text: relativeDay(row.date, today), bad: isStale(row, today) }
}
