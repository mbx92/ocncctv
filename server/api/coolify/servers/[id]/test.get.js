import { useDb } from '../../../../db/index.js'
import { requireAdmin } from '../../../../utils/rbac.js'
import { idParam } from '../../../../utils/systemProjects.js'
import { getSettings } from '../../../../utils/settings.js'
import { TEST_MINUTES, checkNotice, getServerOr404 } from '../../../../utils/traefikServers.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const server = await getServerOr404(useDb(), idParam(event))
  if (!server.testUntil || server.testUntil <= new Date()) return { active: false }
  const result = await checkNotice(server.testDomains[0], (await getSettings()).coolifyPublicUrl)
  // Traefik mengambil perubahan tiap ±5 detik; sebelum itu jawaban aplikasi memang wajar.
  const seconds = (Date.now() - (server.testUntil - TEST_MINUTES * 60_000)) / 1000
  if (!result.ok && seconds < 12) result.detail = 'menunggu Traefik mengambil perubahan…'
  return { active: true, domain: server.testDomains[0], ...result }
})
