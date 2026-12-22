import { useDb } from '../../../../db/index.js'
import { requireAdmin } from '../../../../utils/rbac.js'
import { idParam } from '../../../../utils/systemProjects.js'
import { getSettings } from '../../../../utils/settings.js'
import { clientOrThrow } from '../../../../utils/subscriptionService.js'
import { getServerOr404 } from '../../../../utils/traefikServers.js'

// Aplikasi di server ini yang punya domain, untuk uji pembelokan.
export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const server = await getServerOr404(useDb(), idParam(event))
  const client = clientOrThrow(await getSettings())
  try {
    const [apps, uuids] = await Promise.all([client.listApplications(), client.serverResources(server.uuid)])
    return apps.filter((a) => uuids.has(a.uuid) && a.domains.length).map(({ uuid, name, domain }) => ({ uuid, name, domain }))
  } catch (e) {
    throw createError({ statusCode: 502, statusMessage: 'Coolify gagal', data: { message: e.message } })
  }
})
