// Bagi hasil dengan rekan kerja untuk Proyek Sistem yang dijual ke klien.
//
// Aturan (disepakati di depan):
// - Dari setiap pembayaran klien, cadangan maintenance disisihkan proporsional
//   (cadangan ÷ nilai kontrak), lalu biaya proyek dikurangkan, sisanya dibagi
//   sesuai persentase rekan.
// - Biaya maintenance diambil dari cadangan. Kekurangan cadangan langsung
//   ditanggung bersama; sisa cadangan baru dibagi saat cadangan ditutup
//   (akhir masa pemeliharaan).
// - Bagian rekan dibayar sebagai pengeluaran proyek (jenis 'partner_payout'),
//   sehingga Laporan laba hanya memuat bagian kita sendiri.

export const SYSTEM_COST_KINDS = [
  { value: '', label: 'Biaya proyek' },
  { value: 'maintenance', label: 'Pemeliharaan (cadangan)' },
  { value: 'partner_payout', label: 'Bayar ke rekan' }
]

export function systemCostKindLabel(kind) {
  return SYSTEM_COST_KINDS.find((k) => k.value === (kind || ''))?.label || 'Biaya proyek'
}

export function normalizeSystemCostKind(kind) {
  return kind === 'maintenance' || kind === 'partner_payout' ? kind : null
}

const ymd = (v) => (/^\d{4}-\d{2}-\d{2}$/.test(String(v || '')) ? String(v) : null)

export function normalizeRevenueShare(raw) {
  if (!raw || typeof raw !== 'object') return null
  const pct = Number(raw.sharePercent)
  const reserve = Math.round(Number(raw.reserve) || 0)
  return {
    partnerName: String(raw.partnerName || '').trim().slice(0, 120),
    sharePercent: Number.isFinite(pct) ? Math.min(Math.max(Math.round(pct * 100) / 100, 0), 100) : 50,
    reserve: Math.max(reserve, 0),
    reserveUntil: ymd(raw.reserveUntil),
    reserveClosedAt: ymd(raw.reserveClosedAt),
    notes: String(raw.notes || '').trim().slice(0, 2000)
  }
}

const sum = (list) => list.reduce((s, e) => s + (Number(e.amount) || 0), 0)

/**
 * Ringkasan bagi hasil.
 * @param config  revenueShare proyek (dinormalisasi)
 * @param contractValue nilai kontrak
 * @param received pembayaran klien yang sudah diterima
 * @param expenses pengeluaran yang ditautkan ke proyek ({ amount, systemCostKind })
 */
export function revenueShareSummary({ config, contractValue = 0, received = 0, expenses = [] }) {
  const c = normalizeRevenueShare(config)
  if (!c) return null
  const contract = Math.max(Math.round(Number(contractValue) || 0), 0)
  const got = Math.max(Math.round(Number(received) || 0), 0)
  const rate = c.sharePercent / 100
  const reserveRatio = contract > 0 ? Math.min(c.reserve / contract, 1) : 0

  const projectCosts = sum(expenses.filter((e) => !normalizeSystemCostKind(e.systemCostKind)))
  const maintenanceSpent = sum(expenses.filter((e) => e.systemCostKind === 'maintenance'))
  const paidOut = sum(expenses.filter((e) => e.systemCostKind === 'partner_payout'))

  // Cadangan terkumpul mengikuti pembayaran klien yang sudah masuk.
  const reserveAccrued = Math.round(got * reserveRatio)
  const reserveBalance = reserveAccrued - maintenanceSpent
  const closed = !!c.reserveClosedAt

  // Laba yang dibagi s/d sekarang. Defisit cadangan langsung ditanggung bersama;
  // surplus baru ikut dibagi setelah cadangan ditutup.
  const operating = got - reserveAccrued - projectCosts
  const reserveShared = closed ? reserveBalance : Math.min(reserveBalance, 0)
  const distributable = operating + reserveShared
  const partnerEarned = Math.round(Math.max(distributable, 0) * rate)
  const ownEarned = Math.max(distributable, 0) - partnerEarned
  const partnerOwed = partnerEarned - paidOut

  // Proyeksi bila kontrak lunas & cadangan habis terpakai persis.
  const finalDistributable = Math.max(contract - c.reserve - projectCosts, 0)
  const partnerFinal = Math.round(finalDistributable * rate)

  return {
    ...c,
    contractValue: contract,
    received: got,
    projectCosts,
    maintenanceSpent,
    paidOut,
    reserveAccrued,
    reserveBalance,
    reserveClosed: closed,
    distributable,
    partnerEarned,
    ownEarned,
    partnerOwed,
    finalDistributable,
    partnerFinal,
    ownFinal: finalDistributable - partnerFinal
  }
}
