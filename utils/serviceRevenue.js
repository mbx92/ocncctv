// Pendapatan jasa di luar tabel penjualan: termin Proyek Sistem dan invoice
// Langganan. Diakui saat dibayar (basis kas), tanpa HPP — biaya terkait
// sudah tercatat di Pengeluaran.

export function summarizeServiceRevenue(rows) {
  let system = 0
  let subscription = 0
  let count = 0
  for (const r of rows || []) {
    const amount = Math.max(Math.round(Number(r.amount) || 0), 0)
    if (!amount) continue
    if (r.source === 'system') system += amount
    else if (r.source === 'subscription') subscription += amount
    else continue
    count += 1
  }
  return { system, subscription, total: system + subscription, count }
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
