import { and, eq } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { logAudit } from '../../../utils/audit.js'
import { getProjectOr404, idParam } from '../../../utils/systemProjects.js'
import { ymdOrToday } from '../../../utils/systemExecution.js'
import { createSubscriptionFromProject, runSubscriptionBillingQuietly } from '../../../utils/subscriptionBilling.js'

// BAST / serah terima: catat tanggal, pindah ke tahap Pemeliharaan, dan (opsional) buat
// langganan dari biaya berulang di penawaran disetujui. Jatuh tempo pertama = tanggal BAST
// (bisa diubah lewat anchorDate).
export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const body = (await readBody(event)) || {}
  const db = useDb()
  const project = await getProjectOr404(db, id)
  const handoverAt = ymdOrToday(body.handoverAt)
  const anchorDate = /^\d{4}-\d{2}-\d{2}$/.test(body.anchorDate || '') ? body.anchorDate : handoverAt
  const result = await db.transaction(async (tx) => {
    await tx.update(schema.systemProjects)
      .set({ handoverAt, stage: 'maintenance', updatedAt: new Date() })
      .where(eq(schema.systemProjects.id, id))
    let subscription = null
    // Proyek investasi diserahkan ke partner: tidak ada langganan ke klien.
    if (body.createSubscription !== false && project.businessModel !== 'investment') {
      const [existing] = await tx.select({ id: schema.subscriptions.id }).from(schema.subscriptions)
        .where(and(eq(schema.subscriptions.projectId, id))).limit(1)
      if (existing) throw createError({ statusCode: 409, statusMessage: 'Proyek ini sudah punya langganan' })
      subscription = await createSubscriptionFromProject(tx, project, { anchorDate })
    }
    return { handoverAt, subscription }
  })
  await logAudit(event, {
    action: 'update', entity: 'system_project', entityId: id,
    summary: `BAST "${project.name}" ${handoverAt}${result.subscription ? ` · langganan mulai ${anchorDate}` : ''}`
  })
  if (result.subscription) await runSubscriptionBillingQuietly('BAST')
  return result
})
