import { useDb, schema } from '../../db/index.js'
import { logAudit } from '../../utils/audit.js'
import { resolveCustomer } from '../../utils/customers.js'
import { parseItems, replaceItems } from '../../utils/subscriptionBilling.js'

// Langganan manual (klien lama / tanpa Proyek Sistem).
export default defineEventHandler(async (event) => {
  const body = (await readBody(event)) || {}
  const name = String(body.name || '').trim().slice(0, 200)
  const customerName = String(body.customerName || '').trim().slice(0, 200)
  if (!name || !(customerName || Number(body.customerId) > 0)) throw createError({ statusCode: 400, statusMessage: 'Nama layanan dan klien wajib diisi' })
  if (!/^\d{4}-\d{2}-\d{2}$/.test(body.anchorDate || '')) throw createError({ statusCode: 400, statusMessage: 'Tanggal jatuh tempo pertama wajib diisi' })
  const items = parseItems(body.items)
  const db = useDb()
  const sub = await db.transaction(async (tx) => {
    const [row] = await tx.insert(schema.subscriptions).values({
      name,
      ...(await resolveCustomer(tx, body)),
      customerContact: String(body.customerContact || '').trim() || null,
      cycle: body.cycle === 'yearly' ? 'yearly' : 'monthly',
      anchorDate: body.anchorDate,
      projectId: Number(body.projectId) > 0 ? Number(body.projectId) : null,
      notes: String(body.notes || '').trim() || null
    }).returning()
    await replaceItems(tx, row.id, items)
    return row
  })
  await logAudit(event, { action: 'create', entity: 'subscription', entityId: sub.id, summary: `Langganan "${sub.name}" · ${sub.customerName}` })
  return sub
})
