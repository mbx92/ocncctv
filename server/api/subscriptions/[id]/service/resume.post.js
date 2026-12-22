import { requireAdmin } from '../../../../utils/rbac.js'
import { logAudit } from '../../../../utils/audit.js'
import { idParam } from '../../../../utils/systemProjects.js'
import { actorName, resumeManually } from '../../../../utils/subscriptionService.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const id = idParam(event)
  const { sub, ...result } = await resumeManually(id, await actorName(event))
  await logAudit(event, { action: 'update', entity: 'subscription', entityId: id, summary: `Aktifkan layanan "${sub.name}" manual · ${result.count} aplikasi` })
  return result
})
