import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { logAudit } from '../../utils/audit.js'
import { idParam } from '../../utils/systemProjects.js'
import { getPaymentOr404 } from '../../utils/systemExecution.js'

// Nominal hanya bisa diubah sebelum ditagihkan; label/pemicu/jatuh tempo/catatan selama belum lunas.
export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const body = (await readBody(event)) || {}
  const db = useDb()
  const payment = await getPaymentOr404(db, id)
  if (payment.status === 'paid') throw createError({ statusCode: 409, statusMessage: 'Termin lunas tidak bisa diubah' })
  const patch = {
    label: String(body.label || '').trim().slice(0, 120) || payment.label,
    trigger: String(body.trigger || '').trim() || null,
    dueDate: /^\d{4}-\d{2}-\d{2}$/.test(body.dueDate || '') ? body.dueDate : null,
    notes: String(body.notes || '').trim() || null
  }
  if (payment.status === 'planned' && body.amount !== undefined) {
    patch.amount = Math.max(Math.round(Number(body.amount) || 0), 0)
    // Persen tercetak di invoice, jadi ikut nominal barunya.
    if (payment.percent && patch.amount !== payment.amount) {
      patch.percent = payment.amount ? Math.round((payment.percent * patch.amount * 100) / payment.amount) / 100 : null
    }
  }
  const [row] = await db.update(schema.systemProjectPayments).set(patch).where(eq(schema.systemProjectPayments.id, id)).returning()
  await logAudit(event, { action: 'update', entity: 'system_payment', entityId: id, summary: `Ubah termin "${row.label}"` })
  return row
})
