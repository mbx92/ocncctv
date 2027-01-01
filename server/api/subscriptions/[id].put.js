import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { logAudit } from '../../utils/audit.js'
import { resolveCustomer } from '../../utils/customers.js'
import { idParam } from '../../utils/systemProjects.js'
import { getSubscriptionOr404, parseItems, replaceItems } from '../../utils/subscriptionBilling.js'
import { SUBSCRIPTION_STATUSES } from '../../../utils/subscriptions.js'

// Ubah info & status. Tarif (items) hanya bisa diubah langsung sebelum invoice pertama;
// setelah itu wajib lewat "Ubah tarif" (berlaku periode berikutnya, ada riwayat).
export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const body = (await readBody(event)) || {}
  const db = useDb()
  const sub = await getSubscriptionOr404(db, id)
  const has = (k) => Object.prototype.hasOwnProperty.call(body, k)
  const patch = { updatedAt: new Date() }
  if (has('name')) patch.name = String(body.name || '').trim().slice(0, 200) || sub.name
  if (has('customerContact')) patch.customerContact = String(body.customerContact || '').trim() || null
  if (has('notes')) patch.notes = String(body.notes || '').trim() || null
  if (has('endDate')) patch.endDate = /^\d{4}-\d{2}-\d{2}$/.test(body.endDate || '') ? body.endDate : null
  if (has('status')) {
    if (!SUBSCRIPTION_STATUSES[body.status]) throw createError({ statusCode: 400, statusMessage: 'Status tidak valid' })
    patch.status = body.status
  }
  const editsBilling = has('items') || has('anchorDate') || has('cycle')
  if (editsBilling && sub.periodsBilled > 0) {
    throw createError({ statusCode: 409, statusMessage: 'Sudah ada invoice. Pakai "Ubah tarif" agar berlaku periode berikutnya.' })
  }
  if (has('anchorDate') && /^\d{4}-\d{2}-\d{2}$/.test(body.anchorDate)) patch.anchorDate = body.anchorDate
  if (has('cycle')) patch.cycle = body.cycle === 'yearly' ? 'yearly' : 'monthly'
  await db.transaction(async (tx) => {
    if (has('customerName') || has('customerId')) {
      Object.assign(patch, await resolveCustomer(tx, { customerId: body.customerId, customerName: body.customerName || sub.customerName }, sub))
    }
    await tx.update(schema.subscriptions).set(patch).where(eq(schema.subscriptions.id, id))
    if (has('items')) await replaceItems(tx, id, parseItems(body.items))
  })
  await logAudit(event, { action: 'update', entity: 'subscription', entityId: id, summary: patch.status && patch.status !== sub.status ? `Langganan "${sub.name}" → ${SUBSCRIPTION_STATUSES[patch.status].label}` : `Ubah langganan "${sub.name}"` })
  return { ok: true }
})
