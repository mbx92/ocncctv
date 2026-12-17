// Aturan murni pelaksanaan Proyek Sistem (dipakai server & halaman; dites di tests/server).

export const PAYMENT_STATUSES = {
  planned: { label: 'Rencana', badge: 'bg-ink-100 text-ink-700' },
  invoiced: { label: 'Ditagihkan', badge: 'bg-amber-50 text-amber-700' },
  paid: { label: 'Lunas', badge: 'bg-emerald-50 text-emerald-700' }
}

export const CHANGE_REQUEST_STATUSES = {
  proposed: { label: 'Diajukan', badge: 'bg-amber-50 text-amber-700' },
  approved: { label: 'Disetujui', badge: 'bg-teal-50 text-teal-700' },
  rejected: { label: 'Ditolak', badge: 'bg-red-50 text-red-700' },
  done: { label: 'Selesai', badge: 'bg-emerald-50 text-emerald-700' }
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
