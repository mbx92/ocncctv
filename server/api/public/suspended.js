import { getSettings } from '../../utils/settings.js'
import { normalizeNotice, renderNotice } from '../../../utils/suspendedNotice.js'

// Halaman yang dilihat pengunjung domain klien yang ditangguhkan (diteruskan Traefik, semua method).
export default defineEventHandler(async (event) => {
  setResponseStatus(event, 503)
  setResponseHeaders(event, { 'Retry-After': '3600', 'Cache-Control': 'no-store', 'X-Ocn-Suspended': '1', 'X-Robots-Tag': 'noindex' })
  // Traefik menaruh alamat asli di X-Replaced-Path.
  const path = getRequestHeader(event, 'x-replaced-path') || ''
  const accept = getRequestHeader(event, 'accept') || ''
  if (path.startsWith('/api/') || (accept.includes('json') && !accept.includes('html'))) return { error: 'suspended' }
  const s = await getSettings()
  setResponseHeader(event, 'Content-Type', 'text/html; charset=utf-8')
  return renderNotice(normalizeNotice(s.coolifyNotice, { provider: s.invoiceBusinessName, wa: s.invoicePhone }))
})
