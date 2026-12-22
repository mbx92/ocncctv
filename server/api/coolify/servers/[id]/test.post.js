import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../../../db/index.js'
import { requireAdmin } from '../../../../utils/rbac.js'
import { logAudit } from '../../../../utils/audit.js'
import { idParam } from '../../../../utils/systemProjects.js'
import { getSettings } from '../../../../utils/settings.js'
import { clientOrThrow } from '../../../../utils/subscriptionService.js'
import { TEST_MINUTES, checkNotice, getServerOr404, hostOf } from '../../../../utils/traefikServers.js'

// Belokkan satu aplikasi beberapa menit untuk memastikan rute & HTTPS berfungsi. uuid kosong = hentikan uji.
export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const db = useDb()
  const server = await getServerOr404(db, idParam(event))
  const uuid = String((await readBody(event))?.uuid || '')
  if (!uuid) {
    await db.update(schema.coolifyServers).set({ testDomains: null, testUntil: null }).where(eq(schema.coolifyServers.id, server.id))
    return { ok: true }
  }
  const settings = await getSettings()
  // Alamat publik harus langsung menampilkan halaman pemberitahuan, tanpa pengalihan (mis. http → https).
  const self = await checkNotice(`${settings.coolifyPublicUrl}/api/public/suspended`, settings.coolifyPublicUrl)
  if (self.reason) throw createError({ statusCode: 400, statusMessage: 'Alamat publik OCN mengalihkan', data: { message: `Alamat publik OCN ${self.detail.replace(/^sudah dibelokkan, tapi alamat publik OCN /, '')}` } })
  const client = clientOrThrow(settings)
  let app
  try {
    if (!(await client.serverResources(server.uuid)).has(uuid)) throw new Error('Aplikasi tidak ada di server ini')
    app = await client.getApplication(uuid)
  } catch (e) {
    throw createError({ statusCode: 502, statusMessage: 'Coolify gagal', data: { message: e.message } })
  }
  if (!app.domains.length) throw createError({ statusCode: 400, statusMessage: 'Aplikasi ini tidak punya domain' })
  if (app.domains.some((d) => hostOf(d) === hostOf(settings.coolifyPublicUrl))) throw createError({ statusCode: 400, statusMessage: 'Ini domain OCN sendiri, tidak bisa diuji' })
  const testUntil = new Date(Date.now() + TEST_MINUTES * 60_000)
  await db.update(schema.coolifyServers).set({ testDomains: app.domains, testUntil }).where(eq(schema.coolifyServers.id, server.id))
  await logAudit(event, { action: 'update', entity: 'settings', entityId: server.id, summary: `Uji pembelokan "${app.name}" di server "${server.name}" · ${TEST_MINUTES} menit` })
  return { domain: app.domains[0], testUntil }
})
