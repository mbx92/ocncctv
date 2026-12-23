// Perhitungan penawaran Proyek Sistem (dipakai server & halaman).
// Harga modul = Σ (hari × tarif harian peran). Tarif disalin ke penawaran
// (snapshot) supaya perubahan Pengaturan → Harga tidak mengubah penawaran lama.

export const SYSTEM_PROJECT_STAGES = [
  { value: 'prospect', label: 'Prospek' },
  { value: 'quote', label: 'Penawaran' },
  { value: 'deal', label: 'Deal' },
  { value: 'development', label: 'Pengembangan' },
  { value: 'uat', label: 'UAT' },
  { value: 'handover', label: 'Serah terima' },
  { value: 'maintenance', label: 'Pemeliharaan' }
]

export const SYSTEM_PROJECT_CLOSED_STAGES = [
  { value: 'lost', label: 'Kalah' },
  { value: 'cancelled', label: 'Batal' }
]

export const SYSTEM_PROJECT_STAGE_VALUES = [...SYSTEM_PROJECT_STAGES, ...SYSTEM_PROJECT_CLOSED_STAGES].map((s) => s.value)

export function systemStageLabel(value) {
  return [...SYSTEM_PROJECT_STAGES, ...SYSTEM_PROJECT_CLOSED_STAGES].find((s) => s.value === value)?.label || value
}

export function systemStageBadge(value) {
  switch (value) {
    case 'prospect': return 'bg-ink-200 text-ink-700'
    case 'quote': return 'bg-accent-100 text-accent-700'
    case 'deal': return 'bg-teal-100 text-teal-700'
    case 'development':
    case 'uat': return 'bg-amber-100 text-amber-700'
    case 'handover':
    case 'maintenance': return 'bg-emerald-100 text-emerald-700'
    case 'lost':
    case 'cancelled': return 'bg-red-100 text-red-700'
    default: return 'bg-ink-200 text-ink-700'
  }
}

export const SYSTEM_QUOTE_STATUSES = [
  { value: 'draft', label: 'Draf' },
  { value: 'sent', label: 'Terkirim' },
  { value: 'approved', label: 'Disetujui' },
  { value: 'replaced', label: 'Diganti' },
  { value: 'rejected', label: 'Ditolak' }
]

export function systemQuoteStatusLabel(value) {
  return SYSTEM_QUOTE_STATUSES.find((s) => s.value === value)?.label || value
}

export function systemQuoteStatusBadge(value) {
  switch (value) {
    case 'sent': return 'bg-accent-100 text-accent-700'
    case 'approved': return 'bg-emerald-100 text-emerald-700'
    case 'rejected': return 'bg-red-100 text-red-700'
    case 'replaced': return 'bg-ink-200 text-ink-500'
    default: return 'bg-amber-100 text-amber-700'
  }
}

export const SUBTOTAL_ROUNDING_OPTIONS = [0, 1000, 10000, 50000, 100000]

export const SYSTEM_TERM_TRIGGERS = ['Tanda tangan kontrak', 'Selesai UAT', 'Serah terima (BAST)', 'Milestone']

function num(value) {
  const n = Number(value)
  return Number.isFinite(n) ? n : 0
}

export function roundUpTo(value, step) {
  const s = Math.round(num(step))
  if (s <= 0) return Math.round(num(value))
  return Math.ceil(Math.round(num(value)) / s) * s
}

// Harga satu modul (sudah dibulatkan ke atas sesuai pengaturan).
export function moduleTotals(mod, rounding = 0) {
  let days = 0
  let raw = 0
  let cost = 0
  for (const r of mod?.roles || []) {
    const d = Math.max(num(r.days), 0)
    days += d
    raw += d * num(r.dayRate)
    cost += d * num(r.dayCost)
  }
  return {
    days: Math.round(days * 100) / 100,
    price: roundUpTo(raw, rounding),
    cost: Math.round(cost)
  }
}

// Ringkasan lengkap penawaran. `quote` berisi modules[{roles[]}], fixedItems[],
// recurringItems[], terms[], discount.
export function systemQuoteTotals(quote, { rounding = 0 } = {}) {
  const byRoleMap = new Map()
  const modules = (quote?.modules || []).map((m) => {
    for (const r of m.roles || []) {
      const key = r.roleId ? `id:${r.roleId}` : `name:${r.roleName}`
      const cur = byRoleMap.get(key) || { roleId: r.roleId || null, roleName: r.roleName, days: 0, amount: 0, cost: 0 }
      const d = Math.max(num(r.days), 0)
      cur.days += d
      cur.amount += d * num(r.dayRate)
      cur.cost += d * num(r.dayCost)
      byRoleMap.set(key, cur)
    }
    return moduleTotals(m, rounding)
  })
  const modulesTotal = modules.reduce((s, m) => s + m.price, 0)
  const totalDays = Math.round(modules.reduce((s, m) => s + m.days, 0) * 100) / 100
  const fixedTotal = (quote?.fixedItems || []).reduce((s, f) => s + Math.round(num(f.amount)), 0)
  const subtotal = modulesTotal + fixedTotal
  const discount = Math.min(Math.max(Math.round(num(quote?.discount)), 0), subtotal)
  const total = subtotal - discount

  const recurringTotal = (quote?.recurringItems || []).reduce((s, r) => s + Math.round(num(r.amount)), 0)
  const recurringCost = (quote?.recurringItems || []).reduce((s, r) => s + Math.round(num(r.costAmount)), 0)

  const terms = quote?.terms || []
  const percentSum = Math.round(terms.reduce((s, t) => s + num(t.percent), 0) * 100) / 100
  let allocated = 0
  const termAmounts = terms.map((t, i) => {
    // Termin terakhir menyerap sisa pembulatan jika total persen = 100.
    if (i === terms.length - 1 && percentSum === 100) return total - allocated
    const amount = Math.round((total * num(t.percent)) / 100)
    allocated += amount
    return amount
  })

  const internalCost = modules.reduce((s, m) => s + m.cost, 0)
  const margin = total - internalCost
  const byRole = [...byRoleMap.values()].map((r) => ({
    ...r,
    days: Math.round(r.days * 100) / 100,
    amount: Math.round(r.amount),
    cost: Math.round(r.cost)
  }))

  return {
    modules,
    modulesTotal,
    totalDays,
    fixedTotal,
    subtotal,
    discount,
    total,
    recurringTotal,
    recurringCost,
    recurringMargin: recurringTotal - recurringCost,
    termAmounts,
    percentSum,
    termsValid: terms.length === 0 || percentSum === 100,
    byRole,
    internalCost,
    margin,
    marginPercent: total > 0 ? Math.round((margin / total) * 1000) / 10 : 0
  }
}

// Nomor penawaran PNW-YYYY-NNN.
export function formatSystemQuoteNumber(year, seq) {
  return `PNW-${year}-${String(seq).padStart(3, '0')}`
}
