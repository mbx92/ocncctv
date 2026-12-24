// Status pembayaran proyek CCTV di daftar proyek.
// none: belum ada DP & invoice · dp: ada DP, belum diinvoice · unpaid: invoice belum lunas ·
// overdue: invoice lewat jatuh tempo · paid: invoice lunas.
export const PROJECT_PAYMENT_STATUSES = [
  { value: 'none', label: 'Belum ditagih', badge: 'bg-ink-200 text-ink-600' },
  { value: 'dp', label: 'DP', badge: 'bg-sky-100 text-sky-700' },
  { value: 'unpaid', label: 'Belum lunas', badge: 'bg-amber-100 text-amber-700' },
  { value: 'overdue', label: 'Jatuh tempo', badge: 'bg-red-100 text-red-700' },
  { value: 'paid', label: 'Lunas', badge: 'bg-emerald-100 text-emerald-700' }
]

export function projectPaymentMeta(status) {
  return PROJECT_PAYMENT_STATUSES.find((s) => s.value === status) || PROJECT_PAYMENT_STATUSES[0]
}

/**
 * @param sales invoice penjualan proyek ({ paymentStatus, due, dueDate, paidAt })
 * @param downPaymentTotal DP yang sudah diterima
 * @param today YYYY-MM-DD
 */
export function projectPaymentStatus({ sales = [], downPaymentTotal = 0, today }) {
  if (!sales.length) {
    return downPaymentTotal > 0
      ? { status: 'dp', due: 0, dueDate: null, paidAt: null }
      : { status: 'none', due: 0, dueDate: null, paidAt: null }
  }
  const unpaid = sales.filter((s) => s.paymentStatus !== 'paid')
  if (!unpaid.length) {
    const paidAt = sales.map((s) => s.paidAt).filter(Boolean).sort().pop() || null
    return { status: 'paid', due: 0, dueDate: null, paidAt }
  }
  const due = unpaid.reduce((sum, s) => sum + Math.max(Number(s.due) || 0, 0), 0)
  const dueDate = unpaid.map((s) => s.dueDate).filter(Boolean).sort()[0] || null
  const overdue = !!(dueDate && today && String(dueDate) < today)
  return { status: overdue ? 'overdue' : 'unpaid', due, dueDate, paidAt: null }
}
