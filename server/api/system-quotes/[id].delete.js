import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { logAudit } from '../../utils/audit.js'
import { getQuoteOr404, idParam } from '../../utils/systemProjects.js'

export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const db = useDb()
  const quote = await getQuoteOr404(db, id)
  if (quote.status !== 'draft') {
    throw createError({ statusCode: 409, statusMessage: 'Hanya draf yang bisa dihapus' })
  }
  await db.delete(schema.systemQuotes).where(eq(schema.systemQuotes.id, id))
  await logAudit(event, { action: 'delete', entity: 'system_quote', entityId: id, summary: `Hapus draf ${quote.number} v${quote.version}` })
  return { ok: true, projectId: quote.projectId }
})
