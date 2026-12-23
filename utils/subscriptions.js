// Aturan murni Langganan (dipakai server & halaman; dites di tests/server/subscriptions.test.mjs).
//
// - Jatuh tempo mengikuti tanggal serah terima (BAST): tanggal yang sama tiap bulan/tahun,
//   dijepit ke akhir bulan (BAST 31 Jan → 28/29 Feb → 31 Mar).
// - Dibayar di muka, tanpa prorata. Invoice dibuat H-7, digabung per klien per tanggal jatuh tempo.
// - Pengingat H-3 & H+1 untuk invoice belum dibayar; review tarif H-45 sebelum ulang tahun kontrak.
// - Perubahan tarif manual, berlaku mulai periode berikutnya yang belum ditagih; surat
//   pemberitahuan minimal 30 hari sebelum tanggal berlaku.

export const INVOICE_LEAD_DAYS = 7
export const REMIND_BEFORE_DAYS = 3
export const REMIND_AFTER_DAYS = 1
export const REVIEW_LEAD_DAYS = 45
export const NOTICE_MIN_DAYS = 30

export const SUBSCRIPTION_STATUSES = {
  active: { label: 'Aktif', badge: 'bg-emerald-100 text-emerald-700' },
  paused: { label: 'Dijeda', badge: 'bg-amber-100 text-amber-700' },
  ended: { label: 'Berakhir', badge: 'bg-ink-200 text-ink-500' }
}

export const SUB_INVOICE_STATUSES = {
  unpaid: { label: 'Belum dibayar', badge: 'bg-amber-100 text-amber-700' },
  paid: { label: 'Lunas', badge: 'bg-emerald-100 text-emerald-700' },
  void: { label: 'Batal', badge: 'bg-ink-200 text-ink-500' }
}

export function cycleLabel(cycle, short = false) {
  if (cycle === 'yearly') return short ? 'thn' : 'tahun'
  return short ? 'bln' : 'bulan'
}

function parts(ymd) {
  const m = String(ymd || '').match(/^(\d{4})-(\d{2})-(\d{2})/)
  if (!m) throw new Error(`Tanggal tidak valid: ${ymd}`)
  return [Number(m[1]), Number(m[2]), Number(m[3])]
}

function fmt(y, m, d) {
  return `${y}-${String(m).padStart(2, '0')}-${String(d).padStart(2, '0')}`
}

function daysInMonth(y, m) {
  return new Date(Date.UTC(y, m, 0)).getUTCDate()
}

export function addDays(ymd, days) {
  const [y, m, d] = parts(ymd)
  const t = new Date(Date.UTC(y, m - 1, d + days))
  return fmt(t.getUTCFullYear(), t.getUTCMonth() + 1, t.getUTCDate())
}

export function diffDays(from, to) {
  const [y1, m1, d1] = parts(from)
  const [y2, m2, d2] = parts(to)
  return Math.round((Date.UTC(y2, m2 - 1, d2) - Date.UTC(y1, m1 - 1, d1)) / 86400000)
}

// Tambah n bulan dari tanggal jangkar, dijepit ke akhir bulan (tanpa "geser" kumulatif).
export function addMonthsClamped(anchor, months) {
  const [y, m, d] = parts(anchor)
  const total = (m - 1) + months
  const ny = y + Math.floor(total / 12)
  const nm = ((total % 12) + 12) % 12 + 1
  return fmt(ny, nm, Math.min(d, daysInMonth(ny, nm)))
}

export function cycleMonths(cycle) {
  return cycle === 'yearly' ? 12 : 1
}

// Jatuh tempo periode ke-n (0 = periode pertama).
export function periodDueDate(anchor, cycle, index) {
  return addMonthsClamped(anchor, cycleMonths(cycle) * index)
}

