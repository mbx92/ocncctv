import { and, eq, gt } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { getSettings } from '../../../utils/settings.js'
import { clampShareTtlDays, newShareToken } from '../../../utils/invoice.js'

// POST /api/receipts/:id/share { rotate? } → { path: '/k/<token>', expiresAt, ttlDays, reused }
export default defineEventHandler(async (event) => {
  const id = Number(getRouterParam(event, 'id'))
  const body = await readBody(event).catch(() => ({}))
  const rotate = !!body?.rotate
  const db = useDb()
  const ttlDays = clampShareTtlDays((await getSettings()).invoiceShareTtlDays)

  const result = await db.transaction(async (tx) => {
    const [receipt] = await tx
      .select({ id: schema.paymentReceipts.id })
      .from(schema.paymentReceipts)
      .where(eq(schema.paymentReceipts.id, id))
    if (!receipt) throw createError({ statusCode: 404, statusMessage: 'Kwitansi tidak ditemukan' })
    if (!rotate) {
      const [existing] = await tx
        .select()
        .from(schema.receiptShareLinks)
        .where(and(eq(schema.receiptShareLinks.receiptId, id), gt(schema.receiptShareLinks.expiresAt, new Date())))
        .limit(1)
      if (existing) return { token: existing.token, expiresAt: existing.expiresAt, reused: true }
    } else {
      await tx.delete(schema.receiptShareLinks).where(eq(schema.receiptShareLinks.receiptId, id))
    }
    const token = newShareToken()
    const expiresAt = new Date(Date.now() + ttlDays * 24 * 60 * 60 * 1000)
    const [created] = await tx.insert(schema.receiptShareLinks).values({ receiptId: id, token, expiresAt }).returning()
    return { token: created.token, expiresAt: created.expiresAt, reused: false }
  })
  return { path: `/k/${result.token}`, expiresAt: result.expiresAt, ttlDays, reused: result.reused }
})
