import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../../../db/index.js'
import { requireAdmin } from '../../../../utils/rbac.js'
import { logAudit } from '../../../../utils/audit.js'
import { getSettings } from '../../../../utils/settings.js'
import { clientOrThrow } from '../../../../utils/subscriptionService.js'
import { uuidParam } from '../../../../utils/coolifyMonitor.js'

// Tandai aplikasi milik sendiri supaya tidak dihitung "belum ditagih".
export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const uuid = uuidParam(event)
  const own = (await readBody(event))?.own === true
  const db = useDb()
  let name = uuid
  if (own) {
    try {
      name = (await clientOrThrow(await getSettings()).getApplication(uuid)).name
    } catch (e) {
      if (e.statusCode) throw e
      throw createError({ statusCode: 502, statusMessage: 'Coolify gagal', data: { message: e.message } })
    }
    await db.insert(schema.coolifyOwnApps).values({ uuid }).onConflictDoNothing()
  } else {
    await db.delete(schema.coolifyOwnApps).where(eq(schema.coolifyOwnApps.uuid, uuid))
  }
  await logAudit(event, { action: 'update', entity: 'coolify', summary: own ? `Tandai aplikasi "${name}" milik sendiri` : `Lepas tanda milik sendiri aplikasi ${name}` })
  return { own }
})
