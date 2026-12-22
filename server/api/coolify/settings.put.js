import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { requireAdmin } from '../../utils/rbac.js'
import { logAudit } from '../../utils/audit.js'
import { getSettings } from '../../utils/settings.js'
import { sealSecret } from '../../utils/secretBox.js'
import { normalizePublicUrl } from '../../utils/traefikServers.js'
import { normalizeCoolifyUrl, presentCoolifySettings } from '../../utils/coolify.js'
import { BLOCK_MODES, normalizeBlockDays } from '../../../utils/serviceBlock.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const body = (await readBody(event)) || {}
  const current = await getSettings()
  const baseUrl = normalizeCoolifyUrl(body.baseUrl)
  if (baseUrl === null) throw createError({ statusCode: 400, statusMessage: 'URL Coolify tidak valid' })
  const days = normalizeBlockDays(body.warnDays, body.suspendDays)
  if (days.error) throw createError({ statusCode: 400, statusMessage: 'Hari tidak valid', data: { message: days.error } })
  const token = String(body.token || '').trim()
  // Token lama tidak boleh ikut terkirim ke alamat baru.
  if (baseUrl && !token && current.coolifyTokenEnc && baseUrl !== current.coolifyBaseUrl) {
    throw createError({ statusCode: 400, statusMessage: 'URL berubah. Isi ulang API token.' })
  }
  const publicUrl = normalizePublicUrl(body.publicUrl)
  if (publicUrl === null) throw createError({ statusCode: 400, statusMessage: 'Alamat publik OCN tidak valid' })
  const patch = {
    coolifyPublicUrl: publicUrl || null,
    coolifyBaseUrl: baseUrl || null,
    coolifyWarnDays: days.warnDays,
    coolifySuspendDays: days.suspendDays,
    coolifyMode: BLOCK_MODES[body.mode] ? body.mode : 'traefik',
    coolifyAutoResume: body.autoResume !== false,
    coolifyDryRun: body.dryRun !== false
  }
  if (token) Object.assign(patch, { coolifyTokenEnc: sealSecret(token, useRuntimeConfig().sessionSecret), coolifyTokenHint: token.slice(-4) })
  if (!baseUrl) Object.assign(patch, { coolifyTokenEnc: null, coolifyTokenHint: null })
  const [row] = await useDb().update(schema.appSettings).set(patch).where(eq(schema.appSettings.id, current.id)).returning()
  await logAudit(event, { action: 'update', entity: 'settings', entityId: current.id, summary: `Ubah integrasi Coolify · H+${days.warnDays}/H+${days.suspendDays}${patch.coolifyDryRun ? ' · mode uji' : ''}` })
  return presentCoolifySettings(row)
})
