// Aturan murni pelaksanaan Proyek Sistem (dipakai server & halaman; dites di tests/server).

export const PAYMENT_STATUSES = {
  planned: { label: 'Rencana', badge: 'bg-ink-100 text-ink-600' },
  invoiced: { label: 'Ditagihkan', badge: 'bg-amber-100 text-amber-700' },
  paid: { label: 'Lunas', badge: 'bg-emerald-100 text-emerald-700' }
}

export const CHANGE_REQUEST_STATUSES = {
  proposed: { label: 'Diajukan', badge: 'bg-amber-100 text-amber-700' },
  approved: { label: 'Disetujui', badge: 'bg-accent-100 text-accent-700' },
  rejected: { label: 'Ditolak', badge: 'bg-red-100 text-red-700' },
  done: { label: 'Selesai', badge: 'bg-emerald-100 text-emerald-700' }
}

export const DOCUMENT_KINDS = [
  { value: 'contract', label: 'Kontrak / SPK' },
  { value: 'spec', label: 'Spesifikasi / kebutuhan' },
  { value: 'design', label: 'Desain' },
  { value: 'uat', label: 'Berita acara UAT' },
  { value: 'bast', label: 'BAST' },
  { value: 'other', label: 'Lainnya' }
]

export function documentKindLabel(value) {
  return DOCUMENT_KINDS.find((k) => k.value === value)?.label || 'Lainnya'
}

// Progres proyek: rata-rata tertimbang harga modul (modul tanpa harga = bobot 1).
export function systemProgress(modules) {
  const list = modules || []
  if (!list.length) return 0
  const weighted = list.some((m) => Number(m.price) > 0)
  let total = 0
  let done = 0
  for (const m of list) {
    const w = weighted ? Math.max(Number(m.price) || 0, 0) : 1
    total += w
    done += w * Math.min(Math.max(Number(m.progress) || 0, 0), 100)
  }
  return total ? Math.round(done / total) : 0
}

// Urutan baru hanya sah kalau memuat semua termin proyek, masing-masing sekali.
export function samePaymentSet(ids, current) {
  return ids.length === current.length && new Set(ids).size === ids.length && ids.every((id) => current.includes(id))
}

export function systemPaymentSummary(payments, contractValue = 0) {
  let paid = 0
  let invoiced = 0
  let planned = 0
  let overdue = 0
  const today = new Date().toISOString().slice(0, 10)
  for (const p of payments || []) {
    const amount = Number(p.amount) || 0
    if (p.status === 'paid') paid += amount
    else if (p.status === 'invoiced') {
      invoiced += amount
      if (p.dueDate && String(p.dueDate) < today) overdue += amount
    } else planned += amount
  }
  const scheduled = paid + invoiced + planned
  return {
    paid,
    invoicedOutstanding: invoiced,
    overdue,
    planned,
    scheduled,
    unscheduled: Math.max((Number(contractValue) || 0) - scheduled, 0),
    remaining: Math.max((Number(contractValue) || 0) - paid, 0),
    paidPercent: contractValue > 0 ? Math.round((paid / contractValue) * 100) : 0
  }
}

// Jenis dan ringkasan kwitansi termin. Termin manual bisa dibayar sebelum ada penawaran yang
// disetujui; nilai kontraknya belum diketahui, jadi jangan ditulis Rp 0 atau dianggap pelunasan.
export function systemReceiptSummary(contractValue, paidUpTo) {
  const value = Number(contractValue) || 0
  const paidRow = { label: 'Dibayar s/d kwitansi ini', value: paidUpTo }
  if (value <= 0) return { last: false, summary: { rows: [paidRow], remaining: null } }
  const remaining = Math.max(value - paidUpTo, 0)
  return {
    last: paidUpTo >= value,
    summary: {
      rows: [{ label: 'Nilai kontrak', value }, paidRow, { label: 'Sisa tagihan', value: remaining, strong: true }],
      remaining
    }
  }
}

function dayDiff(from, to) {
  return Math.round((Date.parse(`${to}T00:00:00Z`) - Date.parse(`${from}T00:00:00Z`)) / 86400000)
}

// "Langkah berikutnya" di daftar Proyek Sistem: tagihan termin yang belum
// dibayar paling penting, lalu tagihan langganan (maintenance), lalu langkah
// manual, lalu termin rencana berikutnya. tone: red | amber | ink.
export function systemNextStep({ stage, nextAction, nextActionDate, payments = [], subscription = null }, today) {
  if (['lost', 'cancelled'].includes(stage)) return null
  const invoiced = payments
    .filter((p) => p.status === 'invoiced')
    .sort((a, b) => String(a.dueDate || '9999').localeCompare(String(b.dueDate || '9999')))[0]
  if (invoiced) {
    const late = invoiced.dueDate ? dayDiff(invoiced.dueDate, today) : null
    if (late != null && late > 0) {
      return { title: invoiced.label, sub: `Telat ${late} hari`, amount: invoiced.amount, tone: 'red' }
    }
    return {
      title: invoiced.label,
      sub: invoiced.dueDate ? (late === 0 ? 'Ditagih · jatuh tempo hari ini' : `Ditagih · jatuh tempo ${invoiced.dueDate}`) : 'Ditagih',
      dueDate: invoiced.dueDate || null,
      tone: late != null && late >= -3 ? 'amber' : 'ink'
    }
  }
  if (nextAction || nextActionDate) {
    const late = nextActionDate ? dayDiff(nextActionDate, today) : null
    return { title: nextAction || 'Tindak lanjut', dueDate: nextActionDate || null, tone: late != null && late > 0 ? 'red' : 'ink' }
  }
  if (subscription?.nextDueDate) {
    return { title: 'Tagihan langganan', dueDate: subscription.nextDueDate, sub: 'invoice terbit H-7', tone: 'ink' }
  }
  const planned = payments.find((p) => p.status === 'planned')
  if (planned) return { title: planned.label, sub: planned.trigger || 'Rencana', tone: 'ink' }
  return null
}
