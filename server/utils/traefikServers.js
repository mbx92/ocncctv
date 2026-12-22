import { createHash, createHmac, randomBytes, timingSafeEqual } from 'node:crypto'
import { and, asc, eq, gte, inArray, isNull, lte } from 'drizzle-orm'
import { schema } from '../db/index.js'
import { sealSecret } from './secretBox.js'
import { NOTICE_PATH, buildTraefikConfig, explainRedirect, parseDomain } from '../../utils/traefikRoutes.js'

// Server Coolify yang Traefik-nya mengambil daftar domain ditangguhkan dari OCN.
export const DOWN_AFTER_MS = 5 * 60_000
export const TEST_MINUTES = 3
const SAVE_EVERY_MS = 30_000

export const hostOf = (url) => parseDomain(url)?.host || null
export const hashToken = (token) => createHash('sha256').update(String(token)).digest('hex')

// Penanda aplikasi di alamat halaman publik; ditandatangani supaya daftar klien tidak bisa ditebak.
export function siteToken(appId, secret) {
  return `${appId}-${createHmac('sha256', `ocn-site:${secret}`).update(String(appId)).digest('hex').slice(0, 24)}`
}
export function appIdFromSite(site, secret) {
  const id = Number(String(site).split('-')[0])
  if (!Number.isInteger(id) || id < 1) return null
  const a = Buffer.from(String(site))
  const b = Buffer.from(siteToken(id, secret))
  return a.length === b.length && timingSafeEqual(a, b) ? id : null
}

export function newServerToken(secret) {
  const token = randomBytes(24).toString('base64url')
  return { tokenHash: hashToken(token), tokenEnc: sealSecret(token, secret) }
}

export function normalizePublicUrl(raw) {
  const s = String(raw || '').trim()
  if (!s) return ''
  const d = parseDomain(s)
  return d ? new URL(s).origin : null
}

// Traefik bertanya tiap ±5 detik; simpan ke database paling sering tiap 30 detik.
const lastSeen = new Map()

export async function listServers(db) {
  const [rows, apps] = await Promise.all([
    db.select().from(schema.coolifyServers).orderBy(asc(schema.coolifyServers.id)),
    db.select({ serverId: schema.subscriptionApps.serverId, suspendedMode: schema.subscriptionApps.suspendedMode }).from(schema.subscriptionApps)
  ])
  return rows.map((r) => {
    const seen = Math.max(lastSeen.get(r.id) || 0, r.lastFetchAt?.getTime() || 0)
    const ago = Date.now() - seen
    // Baru menyala: beri waktu server bertanya dulu sebelum disebut terputus.
    const booting = process.uptime() * 1000 < DOWN_AFTER_MS
    const mine = apps.filter((a) => a.serverId === r.id)
    return {
      id: r.id,
      uuid: r.uuid,
      name: r.name,
      certResolver: r.certResolver,
      status: !r.lastFetchAt ? 'waiting' : ago < DOWN_AFTER_MS || booting ? 'ok' : 'down',
      secondsAgo: r.lastFetchAt ? Math.max(Math.round(ago / 1000), 0) : null,
      apps: mine.length,
      suspended: mine.filter((a) => a.suspendedMode === 'traefik').length,
      testUntil: r.testUntil && r.testUntil > new Date() ? r.testUntil : null
    }
  })
}

export function forgetServer(id) {
  lastSeen.delete(id)
}

