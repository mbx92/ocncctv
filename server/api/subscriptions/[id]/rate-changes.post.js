import { and, eq } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { logAudit } from '../../../utils/audit.js'
import { idParam } from '../../../utils/systemProjects.js'
import { getSubscriptionOr404, loadItemsBySub, parseItems, plainItems } from '../../../utils/subscriptionBilling.js'
import { validateRateChange, itemsTotal } from '../../../../utils/subscriptions.js'
import { localDateStr } from '../../../utils/dates.js'

// Ubah tarif manual: berlaku mulai jatuh tempo periode yang belum ditagih, dengan
// surat pemberitahuan ≥ 30 hari sebelumnya. Invoice yang sudah terbit tidak berubah.
export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const body = (await readBody(event)) || {}
  const db = useDb()
  const sub = await getSubscriptionOr404(db, id)
  if (sub.status === 'ended') throw createError({ statusCode: 409, statusMessage: 'Langganan sudah berakhir' })
  const newItems = parseItems(body.items)
  const noticeDate = /^\d{4}-\d{2}-\d{2}$/.test(body.noticeDate || '') ? body.noticeDate : localDateStr()
  const effectiveFrom = String(body.effectiveFrom || '')
  const errors = validateRateChange({ anchor: sub.anchorDate, cycle: sub.cycle, billed: sub.periodsBilled, effectiveFrom, noticeDate })
  if (errors.length) throw createError({ statusCode: 400, statusMessage: errors.join(' ') })
  const [dup] = await db.select({ id: schema.subscriptionRateChanges.id }).from(schema.subscriptionRateChanges).where(and(
    eq(schema.subscriptionRateChanges.subscriptionId, id), eq(schema.subscriptionRateChanges.status, 'scheduled')
  )).limit(1)
  if (dup) throw createError({ statusCode: 409, statusMessage: 'Sudah ada perubahan tarif terjadwal. Batalkan dulu jika ingin mengganti.' })
  const current = (await loadItemsBySub(db, [id])).get(id)
  const [row] = await db.insert(schema.subscriptionRateChanges).values({
    subscriptionId: id,
    effectiveFrom,
    noticeDate,
    oldAmount: itemsTotal(current),
    newAmount: itemsTotal(newItems),
    oldItems: plainItems(current),
    newItems: plainItems(newItems),
    reason: String(body.reason || '').trim() || null
  }).returning()
  await logAudit(event, { action: 'create', entity: 'subscription_rate_change', entityId: row.id, summary: `Tarif "${sub.name}" ${row.oldAmount} → ${row.newAmount} mulai ${effectiveFrom}` })
  return row
})
