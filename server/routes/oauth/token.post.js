import { resourceMatches } from '../../utils/mcpOAuth.js'
import { exchangeCode, refreshGrant } from '../../utils/mcpGrants.js'
import { mcpBaseUrl } from '../../utils/mcpRequest.js'

export default defineEventHandler(async (event) => {
  setHeader(event, 'Cache-Control', 'no-store')
  const fail = (error) => {
    setResponseStatus(event, 400)
    return { error }
  }
  const body = (await readBody(event).catch(() => null)) || {}
  if (!resourceMatches(body.resource, mcpBaseUrl(event))) return fail('invalid_target')
  const clientId = String(body.client_id || '')
  try {
    if (body.grant_type === 'authorization_code') {
      return await exchangeCode({
        code: String(body.code || ''),
        clientId,
        redirectUri: String(body.redirect_uri || ''),
        verifier: String(body.code_verifier || '')
      })
    }
    if (body.grant_type === 'refresh_token') {
      return await refreshGrant({ refreshToken: String(body.refresh_token || ''), clientId })
    }
    return fail('unsupported_grant_type')
  } catch (e) {
    if (e.oauth) return fail(e.oauth)
    throw e
  }
})
