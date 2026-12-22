import { useDb, schema } from '../../../db/index.js'
import { requireAdmin } from '../../../utils/rbac.js'
import { getSettings } from '../../../utils/settings.js'
import { clientOrThrow } from '../../../utils/subscriptionService.js'

// Server di Coolify yang belum dipasang.
export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const client = clientOrThrow(await getSettings())
  const used = new Set((await useDb().select({ uuid: schema.coolifyServers.uuid }).from(schema.coolifyServers)).map((s) => s.uuid))
  try {
    return (await client.listServers()).filter((s) => !used.has(s.uuid))
  } catch (e) {
    throw createError({ statusCode: 502, statusMessage: 'Coolify gagal', data: { message: e.message } })
  }
})
