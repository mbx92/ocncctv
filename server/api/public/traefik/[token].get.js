import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { getSettings } from '../../../utils/settings.js'
import { graceEntries } from '../../../utils/subscriptionService.js'
import { hashToken, serveTraefikConfig } from '../../../utils/traefikServers.js'

// Dibaca Traefik di server klien (HTTP provider): domain mana yang dibelokkan ke halaman pemberitahuan.
export default defineEventHandler(async (event) => {
  setResponseHeader(event, 'Cache-Control', 'no-store')
  const db = useDb()
  const [server] = await db.select().from(schema.coolifyServers).where(eq(schema.coolifyServers.tokenHash, hashToken(getRouterParam(event, 'token'))))
  if (!server) throw createError({ statusCode: 404, statusMessage: 'Tidak ditemukan' })
  const settings = await getSettings()
  const secret = useRuntimeConfig().sessionSecret
  // Masa tenggang hanya pelengkap: kalau gagal dihitung, daftar blokir tetap harus terkirim.
  const grace = await graceEntries(db, server.id, settings, secret).catch((e) => {
    console.error('[OCN] Halaman masa tenggang gagal dihitung:', e.message || e)
    return []
  })
  return serveTraefikConfig(db, server, settings, { secret, grace })
})
