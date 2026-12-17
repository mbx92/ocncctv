import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { logAudit } from '../../utils/audit.js'
import { idParam } from '../../utils/systemProjects.js'
import { getPaymentOr404 } from '../../utils/systemExecution.js'

export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const db = useDb()
  const payment = await getPaymentOr404(db, id)
  if (payment.status !== 'planned') throw createError({ statusCode: 409, statusMessage: 'Hanya termin yang belum ditagihkan yang bisa dihapus' })
  await db.delete(schema.systemProjectPayments).where(eq(schema.systemProjectPayments.id, id))
  await logAudit(event, { action: 'delete', entity: 'system_payment', entityId: id, summary: `Hapus termin "${payment.label}"` })
  return { ok: true }
})
