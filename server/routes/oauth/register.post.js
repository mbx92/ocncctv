import { createClientId, redirectUriAllowed } from '../../utils/mcpOAuth.js'

// Pendaftaran client dinamis (RFC 7591). Tanpa database, lihat createClientId.
export default defineEventHandler(async (event) => {
  setHeader(event, 'Cache-Control', 'no-store')
  const body = (await readBody(event).catch(() => null)) || {}
  const redirectUris = body.redirect_uris
  if (!Array.isArray(redirectUris) || !redirectUris.length || redirectUris.length > 5 || !redirectUris.every((u) => typeof u === 'string' && redirectUriAllowed(u))) {
    setResponseStatus(event, 400)
    return { error: 'invalid_redirect_uri', error_description: 'Hanya Claude (claude.ai, claude.com) atau aplikasi lokal (localhost) yang bisa disambungkan.' }
  }
  const name = String(body.client_name || 'Claude').replace(/\s+/g, ' ').trim().slice(0, 60) || 'Claude'
  setResponseStatus(event, 201)
  return {
    client_id: createClientId({ name, redirectUris }, useRuntimeConfig().sessionSecret),
    client_id_issued_at: Math.floor(Date.now() / 1000),
    client_name: name,
    redirect_uris: redirectUris,
    grant_types: ['authorization_code', 'refresh_token'],
    response_types: ['code'],
    token_endpoint_auth_method: 'none'
  }
})
