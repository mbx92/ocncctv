import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { logAudit } from '../../utils/audit.js'
import { authenticateUser } from '../../utils/login.js'
import { createGrantCode, roleCanConnect } from '../../utils/mcpGrants.js'
import { parseAuthorizeRequest, redirectWith } from '../../utils/mcpOAuth.js'
import { renderConsentPage, renderConsentError } from '../../utils/mcpConsentPage.js'
import { mcpBaseUrl } from '../../utils/mcpRequest.js'
import { SESSION_COOKIE, verifySessionToken } from '../../utils/session.js'

async function sessionUser(event, secret) {
  const auth = verifySessionToken(getCookie(event, SESSION_COOKIE), secret)
  if (!auth) return null
  const [user] = await useDb().select().from(schema.users).where(eq(schema.users.id, auth.id))
  return user && roleCanConnect(user.role) ? user : null
}

// Halaman izin: user login dengan akun OCN lalu memilih hak akses untuk Claude.
export default defineEventHandler(async (event) => {
  const method = getMethod(event)
  if (method !== 'GET' && method !== 'POST') throw createError({ statusCode: 405, statusMessage: 'Metode tidak didukung' })

  setHeaders(event, {
    'Content-Type': 'text/html; charset=utf-8',
    'Cache-Control': 'no-store',
    'X-Frame-Options': 'DENY',
    'Referrer-Policy': 'same-origin',
    'Content-Security-Policy': "default-src 'none'; style-src 'unsafe-inline'; img-src 'self'; base-uri 'none'; frame-ancestors 'none'"
  })

  const baseUrl = mcpBaseUrl(event)
  const secret = useRuntimeConfig().sessionSecret
  const body = method === 'POST' ? (await readBody(event)) || {} : null
  const req = parseAuthorizeRequest(body || getQuery(event), { secret, baseUrl })
  if (!req.client) {
    setResponseStatus(event, 400)
    return renderConsentError(req.message)
  }
  const back = (params) => sendRedirect(event, redirectWith(req.redirectUri, { ...params, state: req.params.state, iss: baseUrl }), 303)
  if (req.error) return back({ error: req.error })

  const current = await sessionUser(event, secret)
  if (!body) return renderConsentPage({ req, user: getQuery(event).switch ? null : current })

  // Formulir hanya boleh dikirim dari halaman ini sendiri.
  const origin = getHeader(event, 'origin')
  if (origin && (!URL.canParse(origin) || new URL(origin).host !== new URL(baseUrl).host)) {
    setResponseStatus(event, 403)
    return renderConsentError('Permintaan ditolak karena berasal dari situs lain.')
  }
  if (body.decision !== 'allow') return back({ error: 'access_denied' })

  const canWrite = body.access === 'write'
  let user = null
  if (body.use_session) {
    user = current
    if (!user) return renderConsentPage({ req, user: null, canWrite, error: 'Sesi berakhir. Masuk lagi.' })
  } else {
    try {
      user = await authenticateUser(event, body)
    } catch (e) {
      if (!e.statusCode || e.statusCode >= 500) throw e
      setResponseStatus(event, e.statusCode)
      return renderConsentPage({ req, user: null, canWrite, username: body.username, error: e.statusMessage })
    }
    if (!roleCanConnect(user.role)) {
      setResponseStatus(event, 403)
      return renderConsentPage({ req, user: null, canWrite, error: 'Akun teknisi belum bisa disambungkan ke Claude.' })
    }
  }

  const code = await createGrantCode({
    userId: user.id,
    client: req.client,
    clientId: req.params.client_id,
    redirectUri: req.redirectUri,
    codeChallenge: req.params.code_challenge,
    canWrite
  })
  event.context.auth = { id: user.id, role: user.role }
  await logAudit(event, {
    action: 'create',
    entity: 'mcp_grant',
    summary: `Izinkan ${req.client.name} mengakses OCN (${canWrite ? 'baca & catat' : 'baca saja'})`
  })
  return back({ code })
})
