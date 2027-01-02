import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { balanceSheet } from '../../utils/balanceSheet.js'
import { localDateStr, toDateStr } from '../../utils/dates.js'
import { loadSalesWithHpp } from '../../utils/salesAggregate.js'
import { loadServiceRevenue } from '../../utils/serviceRevenue.js'
import { loadStockValueAt } from '../../utils/stockValue.js'

// GET /api/reports/balance?date=: neraca per tanggal (default hari ini, tidak bisa tanggal depan).
export default defineEventHandler(async (event) => {
  const db = useDb()
  const today = localDateStr()
  const asked = toDateStr(getQuery(event).date) || today
  const date = asked > today ? today : asked
  const [capital, sales, downPayments, services, expenses, machines, stock] = await Promise.all([
    db.select().from(schema.capitalTransactions),
    loadSalesWithHpp({ dateTo: date }),
    db.select().from(schema.projectDownPayments),
    loadServiceRevenue(db, { dateTo: date }),
    db
      .select({ date: schema.expenses.date, amount: schema.expenses.amount, category: schema.expenses.category, categoryName: schema.expenseCategories.name })
      .from(schema.expenses)
      .leftJoin(schema.expenseCategories, eq(schema.expenses.category, schema.expenseCategories.key)),
    db.select().from(schema.machines),
    loadStockValueAt(db, schema, date)
  ])
  return balanceSheet({ date, capital, sales, downPayments, services, expenses, machines, stock })
})
