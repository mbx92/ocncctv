import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../../../../db/index.js'
import { requireAdmin } from '../../../../../utils/rbac.js'
import { logAudit } from '../../../../../utils/audit.js'
import { idParam } from '../../../../../utils/systemProjects.js'
import { getSettings } from '../../../../../utils/settings.js'
import { getSubscriptionOr404 } from '../../../../../utils/subscriptionBilling.js'
import { findServerId } from '../../../../../utils/traefikServers.js'
import { clientOrThrow } from '../../../../../utils/subscriptionService.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const id = idParam(event)
  const uuid = String((await readBody(event))?.uuid || '').trim()
  if (!/^[\w-]{1,100}$/.test(uuid)) throw createError({ statusCode: 400, statusMessage: 'Pilih aplikasi' })
  const db = useDb()
  const sub = await getSubscriptionOr404(db, id)
  const settings = await getSettings()
  let app
  let serverId = null
  try {
    const client = clientOrThrow(settings)
    app = await client.getApplication(uuid)
    serverId = await findServerId(db, client, uuid)
  } catch (e) {
    if (e.statusCode) throw e
    throw createError({ statusCode: 502, statusMessage: 'Coolify gagal', data: { message: e.message } })
  }
  const [row] = await db.insert(schema.subscriptionApps).values({ subscriptionId: id, uuid, name: app.name, domain: app.domain, domains: app.domains, serverId })
    .onConflictDoNothing().returning()
  if (!row) throw createError({ statusCode: 409, statusMessage: 'Aplikasi ini sudah terhubung ke langganan' })
  // Default Pengaturan disalin saat pertama kali dihubungkan.
  if (sub.blockSuspendDays == null) {
    await db.update(schema.subscriptions).set({
      blockWarnDays: settings.coolifyWarnDays, blockSuspendDays: settings.coolifySuspendDays, blockMode: settings.coolifyMode
    }).where(eq(schema.subscriptions.id, id))
  }
  await logAudit(event, { action: 'update', entity: 'subscription', entityId: id, summary: `Hubungkan aplikasi Coolify "${app.name}" ke "${sub.name}"` })
  return row
})
