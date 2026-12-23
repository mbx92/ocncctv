export function technicianPayStatus(row) {
  const wage = Math.max(Math.round(Number(row?.wageAmount) || 0), 0)
  const unpaid = Math.max(Math.round(Number(row?.unpaidAmount) || 0), 0)
  const paid = Math.max(Math.round(Number(row?.paidAmount) || 0), 0)
  if (wage <= 0) return { label: 'Tidak ada upah', class: 'bg-ink-200 text-ink-600' }
  if (unpaid <= 0) return { label: 'Sudah dibayar', class: 'bg-green-100 text-green-700' }
  if (paid > 0) return { label: 'Sebagian dibayar', class: 'bg-accent-100 text-accent-700' }
  return { label: 'Belum dibayar', class: 'bg-amber-100 text-amber-700' }
}

/** Upah yang diterima sejak `from` (YYYY-MM-DD); count = banyak proyek yang dibayar. */
export function paidPeriod(expenses, from) {
  const projects = new Set()
  let amount = 0
  for (const row of expenses || []) {
    if (String(row.date || '').slice(0, 10) < from) continue
    amount += Math.max(Math.round(Number(row.amount) || 0), 0)
    if (row.relatedProductId) projects.add(row.relatedProductId)
  }
  return { amount, count: projects.size }
}

/** Baris RAB dan tambahan tanpa harga. Baris yang jumlahnya 0 tidak dikerjakan. */
export function scopeOf(lines) {
  return (lines || [])
    .filter((line) => Number(line.quantity) > 0)
    .map((line) => ({
      name: line.name,
      code: line.code || null,
      unit: line.unit || (line.lineType === 'service' ? 'paket' : 'pcs'),
      quantity: Number(line.quantity),
      service: line.lineType === 'service'
    }))
}

/** Pekerjaan yang belum selesai; yang berjalan dulu, lalu menurut tanggal rencana. */
export function upcomingProjects(projects) {
  const rank = { in_progress: 0, waiting: 1, pending: 2 }
  return (projects || [])
    .filter((p) => p.status in rank)
    .sort((a, b) => rank[a.status] - rank[b.status] || String(a.plannedStartDate || '9').localeCompare(String(b.plannedStartDate || '9')))
}
