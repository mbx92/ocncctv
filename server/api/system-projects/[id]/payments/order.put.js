import { asc, eq } from 'drizzle-orm'
import { useDb, schema } from '../../../../db/index.js'
import { logAudit } from '../../../../utils/audit.js'
import { getProjectOr404, idParam } from '../../../../utils/systemProjects.js'
import { samePaymentSet } from '../../../../../utils/systemExecution.js'

// Simpan urutan termin. ids harus memuat semua termin proyek, sesuai urutan barunya.
export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const body = (await readBody(event)) || {}
  const ids = Array.isArray(body.ids) ? body.ids.map(Number) : []
  const db = useDb()
  const project = await getProjectOr404(db, id)
  await db.transaction(async (tx) => {
    const rows = await tx.select({ id: schema.systemProjectPayments.id }).from(schema.systemProjectPayments)
      .where(eq(schema.systemProjectPayments.projectId, id)).orderBy(asc(schema.systemProjectPayments.id)).for('update')
    if (!samePaymentSet(ids, rows.map((r) => r.id))) {
      throw createError({ statusCode: 409, statusMessage: 'Daftar termin sudah berubah. Muat ulang halaman lalu urutkan lagi' })
    }
    for (const [i, paymentId] of ids.entries()) {
      await tx.update(schema.systemProjectPayments).set({ sortOrder: i }).where(eq(schema.systemProjectPayments.id, paymentId))
    }
  })
  await logAudit(event, { action: 'update', entity: 'system_project', entityId: id, summary: `Ubah urutan termin "${project.name}"` })
  return { ok: true }
})
