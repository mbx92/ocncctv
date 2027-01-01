import { asc, desc } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { requireAdmin } from '../../../utils/rbac.js'

// Riwayat opname, terbaru dulu.
export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const db = useDb()
  const [counts, lines] = await Promise.all([
    db.select().from(schema.stockCounts).orderBy(desc(schema.stockCounts.date), desc(schema.stockCounts.id)),
    db.select().from(schema.stockCountLines).orderBy(asc(schema.stockCountLines.name))
  ])
  const byCount = Map.groupBy(lines, (l) => l.countId)
  return counts.map((c) => ({ ...c, lines: byCount.get(c.id) || [] }))
})
