import { eq } from 'drizzle-orm'
import { useDb, schema } from '../db/index.js'
import { getSettings } from './settings.js'
import { localDateStr } from './dates.js'
import { appIdFromSite, hostOf } from './traefikServers.js'
import { normalizeNotice, renderNotice } from '../../utils/suspendedNotice.js'

export const noticeOf = (s) => normalizeNotice(s.coolifyNotice, { provider: s.invoiceBusinessName, wa: s.invoicePhone })

// Aplikasi & langganan dari penanda di alamat; null bila penandanya tidak sah.
export async function findSite(site) {
  const id = appIdFromSite(site, useRuntimeConfig().sessionSecret)
  if (!id) return null
  const [row] = await useDb().select({ app: schema.subscriptionApps, sub: schema.subscriptions }).from(schema.subscriptionApps)
    .innerJoin(schema.subscriptions, eq(schema.subscriptions.id, schema.subscriptionApps.subscriptionId))
    .where(eq(schema.subscriptionApps.id, id))
  return row ? { ...row, host: hostOf(row.app.domains?.[0]) } : null
}

// Halaman di domain klien yang dijeda (diteruskan Traefik, semua method).
export async function sendSuspended(event, site = null) {
  setResponseStatus(event, 503)
  setResponseHeaders(event, { 'Retry-After': '3600', 'Cache-Control': 'no-store', 'X-Ocn-Suspended': '1', 'X-Robots-Tag': 'noindex' })
  // Traefik menaruh alamat asli di X-Replaced-Path.
  const path = getRequestHeader(event, 'x-replaced-path') || ''
  const accept = getRequestHeader(event, 'accept') || ''
  if (path.startsWith('/api/') || (accept.includes('json') && !accept.includes('html'))) return { error: 'suspended' }
  const [settings, row] = await Promise.all([getSettings(), site ? findSite(site) : null])
  setResponseHeader(event, 'Content-Type', 'text/html; charset=utf-8')
  return renderNotice(noticeOf(settings), { site: row?.host, since: row?.sub.suspendedAt ? localDateStr(row.sub.suspendedAt) : null })
}
