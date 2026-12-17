import { and, eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { logAudit } from '../../utils/audit.js'
import { idParam } from '../../utils/systemProjects.js'

export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const db = useDb()
  const [ch] = await db.select().from(schema.subscriptionRateChanges).where(eq(schema.subscriptionRateChanges.id, id))
  if (!ch) throw createError({ statusCode: 404, statusMessage: 'Perubahan tarif tidak ditemukan' })
  if (ch.status !== 'scheduled') throw createError({ statusCode: 409, statusMessage: 'Perubahan tarif sudah berlaku' })
  await db.update(schema.subscriptionRateChanges).set({ status: 'cancelled' }).where(eq(schema.subscriptionRateChanges.id, id))
  await db.delete(schema.systemShareLinks).where(and(eq(schema.systemShareLinks.kind, 'notice'), eq(schema.systemShareLinks.refId, id)))
  await logAudit(event, { action: 'update', entity: 'subscription_rate_change', entityId: id, summary: 'Batalkan perubahan tarif' })
  return { ok: true }
})
