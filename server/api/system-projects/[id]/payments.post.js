import { useDb, schema } from '../../../db/index.js'
import { logAudit } from '../../../utils/audit.js'
import { getProjectOr404, idParam } from '../../../utils/systemProjects.js'

// Termin tambahan manual (mis. pemecahan termin atau tagihan lain).
export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const body = (await readBody(event)) || {}
  const db = useDb()
  await getProjectOr404(db, id)
  const label = String(body.label || '').trim().slice(0, 120)
  const amount = Math.max(Math.round(Number(body.amount) || 0), 0)
  if (!label || !amount) throw createError({ statusCode: 400, statusMessage: 'Nama termin dan nominal wajib diisi' })
  const [row] = await db.insert(schema.systemProjectPayments).values({
    projectId: id,
    label,
    trigger: String(body.trigger || '').trim() || null,
    amount,
    dueDate: /^\d{4}-\d{2}-\d{2}$/.test(body.dueDate || '') ? body.dueDate : null,
    sortOrder: 100
  }).returning()
  await logAudit(event, { action: 'create', entity: 'system_payment', entityId: row.id, summary: `Tambah termin "${label}"` })
  return row
})
