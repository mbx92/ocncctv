import { and, desc, eq, gte, inArray, lte } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { loadRabLines, withRabTotals } from '../../utils/customOrders.js'
import { normalizeJobType } from '../../utils/jobType.js'
import { localDateStr } from '../../utils/dates.js'

export default defineEventHandler(async (event) => {
  const q = getQuery(event)
  const db = useDb()
  const conds = []
  if (q.status) conds.push(eq(schema.customOrders.status, q.status))
  const jobType = normalizeJobType(q.jobType)
  if (jobType) conds.push(eq(schema.customOrders.jobType, jobType))
  if (q.dateFrom) conds.push(gte(schema.customOrders.date, q.dateFrom))
  if (q.dateTo) conds.push(lte(schema.customOrders.date, q.dateTo))

  const rows = await db
    .select()
    .from(schema.customOrders)
    .where(conds.length ? and(...conds) : undefined)
    .orderBy(desc(schema.customOrders.date), desc(schema.customOrders.id))

  const lineMap = await loadRabLines(
    db,
    rows.map((r) => r.id)
  )
  // Tanggal deal = saat proyeknya dibuat; RAB sendiri hanya menyimpan tanggal penawaran.
  const projectIds = rows.map((r) => r.projectId).filter(Boolean)
  const projects = projectIds.length
    ? await db
      .select({ id: schema.products.id, createdAt: schema.products.createdAt })
      .from(schema.products)
      .where(inArray(schema.products.id, projectIds))
    : []
  const dealDates = new Map(projects.map((p) => [p.id, p.createdAt ? localDateStr(p.createdAt) : null]))
  return rows.map((row) =>
    withRabTotals(row, lineMap.get(row.id) || [], { dealDate: dealDates.get(row.projectId) || null })
  )
})
