import { requireAdmin } from '../../../../utils/rbac.js'
import { logAudit } from '../../../../utils/audit.js'
import { idParam } from '../../../../utils/systemProjects.js'
import { actorName, suspendManually } from '../../../../utils/subscriptionService.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const id = idParam(event)
  const { sub, ...result } = await suspendManually(id, await actorName(event))
  await logAudit(event, { action: 'update', entity: 'subscription', entityId: id, summary: `Tangguhkan layanan "${sub.name}" manual · ${result.count} aplikasi` })
  return result
})
