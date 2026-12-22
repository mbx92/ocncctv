import { requireAdmin } from '../../utils/rbac.js'
import { getSettings } from '../../utils/settings.js'
import { openSecret } from '../../utils/secretBox.js'
import { createCoolifyClient, normalizeCoolifyUrl } from '../../utils/coolify.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const body = (await readBody(event).catch(() => null)) || {}
  const settings = await getSettings()
  const baseUrl = normalizeCoolifyUrl(body.baseUrl ?? settings.coolifyBaseUrl)
  if (!baseUrl) return { ok: false, error: 'URL Coolify tidak valid' }
  const typed = String(body.token || '').trim()
  if (!typed && settings.coolifyTokenEnc && baseUrl !== settings.coolifyBaseUrl) return { ok: false, error: 'URL berubah. Isi API token untuk mengetes.' }
  const token = typed || openSecret(settings.coolifyTokenEnc, useRuntimeConfig().sessionSecret)
  const started = Date.now()
  try {
    const client = createCoolifyClient({ baseUrl, token })
    const apps = await client.listApplications()
    const latencyMs = Date.now() - started
    const version = await client.version().catch(() => null)
    return { ok: true, version, applications: apps.length, latencyMs }
  } catch (e) {
    return { ok: false, error: e.message }
  }
})
