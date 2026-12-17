import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { logAudit } from '../../../utils/audit.js'
import { idParam } from '../../../utils/systemProjects.js'
import { crCode } from '../../../utils/systemChangeRequests.js'
import { todayYmd } from '../../../utils/systemExecution.js'

// status: approved | rejected | done | proposed.
// Saat disetujui: tambah modul (progres) dan termin tagihan sebesar nilai CR.
const ALLOWED = { proposed: ['approved', 'rejected'], approved: ['done'], rejected: ['proposed'], done: ['approved'] }

export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const body = (await readBody(event)) || {}
  const db = useDb()
  const [cr] = await db.select().from(schema.systemChangeRequests).where(eq(schema.systemChangeRequests.id, id))
  if (!cr) throw createError({ statusCode: 404, statusMessage: 'Change request tidak ditemukan' })
  if (!(ALLOWED[cr.status] || []).includes(body.status)) throw createError({ statusCode: 400, statusMessage: 'Perubahan status tidak valid' })
  const code = crCode(cr.seq)
  await db.transaction(async (tx) => {
    await tx.update(schema.systemChangeRequests)
      .set({ status: body.status, decidedAt: ['approved', 'rejected'].includes(body.status) ? todayYmd() : cr.decidedAt })
      .where(eq(schema.systemChangeRequests.id, id))
    if (body.status === 'approved' && cr.status === 'proposed') {
      if (body.addModule !== false) {
        await tx.insert(schema.systemProjectModules).values({
          projectId: cr.projectId, changeRequestId: cr.id, name: `${code} · ${cr.title}`,
          description: cr.description, price: cr.amount, days: cr.days || 0, sortOrder: 200 + cr.seq
        })
      }
      if (body.addPayment !== false && cr.amount > 0) {
        await tx.insert(schema.systemProjectPayments).values({
          projectId: cr.projectId, changeRequestId: cr.id, label: `${code} · ${cr.title}`.slice(0, 120),
          trigger: String(body.paymentTrigger || '').trim() || 'Saat CR disetujui', amount: cr.amount, sortOrder: 200 + cr.seq
        })
      }
    }
  })
  await logAudit(event, { action: 'update', entity: 'system_change_request', entityId: id, summary: `${code} → ${body.status}` })
  return { ok: true }
})
