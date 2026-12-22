import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../../../db/index.js'
import { requireAdmin } from '../../../../utils/rbac.js'
import { logAudit } from '../../../../utils/audit.js'
import { idParam } from '../../../../utils/systemProjects.js'
import { getSubscriptionOr404 } from '../../../../utils/subscriptionBilling.js'
import { BLOCK_MODES, normalizeBlockDays } from '../../../../../utils/serviceBlock.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const id = idParam(event)
  const body = (await readBody(event)) || {}
  const db = useDb()
  const sub = await getSubscriptionOr404(db, id)
  const days = normalizeBlockDays(body.warnDays, body.suspendDays)
  if (days.error) throw createError({ statusCode: 400, statusMessage: 'Hari tidak valid', data: { message: days.error } })
  if (!BLOCK_MODES[body.mode]) throw createError({ statusCode: 400, statusMessage: 'Cara memblokir tidak valid' })
  const exemptUntil = body.exemptUntil || null
  if (exemptUntil && !/^\d{4}-\d{2}-\d{2}$/.test(exemptUntil)) throw createError({ statusCode: 400, statusMessage: 'Tanggal pengecualian tidak valid' })
  await db.update(schema.subscriptions).set({
    blockEnabled: body.enabled !== false,
    blockWarnDays: days.warnDays,
    blockSuspendDays: days.suspendDays,
    blockMode: body.mode,
    blockExemptUntil: exemptUntil,
    graceNotice: body.graceNotice === true,
    updatedAt: new Date()
  }).where(eq(schema.subscriptions.id, id))
  await logAudit(event, { action: 'update', entity: 'subscription', entityId: id, summary: `Blokir otomatis "${sub.name}" ${body.enabled !== false ? `aktif H+${days.warnDays}/H+${days.suspendDays}` : 'dimatikan'}${exemptUntil ? ` · dikecualikan sampai ${exemptUntil}` : ''}${body.graceNotice === true ? ' · halaman masa tenggang menyala' : ''}` })
  return { ok: true }
})
