import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { logAudit } from '../../utils/audit.js'
import { getSettings } from '../../utils/settings.js'
import { getQuoteOr404, idParam, loadQuoteFull, parseQuoteBody, replaceQuoteChildren } from '../../utils/systemProjects.js'

// Hanya draf yang bisa diubah. Penawaran terkirim diubah lewat versi baru.
export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const db = useDb()
  const quote = await getQuoteOr404(db, id)
  if (quote.status !== 'draft') {
    throw createError({ statusCode: 409, statusMessage: 'Penawaran sudah dikirim. Buat versi baru untuk mengubahnya.' })
  }
  const roles = await db.select().from(schema.systemRoles)
  const parsed = parseQuoteBody(await readBody(event), new Map(roles.map((r) => [r.id, r])))
  await db.transaction(async (tx) => {
    await tx.update(schema.systemQuotes).set({ ...parsed.header, updatedAt: new Date() }).where(eq(schema.systemQuotes.id, id))
    await replaceQuoteChildren(tx, id, parsed)
  })
  await db.update(schema.systemProjects).set({ updatedAt: new Date() }).where(eq(schema.systemProjects.id, quote.projectId))
  await logAudit(event, { action: 'update', entity: 'system_quote', entityId: id, summary: `Ubah penawaran ${quote.number} v${quote.version}` })
  const settings = await getSettings()
  return loadQuoteFull(db, await getQuoteOr404(db, id), settings.systemSubtotalRounding)
})
