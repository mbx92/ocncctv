import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { getSettings } from '../../../utils/settings.js'
import { hashToken, serveTraefikConfig } from '../../../utils/traefikServers.js'

// Dibaca Traefik di server klien (HTTP provider): domain mana yang dibelokkan ke halaman pemberitahuan.
export default defineEventHandler(async (event) => {
  setResponseHeader(event, 'Cache-Control', 'no-store')
  const db = useDb()
  const [server] = await db.select().from(schema.coolifyServers).where(eq(schema.coolifyServers.tokenHash, hashToken(getRouterParam(event, 'token'))))
  if (!server) throw createError({ statusCode: 404, statusMessage: 'Tidak ditemukan' })
  return serveTraefikConfig(db, server, await getSettings())
})
