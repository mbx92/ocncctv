import { useDb, schema } from '../../../db/index.js'
import { requireAdmin } from '../../../utils/rbac.js'
import { logAudit } from '../../../utils/audit.js'
import { getSettings } from '../../../utils/settings.js'
import { clientOrThrow } from '../../../utils/subscriptionService.js'
import { attachApps, newServerToken } from '../../../utils/traefikServers.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const uuid = String((await readBody(event))?.uuid || '')
  const settings = await getSettings()
  if (!settings.coolifyPublicUrl) throw createError({ statusCode: 400, statusMessage: 'Isi dan simpan alamat publik OCN dulu' })
  const client = clientOrThrow(settings)
  let found
  try {
    found = (await client.listServers()).find((s) => s.uuid === uuid)
  } catch (e) {
    throw createError({ statusCode: 502, statusMessage: 'Coolify gagal', data: { message: e.message } })
  }
  if (!found) throw createError({ statusCode: 400, statusMessage: 'Pilih server' })
  const db = useDb()
  const [row] = await db.insert(schema.coolifyServers).values({ uuid, name: found.name, ...newServerToken(useRuntimeConfig().sessionSecret) }).onConflictDoNothing().returning()
  if (!row) throw createError({ statusCode: 409, statusMessage: 'Server ini sudah ditambahkan' })
  await attachApps(db, client, row).catch((e) => console.error('[OCN] Baca aplikasi server gagal:', e.message))
  await logAudit(event, { action: 'create', entity: 'settings', entityId: row.id, summary: `Tambah server Traefik "${row.name}"` })
  return { id: row.id, name: row.name }
})