// Periode n: [jatuh tempo n, jatuh tempo n+1 − 1 hari].
export function periodRange(anchor, cycle, index) {
  const start = periodDueDate(anchor, cycle, index)
  const end = addDays(periodDueDate(anchor, cycle, index + 1), -1)
  return { start, end }
}

// Indeks periode yang harus sudah ditagih pada `today` (invoice dibuat H-7).
// Mengembalikan daftar indeks mulai dari `billed` sampai jatuh tempo − 7 ≤ today.
export function periodsToBill({ anchor, cycle, billed = 0, today, until = null, lead = INVOICE_LEAD_DAYS, max = 24 }) {
  const out = []
  for (let i = billed; out.length < max; i++) {
    const due = periodDueDate(anchor, cycle, i)
    if (until && due > until) break
    if (addDays(due, -lead) > today) break
    out.push(i)
  }
  return out
}

export function nextDueDate(anchor, cycle, billed) {
  return periodDueDate(anchor, cycle, billed)
}

// Ulang tahun kontrak berikutnya (≥ today) dihitung dari tanggal jangkar.
export function nextAnniversary(anchor, today) {
  for (let k = 1; k < 100; k++) {
    const d = addMonthsClamped(anchor, 12 * k)
    if (d >= today) return d
  }
  return null
}

export function reviewDueOn(anchor, today) {
  const anniv = nextAnniversary(anchor, today)
  return anniv ? { anniversary: anniv, reviewDate: addDays(anniv, -REVIEW_LEAD_DAYS) } : null
}

// Validasi perubahan tarif: berlaku pada jatuh tempo periode yang belum ditagih dan
// pemberitahuan ≥ 30 hari sebelumnya.
export function validateRateChange({ anchor, cycle, billed, effectiveFrom, noticeDate }) {
  const errors = []
  const firstOpen = periodDueDate(anchor, cycle, billed)
  if (effectiveFrom < firstOpen) errors.push(`Tarif baru hanya bisa berlaku mulai periode yang belum ditagih (${firstOpen}).`)
  let isDue = false
  for (let i = billed; i < billed + 240; i++) {
    const due = periodDueDate(anchor, cycle, i)
    if (due === effectiveFrom) { isDue = true; break }
    if (due > effectiveFrom) break
  }
  if (!isDue && effectiveFrom >= firstOpen) errors.push('Tanggal berlaku harus jatuh tempo salah satu periode.')
  const gap = diffDays(noticeDate, effectiveFrom)
  if (gap < NOTICE_MIN_DAYS) errors.push(`Pemberitahuan minimal ${NOTICE_MIN_DAYS} hari sebelum berlaku (sekarang ${gap} hari).`)
  return errors
}

// Pilihan tanggal berlaku: jatuh tempo periode terbuka yang ≥ noticeDate + 30 hari.
export function rateChangeOptions({ anchor, cycle, billed, noticeDate, count = 6 }) {
  const minDate = addDays(noticeDate, NOTICE_MIN_DAYS)
  const out = []
  for (let i = billed; out.length < count && i < billed + 240; i++) {
    const due = periodDueDate(anchor, cycle, i)
    if (due >= minDate) out.push(due)
  }
  return out
}

export function customerKey(name) {
  return String(name || '').trim().toLowerCase().replace(/\s+/g, ' ')
}

export function itemsTotal(items) {
  return (items || []).reduce((s, it) => s + Math.max(Math.round(Number(it.amount) || 0), 0), 0)
}

// Pendapatan berulang setara per bulan.
export function monthlyEquivalent(amount, cycle) {
  return cycle === 'yearly' ? Math.round((Number(amount) || 0) / 12) : Math.round(Number(amount) || 0)
}

export const CYCLE_OPTIONS = [
  { value: 'monthly', label: 'Bulanan' },
  { value: 'yearly', label: 'Tahunan' }
]

export const PAY_METHODS = [
  { value: 'transfer', label: 'Transfer' },
  { value: 'cash', label: 'Tunai' },
  { value: 'other', label: 'Lainnya' }
]