// Dipanggil Traefik. Mengembalikan konfigurasi dan mencatat bahwa perubahan sudah diambil.
export async function serveTraefikConfig(db, server, settings, { secret, grace = [] }) {
  const now = new Date()
  const apps = await db.select().from(schema.subscriptionApps).where(eq(schema.subscriptionApps.serverId, server.id))
  const own = hostOf(settings.coolifyPublicUrl)
  const safe = (domains) => (domains || []).filter((d) => hostOf(d) !== own)
  const entries = apps.filter((a) => a.suspendedMode === 'traefik').map((a) => ({ key: a.id, domains: safe(a.domains), path: `${NOTICE_PATH}/${siteToken(a.id, secret)}` }))
  for (const g of grace) entries.push({ ...g, domains: safe(g.domains) })
  if (server.testUntil && server.testUntil > now) entries.push({ key: 'test', domains: safe(server.testDomains) })
  const config = settings.coolifyPublicUrl ? buildTraefikConfig({ entries, publicUrl: settings.coolifyPublicUrl, certResolver: server.certResolver }) : {}

  lastSeen.set(server.id, now.getTime())
  if (!server.lastFetchAt || now - server.lastFetchAt > SAVE_EVERY_MS) {
    await db.update(schema.coolifyServers).set({ lastFetchAt: now }).where(eq(schema.coolifyServers.id, server.id))
  }
  const pending = apps.filter((a) => a.routeChangedAt && !a.routeAppliedAt && a.routeChangedAt <= now)
  if (pending.length) {
    await db.update(schema.subscriptionApps).set({ routeAppliedAt: now }).where(and(inArray(schema.subscriptionApps.id, pending.map((a) => a.id)), lte(schema.subscriptionApps.routeChangedAt, now)))
    for (const a of pending) {
      await db.update(schema.subscriptionServiceLogs)
        .set({ appliedSeconds: Math.max(Math.round((now - a.routeChangedAt) / 1000), 0) })
        .where(and(
          eq(schema.subscriptionServiceLogs.subscriptionId, a.subscriptionId),
          inArray(schema.subscriptionServiceLogs.action, ['suspend', 'resume']),
          isNull(schema.subscriptionServiceLogs.appliedSeconds),
          gte(schema.subscriptionServiceLogs.createdAt, a.routeChangedAt)
        ))
    }
  }
  return config
}

// Server terpasang yang memuat aplikasi ini; null bila tidak ada atau Coolify tidak menjawab.
export async function findServerId(db, client, appUuid) {
  const servers = await db.select().from(schema.coolifyServers)
  for (const s of servers) {
    const found = await client.serverResources(s.uuid).catch(() => null)
    if (found?.has(appUuid)) return s.id
  }
  return null
}

// Server baru dipasang: hubungkan aplikasi langganan yang sudah ada di server itu.
export async function attachApps(db, client, server) {
  const uuids = await client.serverResources(server.uuid)
  if (!uuids.size) return
  await db.update(schema.subscriptionApps).set({ serverId: server.id })
    .where(and(isNull(schema.subscriptionApps.serverId), inArray(schema.subscriptionApps.uuid, [...uuids])))
}

export async function getServerOr404(db, id) {
  const [row] = await db.select().from(schema.coolifyServers).where(eq(schema.coolifyServers.id, id))
  if (!row) throw createError({ statusCode: 404, statusMessage: 'Server tidak ditemukan' })
  return row
}

// Buka domain seperti pengunjung, lalu pastikan yang menjawab halaman pemberitahuan OCN.
export async function checkNotice(domain, publicUrl) {
  if (!domain) return { ok: false, detail: 'tidak punya domain' }
  try {
    const res = await fetch(domain, { redirect: 'manual', headers: { Accept: 'text/html' }, signal: AbortSignal.timeout(8000) })
    await res.body?.cancel()
    const ok = res.status === 503 && res.headers.get('x-ocn-suspended') === '1'
    const location = res.headers.get('location')
    if (!ok && location && res.status >= 300 && res.status < 400) return { ok, ...explainRedirect({ url: domain, location, publicUrl, status: res.status, cloudflare: res.headers.get('server') === 'cloudflare' }) }
    return { ok, detail: ok ? 'halaman pemberitahuan tampil' : `menjawab ${res.status}, belum dibelokkan` }
  } catch (e) {
    const code = e?.cause?.code || e?.name || ''
    if (/CERT|SSL|TLS|SELF_SIGNED|ALTNAME|UNABLE_TO/.test(code)) return { ok: false, detail: `sertifikat HTTPS bermasalah (${code})` }
    return { ok: false, detail: code === 'TimeoutError' ? 'tidak menjawab (timeout)' : 'tidak bisa dibuka dari server OCN' }
  }
}
