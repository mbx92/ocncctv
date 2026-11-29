import { verifySessionToken, SESSION_COOKIE } from '../utils/session.js'
import { isTechnician } from '../utils/rbac.js'

function technicianApiAllowed(path, method) {
  if (
    path.startsWith('/api/auth/') ||
    path.startsWith('/api/health') ||
    path.startsWith('/api/cron/') ||
    path.startsWith('/api/public/') ||
    path.startsWith('/api/me/') ||
    path.startsWith('/api/push/')
  ) {
    return true
  }
  if ((path === '/api/settings' || path.startsWith('/api/settings?')) && method === 'GET') return true
  // Pembaruan aplikasi tablet: cek versi & unduh APK.
  if (method === 'GET' && /^\/api\/app-releases\/(latest|\d+\/download)(\?|$)/.test(path)) return true
  return false
}

// Semua endpoint /api/* wajib login, kecuali /api/auth/* (login/logout/me).
// event.context.auth = { id, role } dipakai handler untuk cek RBAC (lihat utils/rbac.js).
export default defineEventHandler((event) => {
  const path = event.path || ''
  if (
    !path.startsWith('/api/') ||
    path.startsWith('/api/auth/') ||
    path.startsWith('/api/health') ||
    path.startsWith('/api/cron/') ||
    path.startsWith('/api/public/')
  ) {
    return
  }

  const config = useRuntimeConfig()
  const token = getCookie(event, SESSION_COOKIE)
  const auth = verifySessionToken(token, config.sessionSecret)
  if (!auth) {
    throw createError({ statusCode: 401, statusMessage: 'Belum login' })
  }
  event.context.auth = auth

  if (isTechnician(event) && !technicianApiAllowed(path, event.method || getMethod(event))) {
    throw createError({ statusCode: 403, statusMessage: 'Aksi ini tidak tersedia untuk teknisi' })
  }
})
