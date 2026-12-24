import { and, gte, lte } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { loadSalesWithHpp, marginPercent, receivedFromSales } from '../../utils/salesAggregate.js'
import { isOperatingExpenseCategory } from '../../utils/expensePl.js'
import { toDateStr } from '../../utils/dates.js'
import { loadServiceRevenueSummary } from '../../utils/serviceRevenue.js'

// Ringkasan laba rugi.
// Laba kotor = revenue bersih − biaya material (HPP penjualan).
// Laba bersih = laba kotor − biaya operasional (tanpa pembelian material/packaging & aset).
export default defineEventHandler(async (event) => {
  const q = getQuery(event)
  const dateFrom = toDateStr(q.dateFrom)
  const dateTo = toDateStr(q.dateTo)
  const db = useDb()
  const sales = await loadSalesWithHpp({ dateFrom, dateTo })

  const conds = []
  if (dateFrom) conds.push(gte(schema.expenses.date, dateFrom))
  if (dateTo) conds.push(lte(schema.expenses.date, dateTo))
  const expenses = await db
    .select({ category: schema.expenses.category, amount: schema.expenses.amount })
    .from(schema.expenses)
    .where(conds.length ? and(...conds) : undefined)

  // Termin Proyek Sistem & Langganan yang dibayar dalam periode (tanpa HPP).
  const service = await loadServiceRevenueSummary(db, { dateFrom, dateTo })
  const salesGrossRevenue = sales.reduce((a, s) => a + s.grossRevenue, 0)
  const grossRevenue = salesGrossRevenue + service.total
  const netRevenue = sales.reduce((a, s) => a + s.netRevenue, 0) + service.total
  const discounts = sales.reduce((a, s) => a + (s.discountAmount || 0), 0)
  const cogs = sales.reduce((a, s) => a + s.totalHpp, 0)
  const grossProfit = netRevenue - cogs

  const byCategory = {}
  for (const e of expenses) byCategory[e.category] = (byCategory[e.category] || 0) + (Number(e.amount) || 0)
  const materialPurchases = byCategory.material || 0
  const machinePurchases = byCategory.machine || 0
  const operatingExpenses = expenses
    .filter((e) => isOperatingExpenseCategory(e.category))
    .reduce((a, e) => a + (Number(e.amount) || 0), 0)
  const netProfit = grossProfit - operatingExpenses

  return {
    unitsSold: sales.reduce((a, s) => a + s.quantity, 0),
    orderCount: sales.length,
    salesGrossRevenue,
    systemRevenue: service.system,
    subscriptionRevenue: service.subscription,
    investmentRevenue: service.investment,
    servicePaymentCount: service.count,
    grossRevenue,
    discounts,
    netRevenue,
    // Uang yang sudah masuk dari pendapatan periode ini (DP dihitung).
    received: receivedFromSales(sales) + service.total,
    cogs,
    grossProfit,
    grossProfitPercent: marginPercent(grossProfit, netRevenue),
    operatingExpenses,
    netProfit,
    netProfitPercent: marginPercent(netProfit, netRevenue),
    materialPurchases,
    machinePurchases,
    totalCashOut: expenses.reduce((a, e) => a + (Number(e.amount) || 0), 0),
    expensesByCategory: byCategory
  }
})
