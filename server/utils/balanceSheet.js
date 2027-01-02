import { capitalPosition } from './capitalPosition.js'
import { isOperatingExpenseCategory } from './expensePl.js'
import { isPersonalCategory } from './personalExpense.js'
import { toDateStr } from './dates.js'
import { longDate } from '../../utils/period.js'

const sum = (rows, get) => rows.reduce((a, r) => a + (Number(get(r)) || 0), 0)

/**
 * Neraca per satu tanggal. OCN tidak punya jurnal, jadi tiap baris dihitung dari catatannya sendiri
 * dan "Selisih stok dan harga modal" menutup sisanya: modal barang di laba rugi yang tidak sama
 * dengan barang yang dibeli dikurangi stok yang ada.
 * sales: hasil loadSalesWithHpp. stock: { date, goods, supplies }.
 */
export function balanceSheet({ date, capital, sales, downPayments, services, expenses, machines, stock }) {
  const until = (rows, key = 'date') => rows.filter((r) => !r[key] || toDateStr(r[key]) <= date)
  const sold = until(sales)
  const spent = until(expenses)
  const income = until(services)
  const owned = until(machines, 'purchaseDate')
  const mutations = until(capital)

  // DP proyek yang penjualannya belum dicatat pada tanggal itu: uangnya sudah di kas, pekerjaannya belum selesai.
  const soldProjects = new Set(sold.map((s) => Number(s.productId)).filter(Boolean))
  const unearned = sum(until(downPayments).filter((d) => !soldProjects.has(Number(d.productId))), (d) => Math.max(d.amount, 0))

  const position = capitalPosition({
    capitalRows: mutations,
    // Yang baru dibayar setelah tanggal ini masih piutang.
    salesRows: sold.map((s) => (s.paymentStatus === 'paid' && s.paidAt && toDateStr(s.paidAt) > date ? { ...s, paymentStatus: 'unpaid' } : s)),
    expenseRows: spent,
    machineRows: owned,
    unsoldDownPayments: unearned,
    serviceRevenue: sum(income, (r) => r.amount)
  })

  const year = date.slice(0, 4)
  const profitOf = (inYear) =>
    sum(sold.filter((s) => inYear(s.date)), (s) => s.netRevenue - s.totalHpp) +
    sum(income.filter((r) => inYear(r.date)), (r) => r.amount) -
    sum(spent.filter((e) => inYear(e.date) && isOperatingExpenseCategory(e.category)), (e) => e.amount)
  const profit = profitOf((d) => toDateStr(d).slice(0, 4) === year)
  const pastProfit = profitOf((d) => toDateStr(d).slice(0, 4) < year)

  // Belanja pribadi yang ditutup upah pemilik tidak jadi penarikan modal, tapi uangnya tetap keluar
  // dan upah itu tidak tercatat sebagai biaya.
  const personal = sum(spent.filter((e) => isPersonalCategory({ key: e.category, name: e.categoryName })), (e) => e.amount)
  const ownerWage = personal - position.personalDraw

  const inventory = stock.goods + stock.supplies
  // Alat yang dibeli diambil dari pengeluarannya, bukan daftar Peralatan: pembelian yang dicatat
  // langsung di Pengeluaran tidak punya baris di daftar itu, padahal uangnya sudah keluar dari kas.
  const bought = sum(spent.filter((e) => e.category === 'machine'), (e) => e.amount)
  const equipment = position.equipmentAssets + bought
  const assets = position.estimatedCash + position.salesReceivable + inventory + equipment
  const known = position.totalDeposit + position.equipmentAssets - position.totalWithdrawal - ownerWage + pastProfit + profit
  const equity = assets - unearned
  const difference = equity - known

  const row = (label, value, level = 1, extra = {}) => ({ type: 'row', label, value, level, ...extra })
  const head = (label) => ({ type: 'head', label })
  const total = (label, value) => ({ type: 'total', label, value })
  const grand = (label, value) => ({ type: 'grand', label, value })
  const optional = (label, value) => (value ? [row(label, value)] : [])

  return {
    date,
    stockDate: stock.date,
    assets: [
      head('Aset'),
      row('Kas dan bank', position.estimatedCash),
      row('Piutang penjualan', position.salesReceivable),
      row('Persediaan', inventory, 1, { strong: true }),
      row('Stok barang', stock.goods, 2),
      row('Perlengkapan', stock.supplies, 2),
      row('Peralatan, harga beli', equipment),
      grand('Total aset', assets)
    ],
    claims: [
      head('Kewajiban'),
      row('DP proyek yang belum selesai', unearned),
      total('Total kewajiban', unearned),
      head('Modal'),
      row('Setoran modal', position.totalDeposit),
      ...optional('Peralatan yang sudah dimiliki', position.equipmentAssets),
      row('Penarikan pribadi', -position.totalWithdrawal),
      ...optional('Upah Pande yang sudah diambil', -ownerWage),
      ...optional('Laba tahun-tahun sebelumnya', pastProfit),
      row('Laba tahun berjalan', profit),
      ...optional('Selisih stok dan harga modal', difference),
      total('Total modal', equity),
      grand('Total kewajiban dan modal', unearned + equity)
    ],
    notes: [
      difference
        ? 'Selisih stok dan harga modal adalah angka penyeimbang. Dugaan penyebabnya: modal proyek 2026 dihitung dari RAB, bukan nota, dan stok awal tidak tercatat.'
        : '',
      'Stok minus dihitung nol. Peralatan dicatat seharga belinya, tanpa penyusutan.',
      stock.date === date ? '' : `Nilai stok memakai catatan ${longDate(stock.date)}, yang paling dekat dengan tanggal ini.`
    ].filter(Boolean)
  }
}
