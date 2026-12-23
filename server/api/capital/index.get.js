import { eq, desc } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { capitalPosition } from '../../utils/capitalPosition.js'
import { loadUnsoldProjectDownPayments } from '../../utils/projectRevenue.js'
import { toDateStr } from '../../utils/dates.js'
import { loadServiceRevenueSummary } from '../../utils/serviceRevenue.js'

// Modal kas = setoran − penarikan.
// Aset peralatan = nilai alat yang sudah dimiliki (bukan belanja baru).
// Estimasi kas = modal kas + penjualan + termin Proyek Sistem & Langganan lunas
// − semua pengeluaran (termasuk beli peralatan baru).
export default defineEventHandler(async (event) => {
  const q = getQuery(event)
  const db = useDb()

  const [capitalRows, salesRows, expenseRows, machineRows, unsoldDownPayments] = await Promise.all([
    db
      .select()
      .from(schema.capitalTransactions)
      .orderBy(desc(schema.capitalTransactions.date), desc(schema.capitalTransactions.id)),
    db
      .select({
        quantity: schema.sales.quantity,
        salePricePerUnit: schema.sales.salePricePerUnit,
        discountAmount: schema.sales.discountAmount,
        downPaymentAmount: schema.sales.downPaymentAmount,
        paymentStatus: schema.sales.paymentStatus
      })
      .from(schema.sales),
    db
      .select({
        amount: schema.expenses.amount,
        category: schema.expenses.category,
        categoryName: schema.expenseCategories.name,
        categoryColor: schema.expenseCategories.color
      })
      .from(schema.expenses)
      .leftJoin(schema.expenseCategories, eq(schema.expenses.category, schema.expenseCategories.key)),
    db
      .select({
        purchasePrice: schema.machines.purchasePrice,
        quantity: schema.machines.quantity,
        acquisition: schema.machines.acquisition
      })
      .from(schema.machines),
    loadUnsoldProjectDownPayments(db, schema)
  ])

  const summary = capitalPosition({
    capitalRows,
    salesRows,
    expenseRows,
    machineRows,
    unsoldDownPayments,
    serviceRevenue: (await loadServiceRevenueSummary(db)).total
  })

  // Filter hanya untuk daftar mutasi. Posisi modal selalu dihitung dari semua mutasi.
  const from = toDateStr(q.dateFrom)
  const to = toDateStr(q.dateTo)
  const transactions = capitalRows.filter((r) => {
    const date = toDateStr(r.date)
    return (!q.type || r.type === q.type) && (!from || date >= from) && (!to || date <= to)
  })

  return {
    transactions,
    summary
  }
})
