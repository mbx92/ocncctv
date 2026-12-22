import { useDb } from '../../../db/index.js'
import { getSettings } from '../../../utils/settings.js'
import { localDateStr } from '../../../utils/dates.js'
import { findSite, noticeOf } from '../../../utils/publicNotice.js'
import { inGrace, loadServiceStates } from '../../../utils/subscriptionService.js'
import { GRACE_COOKIE } from '../../../../utils/traefikRoutes.js'
import { PASS_PAGE, renderGrace } from '../../../../utils/suspendedNotice.js'

// Halaman masa tenggang di domain klien. Cookie-nya membuat Traefik meneruskan kunjungan
// berikutnya hari ini, jadi "Lanjut ke situs" cukup membuka ulang alamat yang sama.
export default defineEventHandler(async (event) => {
  const row = await findSite(getRouterParam(event, 'site'))
  if (!row) throw createError({ statusCode: 404, statusMessage: 'Tidak ditemukan' })
  const today = localDateStr()
  setResponseHeaders(event, { 'Cache-Control': 'no-store', 'X-Robots-Tag': 'noindex', 'Content-Type': 'text/html; charset=utf-8' })
  setCookie(event, GRACE_COOKIE, today, { path: '/', maxAge: 86400, httpOnly: true, sameSite: 'lax' })
  const settings = await getSettings()
  const state = (await loadServiceStates(useDb(), [row.sub], today)).get(row.sub.id)
  if (!inGrace(state, settings)) return PASS_PAGE
  return renderGrace(noticeOf(settings), { site: row.host, today, suspendOn: state.suspendOn, suspendDays: state.config.suspendDays })
})
