import { and, eq, gte, lte } from 'drizzle-orm'
import { schema } from '../db/index.js'
import { summarizeServiceRevenue } from '../../utils/serviceRevenue.js'

// Baris pendapatan di luar penjualan dalam rentang tanggal: termin Proyek Sistem
// & invoice Langganan yang dibayar (paidAt) + hasil investasi sistem (date).
// { date, source, amount }.
export async function loadServiceRevenue(db, { dateFrom = null, dateTo = null } = {}) {
  const sysConds = [eq(schema.systemProjectPayments.status, 'paid')]
  if (dateFrom) sysConds.push(gte(schema.systemProjectPayments.paidAt, dateFrom))
  if (dateTo) sysConds.push(lte(schema.systemProjectPayments.paidAt, dateTo))
  const subConds = [eq(schema.subscriptionInvoices.status, 'paid')]
  if (dateFrom) subConds.push(gte(schema.subscriptionInvoices.paidAt, dateFrom))
  if (dateTo) subConds.push(lte(schema.subscriptionInvoices.paidAt, dateTo))
  const invConds = []
  if (dateFrom) invConds.push(gte(schema.systemInvestmentReturns.date, dateFrom))
  if (dateTo) invConds.push(lte(schema.systemInvestmentReturns.date, dateTo))
  const [sys, subs, inv] = await Promise.all([
    db.select({ date: schema.systemProjectPayments.paidAt, amount: schema.systemProjectPayments.amount })
      .from(schema.systemProjectPayments).where(and(...sysConds)),
    db.select({ date: schema.subscriptionInvoices.paidAt, amount: schema.subscriptionInvoices.total })
      .from(schema.subscriptionInvoices).where(and(...subConds)),
    db.select({ date: schema.systemInvestmentReturns.date, amount: schema.systemInvestmentReturns.amount })
      .from(schema.systemInvestmentReturns).where(invConds.length ? and(...invConds) : undefined)
  ])
  return [
    ...sys.filter((r) => r.date).map((r) => ({ date: String(r.date), source: 'system', amount: r.amount })),
    ...subs.filter((r) => r.date).map((r) => ({ date: String(r.date), source: 'subscription', amount: r.amount })),
    ...inv.filter((r) => r.date).map((r) => ({ date: String(r.date), source: 'investment', amount: r.amount }))
  ]
}

export async function loadServiceRevenueSummary(db, range = {}) {
  return summarizeServiceRevenue(await loadServiceRevenue(db, range))
}
