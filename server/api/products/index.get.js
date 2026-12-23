import { asc, eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { getHppForProducts } from '../../utils/productHpp.js'
import { loadProjectFinanceMap } from '../../utils/projectRevenue.js'
import { saleSettled } from '../../utils/salePayment.js'
import { localDateStr } from '../../utils/dates.js'
import { projectPaymentStatus } from '../../../utils/projectPayment.js'

function presentProjectFinance(p, finance) {
  const summary = finance?.summary
  const scopeRevenue = summary?.revenue ?? 0
  const fallbackRevenue = Math.max(Math.round(Number(p.erpTotalValue) || 0), 0)
  const hasRab = !!finance?.rab
  const hasScope = hasRab || (finance?.extraLines?.length > 0) || fallbackRevenue > 0
  const revenue = scopeRevenue > 0 ? scopeRevenue : fallbackRevenue
  const wageTotal = summary?.wageTotal ?? 0
  const goodsCost = summary?.goodsCost ?? 0
  const expenseTotal = summary?.expenseTotal ?? 0
  const discountAmount = summary?.discountAmount ?? 0
  const grossRevenue = summary?.grossRevenue ?? scopeRevenue
  const profit = scopeRevenue > 0 ? (summary?.profit ?? 0) : fallbackRevenue - goodsCost - wageTotal - expenseTotal

  return {
    hasRab,
    hasScope,
    rabId: finance?.rab?.id || null,
    customerName: finance?.rab?.customerName || p.customerName || null,
    goodsSale: summary?.goodsSale ?? 0,
    goodsCost,
    serviceSale: summary?.serviceSale ?? 0,
    grossRevenue: scopeRevenue > 0 ? grossRevenue : fallbackRevenue,
    discountAmount,
    revenue,
    profit,
    wageTotal,
    technicians: [...new Set((finance?.wages || []).map((w) => w.name).filter(Boolean))],
    expenseTotal,
    downPaymentTotal: (finance?.downPayments || []).reduce(
      (sum, row) => sum + Math.max(Math.round(Number(row.amount) || 0), 0),
      0
    )
  }
}

export default defineEventHandler(async () => {
  const db = useDb()
  const products = await db.select().from(schema.products).orderBy(asc(schema.products.name))
  const ids = products.map((p) => p.id)
  const hppMap = await getHppForProducts(ids)
  const financeMap = await loadProjectFinanceMap(db, schema, ids)
  // Invoice penjualan per proyek (langsung, atau lewat RAB proyek) untuk status pembayaran.
  const saleRows = await db
    .select({
      productId: schema.sales.productId,
      rabProjectId: schema.customOrders.projectId,
      paymentStatus: schema.sales.paymentStatus,
      paidAt: schema.sales.paidAt,
      dueDate: schema.sales.dueDate,
      quantity: schema.sales.quantity,
      salePricePerUnit: schema.sales.salePricePerUnit,
      discountAmount: schema.sales.discountAmount,
      downPaymentAmount: schema.sales.downPaymentAmount
    })
    .from(schema.sales)
    .leftJoin(schema.customOrders, eq(schema.sales.customOrderId, schema.customOrders.id))
  const salesByProject = new Map()
  for (const row of saleRows) {
    const pid = row.productId || row.rabProjectId
    if (!pid) continue
    const list = salesByProject.get(pid) || []
    list.push({ paymentStatus: row.paymentStatus, paidAt: row.paidAt, dueDate: row.dueDate, due: saleSettled(row).due })
    salesByProject.set(pid, list)
  }
  const soldIds = new Set(salesByProject.keys())
  const today = localDateStr()
  return products.map((p) => {
    const hpp = hppMap.get(p.id)
    const finance = financeMap.get(p.id)
    const financeView = presentProjectFinance(p, finance)
    const printMinutesPerUnit = (hpp?.recipeRows || []).reduce(
      (max, r) => Math.max(max, r.printTimeMinutes || 0),
      0
    )
    return {
      ...p,
      hpp: hpp?.total ?? 0,
      hasRecipe: (hpp?.recipeRows?.length ?? 0) > 0,
      printMinutesPerUnit,
      ...financeView,
      hasSale: soldIds.has(p.id),
      payment: projectPaymentStatus({
        sales: salesByProject.get(p.id) || [],
        downPaymentTotal: financeView.downPaymentTotal,
        today
      })
    }
  })
})
