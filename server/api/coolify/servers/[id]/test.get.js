import { useDb } from '../../../../db/index.js'
import { requireAdmin } from '../../../../utils/rbac.js'
import { idParam } from '../../../../utils/systemProjects.js'
import { getSettings } from '../../../../utils/settings.js'
import { checkNotice, getServerOr404 } from '../../../../utils/traefikServers.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const server = await getServerOr404(useDb(), idParam(event))
  if (!server.testUntil || server.testUntil <= new Date()) return { active: false }
  return { active: true, domain: server.testDomains[0], ...(await checkNotice(server.testDomains[0], (await getSettings()).coolifyPublicUrl)) }
})
