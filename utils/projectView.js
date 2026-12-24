import { normalizeProductStatus } from './productStatus.js'
import { daysBetween, shortDate, ymd } from './dateText.js'

// Urutan kelompok di daftar proyek: yang sedang dikerjakan dulu.
export const PROJECT_GROUPS = ['in_progress', 'waiting', 'pending', 'done']

const money = (value) => Math.max(Math.round(Number(value) || 0), 0)
const rupiah = (value) => 'Rp ' + String(money(value)).replace(/\B(?=(\d{3})+(?!\d))/g, '.')

/** Tanggal yang paling relevan untuk status proyek. */
export function projectSchedule(p) {
  const status = normalizeProductStatus(p.status)
  const planned = ymd(p.plannedStartDate)
  const started = ymd(p.startedAt)
  const done = ymd(p.completedAt)
  if ((status === 'done' || status === 'pending') && done) return { date: done, kind: 'Selesai' }
  if (status !== 'waiting' && started) return { date: started, kind: 'Mulai' }
  if (planned) return { date: planned, kind: 'Rencana' }
  if (started) return { date: started, kind: 'Mulai' }
  const created = ymd(p.createdAt)
  return { date: created, kind: created ? 'Dibuat' : '' }
}

/** Persen terbayar, sisa tagihan, dan kalimat pendek untuk daftar proyek. */
export function projectPaymentView(p, today) {
  const status = p.payment?.status || 'none'
  const dp = money(p.downPaymentTotal)
  const value = money(p.revenue)
  if (status === 'paid') {
    return { status, percent: 100, remaining: 0, title: 'Lunas', note: p.payment.paidAt ? `dibayar ${shortDate(p.payment.paidAt, today)}` : '', bad: false }
  }
  if (status === 'unpaid' || status === 'overdue') {
    const due = money(p.payment.due)
    const late = status === 'overdue' ? daysBetween(p.payment.dueDate, today) : 0
    return {
      status,
      percent: dp + due ? Math.round((dp / (dp + due)) * 100) : 0,
      remaining: due,
      title: status === 'overdue' ? 'Jatuh tempo' : 'Belum lunas',
      note: status === 'overdue' ? `lewat ${late} hari, sisa ${rupiah(due)}` : `sisa ${rupiah(due)}${p.payment.dueDate ? `, tempo ${shortDate(p.payment.dueDate, today)}` : ''}`,
      bad: status === 'overdue'
    }
  }
  const remaining = Math.max(value - dp, 0)
  if (status === 'dp') {
    const percent = value ? Math.min(Math.round((dp / value) * 100), 100) : 0
    return { status, percent, remaining, title: value ? `DP ${percent}%` : `DP ${rupiah(dp)}`, note: value ? `sisa ${rupiah(remaining)}` : 'nilai belum diisi', bad: false }
  }
  return { status, percent: 0, remaining, title: 'Belum ditagih', note: 'DP belum masuk', bad: false }
}

/**
 * Susun daftar menjadi kelompok status. `all` = semua yang cocok filter,
 * `rows` = yang tampil di halaman ini.
 */
export function groupProjects(rows, all) {
  const key = (p) => normalizeProductStatus(p.status)
  return PROJECT_GROUPS.map((status) => {
    const shown = rows.filter((p) => key(p) === status)
    if (!shown.length) return null
    const every = all.filter((p) => key(p) === status)
    const remaining = every.reduce((sum, p) => sum + (p.pay?.remaining || 0), 0)
    const count = shown.length < every.length ? `${shown.length} dari ${every.length} proyek` : `${every.length} proyek`
    const note = status === 'pending' && every.every((p) => p.erpProjectId)
      ? ', masuk dari ERP'
      : remaining ? `, sisa tagihan ${rupiah(remaining)}` : ''
    return { status, rows: shown, text: count + note }
  }).filter(Boolean)
}

/**
 * Lima tahap proyek untuk panel gelap. Tepat satu tahap berstatus `current`
 * sampai semuanya selesai.
 */
export function projectSteps({ project, sale, today }) {
  const phase = normalizeProductStatus(project.status)
  const rab = project.rab
  const firstDp = (project.downPayments || []).filter((d) => money(d.amount)).map((d) => ymd(d.date)).sort()[0]
  const hasDp = (project.downPayments || []).some((d) => money(d.amount))
  const paid = sale?.paymentStatus === 'paid'
  const date = (value) => shortDate(value, today)
  const work = project.jobType === 'maintenance' ? 'Pengerjaan' : 'Pemasangan'
  const day = project.startedAt ? daysBetween(project.startedAt, today) + 1 : 0
  const late = sale && !paid && sale.dueDate ? daysBetween(sale.dueDate, today) : 0

  const steps = [
    { label: rab ? 'RAB disetujui' : 'Proyek dibuat', note: rab ? 'Deal' : project.erpProjectId ? 'Dari ERP' : 'Tanpa RAB', done: true },
    { label: 'DP masuk', note: hasDp ? date(firstDp) : sale ? 'Tanpa DP' : 'Belum masuk', done: hasDp || !!sale },
    {
      label: work,
      note: phase === 'done' ? date(project.completedAt) || 'Selesai'
        : phase === 'in_progress' ? (day > 0 ? `Hari ke-${day}` : 'Berjalan')
          : project.plannedStartDate ? `Rencana ${date(project.plannedStartDate)}` : 'Belum dijadwalkan',
      done: phase === 'done'
    },
    { label: 'Invoice', note: sale ? sale.invoiceNumber || date(sale.date) : phase === 'done' ? 'Belum dibuat' : 'Setelah selesai', done: !!sale },
    {
      label: 'Lunas',
      note: paid ? date(sale.paidAt) || 'Sudah dibayar' : late > 0 ? `Lewat ${late} hari` : sale ? (sale.dueDate ? `Tempo ${date(sale.dueDate)}` : 'Belum dibayar') : 'Tunggu invoice',
      done: paid
    }
  ]
  // DP boleh menyusul: begitu pekerjaan jalan, tahap aktifnya pekerjaan itu.
  const current = phase === 'in_progress' ? 2 : steps.findIndex((s) => !s.done)
  return steps.map((s, i) => ({ ...s, state: i === current ? 'current' : s.done ? 'done' : 'todo' }))
}
