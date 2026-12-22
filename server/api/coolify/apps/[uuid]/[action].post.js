import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../../../db/index.js'
import { requireAdmin } from '../../../../utils/rbac.js'
import { logAudit } from '../../../../utils/audit.js'
import { getSettings } from '../../../../utils/settings.js'
import { actorName, clientOrThrow, serviceLock } from '../../../../utils/subscriptionService.js'
import { selfCheck, uuidParam } from '../../../../utils/coolifyMonitor.js'

const ACTIONS = { start: 'Nyalakan', stop: 'Hentikan', restart: 'Restart' }

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const uuid = uuidParam(event)
  const action = getRouterParam(event, 'action')
  if (!Object.hasOwn(ACTIONS, action)) throw createError({ statusCode: 404, statusMessage: 'Tindakan tidak dikenal' })
  const settings = await getSettings()
  const client = clientOrThrow(settings)
  const db = useDb()
  const app = await serviceLock(async () => {
    // Penangguhan punya alurnya sendiri; menyalakan dari sini akan membuat statusnya tidak cocok.
    const [link] = await db.select().from(schema.subscriptionApps).where(eq(schema.subscriptionApps.uuid, uuid))
    if (link?.suspendedMode === 'stop') throw createError({ statusCode: 409, statusMessage: 'Aplikasi ini ditangguhkan. Aktifkan lagi dari halaman langganannya.' })
    try {
      const found = await client.getApplication(uuid)
      if (selfCheck(event, settings)(found)) throw createError({ statusCode: 409, statusMessage: 'Ini aplikasi OCN sendiri. Atur langsung di Coolify.' })
      await client.control(uuid, action)
      return found
    } catch (e) {
      if (e.statusCode) throw e
      const hint = e.coolifyStatus === 403 ? '. Token perlu izin deploy.' : ''
      throw createError({ statusCode: 502, statusMessage: 'Coolify gagal', data: { message: `${e.message}${hint}` } })
    }
  })
  await db.insert(schema.coolifyAppLogs).values({ uuid, action, actor: await actorName(event), createdAt: new Date() })
  await logAudit(event, { action: 'update', entity: 'coolify', summary: `${ACTIONS[action]} aplikasi "${app.name}" di Coolify` })
  return { ok: true }
})
