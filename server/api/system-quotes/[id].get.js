import { asc, eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { getSettings } from '../../utils/settings.js'
import { getProjectOr404, getQuoteOr404, idParam, loadQuoteFull } from '../../utils/systemProjects.js'

export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const db = useDb()
  const quote = await getQuoteOr404(db, id)
  const settings = await getSettings()
  const [full, project, versions] = await Promise.all([
    loadQuoteFull(db, quote, settings.systemSubtotalRounding),
    getProjectOr404(db, quote.projectId),
    db.select({ id: schema.systemQuotes.id, version: schema.systemQuotes.version, status: schema.systemQuotes.status })
      .from(schema.systemQuotes)
      .where(eq(schema.systemQuotes.number, quote.number))
      .orderBy(asc(schema.systemQuotes.version))
  ])
  return {
    ...full,
    project: { id: project.id, name: project.name, customerName: project.customerName, stage: project.stage },
    versions,
    rounding: settings.systemSubtotalRounding
  }
})
