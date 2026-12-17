// Pendapatan di luar tabel penjualan: termin Proyek Sistem, invoice Langganan,
// dan hasil investasi sistem (setoran partner). Diakui saat diterima (basis kas),
// tanpa HPP — biaya terkait sudah tercatat di Pengeluaran.

export function summarizeServiceRevenue(rows) {
  let system = 0
  let subscription = 0
  let investment = 0
  let count = 0
  for (const r of rows || []) {
    const amount = Math.max(Math.round(Number(r.amount) || 0), 0)
    if (!amount) continue
    if (r.source === 'system') system += amount
    else if (r.source === 'subscription') subscription += amount
    else if (r.source === 'investment') investment += amount
    else continue
    count += 1
  }
  return { system, subscription, investment, total: system + subscription + investment, count }
}

// Kelompokkan per bulan (YYYY-MM) dari tanggal bayar.
export function serviceRevenueByMonth(rows) {
  const map = new Map()
  for (const r of rows || []) {
    const key = String(r.date || '').slice(0, 7)
    if (!/^\d{4}-\d{2}$/.test(key)) continue
    if (!map.has(key)) map.set(key, [])
    map.get(key).push(r)
  }
  return new Map([...map].map(([k, list]) => [k, summarizeServiceRevenue(list)]))
}
