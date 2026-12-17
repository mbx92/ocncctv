import { desc } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { getSettings } from '../../utils/settings.js'
import { latestQuotesByProject, loadQuoteChildren, systemQuoteTotals } from '../../utils/systemProjects.js'

// Daftar proyek sistem + nilai penawaran terakhir (yang belum diganti versi baru).
export default defineEventHandler(async () => {
  const db = useDb()
  const projects = await db.select().from(schema.systemProjects).orderBy(desc(schema.systemProjects.updatedAt))
  const latest = await latestQuotesByProject(db, projects.map((p) => p.id))
  const quoteIds = [...latest.values()].map((q) => q.id)
  const children = await loadQuoteChildren(db, quoteIds)
  const { systemSubtotalRounding: rounding } = await getSettings()
  return projects.map((p) => {
    const q = latest.get(p.id)
    if (!q) return { ...p, latestQuote: null }
    const t = systemQuoteTotals({ ...q, ...children.get(q.id) }, { rounding })
    return {
      ...p,
      latestQuote: {
        id: q.id,
        number: q.number,
        version: q.version,
        status: q.status,
        total: t.total,
        recurringTotal: t.recurringTotal,
        recurringCycle: q.recurringCycle
      }
    }
  })
})
