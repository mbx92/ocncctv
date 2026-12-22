import { useDb } from '../../../../db/index.js'
import { requireAdmin } from '../../../../utils/rbac.js'
import { idParam } from '../../../../utils/systemProjects.js'
import { getSettings } from '../../../../utils/settings.js'
import { openSecret } from '../../../../utils/secretBox.js'
import { getServerOr404 } from '../../../../utils/traefikServers.js'
import { traefikCommandLine } from '../../../../../utils/traefikRoutes.js'

// Baris konfigurasi lengkap untuk disalin ke proxy Coolify.
export default defineEventHandler(async (event) => {
  requireAdmin(event)
  setResponseHeader(event, 'Cache-Control', 'no-store')
  const server = await getServerOr404(useDb(), idParam(event))
  const token = openSecret(server.tokenEnc, useRuntimeConfig().sessionSecret)
  if (!token) throw createError({ statusCode: 409, statusMessage: 'URL rahasia tidak terbaca. Buat yang baru.' })
  const { coolifyPublicUrl } = await getSettings()
  if (!coolifyPublicUrl) throw createError({ statusCode: 400, statusMessage: 'Isi dan simpan alamat publik OCN dulu' })
  return { line: traefikCommandLine(coolifyPublicUrl, token) }
})
