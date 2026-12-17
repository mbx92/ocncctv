// Proyek Sistem jenis investasi: sistem dibangun dengan modal sendiri lalu diserahkan
// ke partner. Modal = biaya kas yang ditautkan ke proyek (+ nilai kerja tim, non-kas);
// hasil = setoran dari partner (skema bebas: bagi hasil, setoran tetap, dividen, …).

export const BUSINESS_MODELS = [
  { value: 'sale', label: 'Dijual ke klien', hint: 'Penawaran → kontrak → termin pembayaran' },
  { value: 'investment', label: 'Investasi (diserahkan ke partner)', hint: 'Modal sendiri, hasil dari partner' }
]

export function isInvestment(project) {
  return project?.businessModel === 'investment'
}

// Tahap untuk proyek investasi: tanpa penawaran & deal.
export const INVESTMENT_STAGES = [
  { value: 'prospect', label: 'Perencanaan' },
  { value: 'development', label: 'Pengembangan' },
  { value: 'uat', label: 'UAT' },
  { value: 'handover', label: 'Serah terima' },
  { value: 'maintenance', label: 'Berjalan di partner' }
]

export const RETURN_KINDS = [
  { value: 'profit_share', label: 'Bagi hasil' },
  { value: 'fixed', label: 'Setoran tetap' },
  { value: 'dividend', label: 'Dividen' },
  { value: 'buyout', label: 'Beli putus' },
  { value: 'other', label: 'Lainnya' }
]

export function returnKindLabel(kind) {
  return RETURN_KINDS.find((k) => k.value === kind)?.label || 'Lainnya'
}

const ym = (d) => String(d || '').slice(0, 7)

function monthsBack(today, n) {
  const [y, m] = String(today).slice(0, 7).split('-').map(Number)
  const out = []
  for (let i = 1; i <= n; i++) {
    const d = new Date(Date.UTC(y, m - 1 - i, 1))
    out.push(`${d.getUTCFullYear()}-${String(d.getUTCMonth() + 1).padStart(2, '0')}`)
  }
  return out
}

/**
 * Ringkasan investasi.
 * - cashInvested: biaya kas tercatat (pengeluaran yang ditautkan ke proyek)
 * - laborValue: nilai kerja tim (non-kas), opsional
 * - returned: total hasil diterima
 * - net: hasil − modal kas (negatif = belum balik modal)
 * - paybackPercent: hasil / modal kas
 * - avgMonthly: rata-rata hasil 3 bulan penuh terakhir (bulan berjalan tidak dihitung)
 * - monthsToPayback: perkiraan bulan lagi sampai balik modal kas (null bila tak bisa dihitung)
 */
export function investmentSummary({ cashInvested = 0, laborValue = 0, returns = [], today }) {
  const cash = Math.max(Math.round(Number(cashInvested) || 0), 0)
  const labor = Math.max(Math.round(Number(laborValue) || 0), 0)
  const list = returns || []
  const returned = list.reduce((s, r) => s + (Number(r.amount) || 0), 0)
  const net = returned - cash
  const paybackPercent = cash > 0 ? Math.round((returned / cash) * 1000) / 10 : returned > 0 ? 100 : 0
  const window = today ? monthsBack(today, 3) : []
  const inWindow = list.filter((r) => window.includes(ym(r.date)) && r.kind !== 'buyout')
  const avgMonthly = window.length ? Math.round(inWindow.reduce((s, r) => s + (Number(r.amount) || 0), 0) / window.length) : 0
  const remaining = Math.max(cash - returned, 0)
  const monthsToPayback = remaining === 0 ? 0 : avgMonthly > 0 ? Math.ceil(remaining / avgMonthly) : null
  const sorted = [...list].sort((a, b) => String(b.date).localeCompare(String(a.date)))
  return {
    cashInvested: cash,
    laborValue: labor,
    totalInvested: cash + labor,
    returned,
    net,
    paybackPercent,
    paidBack: cash > 0 && returned >= cash,
    avgMonthly,
    monthsToPayback,
    lastReturn: sorted[0] || null,
    count: list.length
  }
}
