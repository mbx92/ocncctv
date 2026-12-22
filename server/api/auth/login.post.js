import { createSessionToken, SESSION_COOKIE, SESSION_MAX_AGE } from '../../utils/session.js'
import { authenticateUser } from '../../utils/login.js'

export default defineEventHandler(async (event) => {
  const user = await authenticateUser(event, await readBody(event))

  const forwardedProto = getHeader(event, 'x-forwarded-proto')
  const secure = forwardedProto === 'https' || process.env.NODE_ENV === 'production'
  setCookie(event, SESSION_COOKIE, createSessionToken(useRuntimeConfig().sessionSecret, user), {
    httpOnly: true,
    sameSite: 'lax',
    path: '/',
    maxAge: SESSION_MAX_AGE,
    secure
  })
  return { ok: true, user: { id: user.id, username: user.username, role: user.role, technicianId: user.technicianId || null } }
})
