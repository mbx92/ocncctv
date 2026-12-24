// Proyek Sistem jenis investasi: sistem dibangun dengan modal sendiri lalu diserahkan
// ke partner. Modal = biaya kas yang ditautkan ke proyek (+ nilai kerja tim, non-kas);
// hasil = setoran dari partner (skema bebas: bagi hasil, setoran tetap, dividen, …).

export const BUSINESS_MODELS = [
  { value: 'sale', label: 'Dijual ke klien', hint: 'Penawaran, kontrak, lalu termin pembayaran' },
  { value: 'investment', label: 'Investasi', hint: 'Diserahkan ke partner. Modal sendiri, hasil dari partner' }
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

// ---------------------------------------------------------------------------
// Template skema kesepakatan dengan partner. Nilai diisi sendiri; teks perjanjian
// dibentuk otomatis, setoran bulanan bisa dihitung dari omzet, dan harga beli putus
// diperkirakan dari modal & hasil yang sudah diterima.

export const SHARE_BASES = [
  { value: 'revenue', label: 'Omzet', hint: 'Disarankan, mudah dicek' },
  { value: 'profit', label: 'Laba bersih', hint: 'Sulit diverifikasi' }
]

export const HOSTING_OPTIONS = [
  { value: 'partner', label: 'Dibayar langsung oleh partner' },
  { value: 'included', label: 'Termasuk dalam setoran minimum' },
  { value: 'us', label: 'Kami bayar, ditagihkan ke partner' }
]

export const DEFAULT_SCHEME = Object.freeze({
  minMonthly: 1000000,
  sharePercent: 4,
  shareBase: 'revenue',
  dueDay: 10,
  hostingBy: 'partner',
  buyoutMultiplier: 2,
  buyoutDeductReturns: true,
  contractYears: 3,
  lateMonths: 2,
  codeOwnedByUs: true,
  bugfixFree: true,
  extra: ''
})

const num = (v, { min = 0, max = Infinity, dec = 0 } = {}) => {
  const n = Number(v)
  if (!Number.isFinite(n)) return min
  const f = 10 ** dec
  return Math.min(Math.max(Math.round(n * f) / f, min), max)
}

export function normalizeScheme(raw) {
  if (!raw || typeof raw !== 'object') return null
  const d = DEFAULT_SCHEME
  const pick = (k) => (raw[k] === undefined || raw[k] === null || raw[k] === '' ? d[k] : raw[k])
  return {
    minMonthly: num(pick('minMonthly'), { max: 1e12 }),
    sharePercent: num(pick('sharePercent'), { max: 100, dec: 2 }),
    shareBase: SHARE_BASES.some((b) => b.value === raw.shareBase) ? raw.shareBase : d.shareBase,
    dueDay: num(pick('dueDay'), { min: 1, max: 28 }),
    hostingBy: HOSTING_OPTIONS.some((o) => o.value === raw.hostingBy) ? raw.hostingBy : d.hostingBy,
    buyoutMultiplier: num(pick('buyoutMultiplier'), { max: 20, dec: 2 }),
    buyoutDeductReturns: raw.buyoutDeductReturns === undefined ? d.buyoutDeductReturns : !!raw.buyoutDeductReturns,
    contractYears: num(pick('contractYears'), { max: 50 }),
    lateMonths: num(pick('lateMonths'), { max: 24 }),
    codeOwnedByUs: raw.codeOwnedByUs === undefined ? d.codeOwnedByUs : !!raw.codeOwnedByUs,
    bugfixFree: raw.bugfixFree === undefined ? d.bugfixFree : !!raw.bugfixFree,
    extra: String(raw.extra || '').trim().slice(0, 2000)
  }
}

const rp = (n) => `Rp ${Math.round(Number(n) || 0).toLocaleString('id-ID')}`
const pct = (n) => `${String(n).replace('.', ',')}%`

/** Teks perjanjian (poin bernomor) dari skema. */
export function schemeText(raw) {
  const s = normalizeScheme(raw)
  if (!s) return ''
  const base = s.shareBase === 'profit' ? 'laba bersih' : 'omzet'
  const lines = []
  const due = `paling lambat tanggal ${s.dueDay} bulan berikutnya`
  if (s.minMonthly > 0 && s.sharePercent > 0) {
    lines.push(`Setoran bulanan: ${rp(s.minMonthly)} atau ${pct(s.sharePercent)} dari ${base} bulan tersebut — mana yang lebih besar — dibayar ${due}.`)
  } else if (s.sharePercent > 0) {
    lines.push(`Bagi hasil ${pct(s.sharePercent)} dari ${base} bulanan, dibayar ${due}.`)
  } else if (s.minMonthly > 0) {
    lines.push(`Setoran tetap ${rp(s.minMonthly)} per bulan, dibayar ${due}.`)
  }
  if (s.sharePercent > 0) {
    lines.push(s.shareBase === 'profit'
      ? 'Partner menyerahkan laporan laba rugi bulanan; kami berhak memeriksa pembukuan terkait.'
      : 'Omzet dihitung dari transaksi yang tercatat di sistem; kami berhak melihat laporan omzet kapan saja.')
  }
  const hosting = {
    partner: 'Biaya server, domain & layanan pihak ketiga dibayar langsung oleh partner.',
    included: 'Biaya server & domain sudah termasuk dalam setoran minimum.',
    us: 'Biaya server & domain dibayar oleh kami lalu ditagihkan ke partner sesuai tagihan.'
  }
  lines.push(hosting[s.hostingBy])
  if (s.codeOwnedByUs) {
    lines.push('Kode sumber & hak cipta tetap milik kami; partner mendapat hak pakai selama perjanjian berlaku. Bila usaha partner berhenti, hak pakai berakhir dan sistem kembali sepenuhnya kepada kami.')
  }
  if (s.buyoutMultiplier > 0) {
    lines.push(`Partner dapat membeli putus sistem kapan saja seharga ${String(s.buyoutMultiplier).replace('.', ',')}× total modal (kas + nilai kerja)${s.buyoutDeductReturns ? ' dikurangi hasil yang sudah diterima' : ''}; setelah lunas, kode & hak cipta beralih ke partner.`)
  }
  if (s.bugfixFree) lines.push('Perbaikan bug tanpa biaya; pengembangan fitur baru ditagih terpisah.')
  if (s.lateMonths > 0) lines.push(`Bila setoran terlambat lebih dari ${s.lateMonths} bulan, kami berhak menangguhkan layanan & pembaruan sampai dilunasi.`)
  if (s.contractYears > 0) lines.push(`Jangka waktu perjanjian ${s.contractYears} tahun sejak serah terima, dapat diperpanjang atas kesepakatan bersama.`)
  if (s.extra) lines.push(s.extra)
  return lines.map((l, i) => `${i + 1}. ${l}`).join('\n')
}

/**
 * Setoran yang seharusnya diterima untuk satu bulan dari omzet/laba partner.
 * kind: 'fixed' bila minimum yang berlaku, 'profit_share' bila bagi hasil lebih besar.
 */
export function schemePayment(raw, base) {
  const s = normalizeScheme(raw)
  if (!s) return null
  const b = Math.max(Math.round(Number(base) || 0), 0)
  const share = Math.round((b * s.sharePercent) / 100)
  const minimum = s.minMonthly
  const useShare = share > minimum
  const amount = Math.max(share, minimum)
  const baseLabel = s.shareBase === 'profit' ? 'laba' : 'omzet'
  const note = s.sharePercent > 0
    ? `${pct(s.sharePercent)} × ${baseLabel} ${rp(b)} = ${rp(share)}${minimum > 0 ? (useShare ? '' : ` → minimum ${rp(minimum)}`) : ''}`
    : ''
  return { share, minimum, amount, kind: useShare || minimum === 0 ? 'profit_share' : 'fixed', note }
}

/** Perkiraan harga beli putus saat ini (0 bila skema tak memuat beli putus). */
export function buyoutPrice(raw, summary = {}) {
  const s = normalizeScheme(raw)
  if (!s || !(s.buyoutMultiplier > 0)) return 0
  const base = Math.round((Number(summary.totalInvested) || 0) * s.buyoutMultiplier)
  return Math.max(base - (s.buyoutDeductReturns ? Number(summary.returned) || 0 : 0), 0)
}
