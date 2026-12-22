// Aturan murni konfigurasi dinamis Traefik (HTTP provider); dites di tests/server/traefik.test.mjs.
// Nama entry point http/https adalah bawaan Coolify.

const PRIORITY = 1_000_000
export const NOTICE_PATH = '/api/public/suspended'
export const GRACE_PATH = '/api/public/grace'
export const GRACE_COOKIE = 'ocn_jeda'

// Masa tenggang hanya mencegat orang yang membuka halaman di browser dan belum melihatnya hari ini.
// API, form, iframe, aplikasi HP, dan mesin pencari tetap langsung ke aplikasi.
const graceRule = (day) => ` && Method(\`GET\`) && Header(\`Sec-Fetch-Dest\`, \`document\`) && !HeaderRegexp(\`User-Agent\`, \`(?i)bot|crawl|spider|slurp\`) && !HeaderRegexp(\`Cookie\`, \`(^|; )${GRACE_COOKIE}=${day}(;|$)\`)`

// "https://a.com/api" → { scheme, host, path }; null bila tidak aman dipakai di aturan Traefik.
export function parseDomain(value) {
  let url
  try { url = new URL(String(value).trim()) } catch { return null }
  if (!['http:', 'https:'].includes(url.protocol)) return null
  if (!/^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$/.test(url.hostname)) return null
  const path = url.pathname.replace(/\/+$/, '')
  if (path && !/^[\w\-./~]+$/.test(path)) return null
  return { scheme: url.protocol.slice(0, -1), host: url.hostname, path }
}

// Alamat aplikasi dari respons Coolify: fqdn (dipisah koma) atau docker_compose_domains (JSON).
export function parseAppDomains(app) {
  const raw = String(app?.fqdn || '').split(',')
  let compose = app?.docker_compose_domains
  if (typeof compose === 'string') {
    try { compose = JSON.parse(compose) } catch { compose = null }
  }
  for (const v of Object.values(compose || {})) raw.push(...String(v?.domain || '').split(','))
  const out = raw.map(parseDomain).filter(Boolean).map((d) => `${d.scheme}://${d.host}${d.path}`)
  return [...new Set(out)]
}

// entries: [{ key, domains, path, graceDay }] → konfigurasi untuk satu server.
// path: halaman OCN yang ditampilkan; graceDay (YYYY-MM-DD): masa tenggang, bukan blokir.
export function buildTraefikConfig({ entries = [], publicUrl, certResolver = 'letsencrypt' }) {
  const routers = {}
  const middlewares = {}
  for (const { key, domains, path = NOTICE_PATH, graceDay } of entries) {
    for (const [i, value] of (domains || []).entries()) {
      const d = parseDomain(value)
      if (!d) continue
      const router = {
        rule: `Host(\`${d.host}\`)${d.path ? ` && PathPrefix(\`${d.path}\`)` : ''}${graceDay ? graceRule(graceDay) : ''}`,
        priority: PRIORITY,
        service: 'ocn-notice',
        middlewares: [`ocn-page-${key}`, 'ocn-headers']
      }
      middlewares[`ocn-page-${key}`] = { replacePathRegex: { regex: '^/.*', replacement: path } }
      routers[`ocn-${key}-${i}-http`] = { ...router, entryPoints: ['http'] }
      if (d.scheme === 'https') routers[`ocn-${key}-${i}-https`] = { ...router, entryPoints: ['https'], tls: certResolver ? { certResolver } : {} }
    }
  }
  if (!Object.keys(routers).length) return {}
  return {
    http: {
      routers,
      middlewares: {
        ...middlewares,
        // Nilai kosong = hapus: login pengunjung tidak ikut terkirim ke OCN, dan Cloudflare bisa menolak CF-Connecting-IP kiriman.
        'ocn-headers': { headers: { customRequestHeaders: { 'CF-Connecting-IP': '', 'CF-Connecting-IPv6': '', 'CF-Ray': '', 'CF-Visitor': '', Cookie: '', Authorization: '' } } }
      },
      services: { 'ocn-notice': { loadBalancer: { passHostHeader: false, servers: [{ url: publicUrl }] } } }
    }
  }
}

export function traefikCommandLine(publicUrl, token) {
  return `- '--providers.http.endpoint=${publicUrl}/api/public/traefik/${token}'`
}

// Jelaskan jawaban pengalihan (3xx) saat memeriksa domain yang seharusnya dibelokkan.
export function explainRedirect({ url, location, publicUrl, status, cloudflare }) {
  let to
  try { to = new URL(location, url) } catch { return { reason: 'unknown', detail: `menjawab ${status}, belum dibelokkan` } }
  const target = `${to.origin}${to.pathname}`
  const ocn = parseDomain(publicUrl)
  if (to.pathname.startsWith(NOTICE_PATH) || (ocn && to.hostname === ocn.host)) {
    return { reason: 'ocn', detail: `sudah dibelokkan, tapi alamat publik OCN mengalihkan lagi ke ${to.origin}. Ganti Alamat publik OCN di Pengaturan menjadi ${to.pathname.startsWith(NOTICE_PATH) ? to.origin : 'alamat akhirnya'}` }
  }
  const hint = cloudflare ? 'Domain ini lewat Cloudflare: bila memakai Tunnel, arahkan ke Traefik (port 80/443), bukan langsung ke port aplikasi' : 'Periksa apakah domain ini dilayani Traefik di server ini'
  return { reason: 'app', detail: `menjawab ${status} ke ${target}, masih dari aplikasinya. ${hint}` }
}
