import { useDb, schema } from '../../db/index.js'
import { requireAdmin } from '../../utils/rbac.js'
import { getSettings } from '../../utils/settings.js'
import { clientOrThrow } from '../../utils/subscriptionService.js'

// Daftar aplikasi Coolify untuk dihubungkan ke langganan.
export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const client = clientOrThrow(await getSettings())
  let apps
  try {
    apps = await client.listApplications()
  } catch (e) {
    throw createError({ statusCode: 502, statusMessage: 'Coolify gagal', data: { message: e.message } })
  }
  const linked = await useDb().select({ uuid: schema.subscriptionApps.uuid }).from(schema.subscriptionApps)
  const used = new Set(linked.map((l) => l.uuid))
  return apps.map((a) => ({ ...a, linked: used.has(a.uuid) }))
})
