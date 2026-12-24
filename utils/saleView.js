import { daysBetween, shortDate, ymd } from './dateText.js'

const METHOD = { cash: 'Tunai', transfer: 'Transfer', marketplace: 'Lainnya', other: 'Lainnya' }
export const SALE_METHOD_OPTIONS = ['cash', 'transfer', 'other'].map((value) => ({ value, label: METHOD[value] }))

const int = (v) => Math.max(Math.round(Number(v) || 0), 0)

export function saleRemaining(s) {
  if (s?.paymentStatus === 'paid') return 0
  return s?.dueAmount != null ? int(s.dueAmount) : int((s?.netRevenue || 0) - (s?.downPaymentAmount || 0))
}

export function saleLate(s, today) {
  const due = ymd(s?.dueDate)
  return s?.paymentStatus !== 'paid' && !!due && due < today
}

/** Label status, warna, dan catatan tempo satu penjualan. */
export function saleStatus(s, today) {
  if (s.paymentStatus === 'paid') {
    const note = [METHOD[s.paymentMethod] || s.paymentMethod, shortDate(s.paidAt, today)].filter(Boolean).join(', ')
    return { label: 'Lunas', class: 'bg-green-100 text-green-700', note, due: '' }
  }
  const dp = int(s.downPaymentAmount) > 0
  const date = ymd(s.dueDate)
  if (saleLate(s, today)) return { label: 'Terlambat', class: 'bg-red-100 text-red-700', note: '', due: `telat ${daysBetween(date, today)} hari`, bad: true }
  const due = !date ? (dp ? 'sisa' : '') : date === today ? 'jatuh tempo hari ini' : `tempo ${shortDate(date, today)}`
  return dp
    ? { label: 'DP', class: 'bg-accent-100 text-accent-700', note: '', due }
    : { label: 'Belum dibayar', class: 'bg-amber-100 text-amber-700', note: '', due }
}

export function saleDiscountText(s, format) {
  if (!s.discountAmount) return ''
  return s.discountKind === 'percent' ? `diskon ${s.discountPercent}%, ${format(s.discountAmount)}` : `diskon ${format(s.discountAmount)}`
}

/** Potongan, nilai bersih, dan sisa dari isian diskon di form. */
export function discountedTotal(gross, { discountKind, discountAmount, discountPercent }, downPaymentAmount = 0) {
  const discount = discountKind === 'percent'
    ? Math.round(gross * (Math.min(Math.max(Number(discountPercent) || 0, 0), 100) / 100))
    : Math.min(int(discountAmount), gross)
  const net = gross - discount
  const downPayment = Math.min(int(downPaymentAmount), net)
  return { gross, discount, net, downPayment, due: net - downPayment }
}
