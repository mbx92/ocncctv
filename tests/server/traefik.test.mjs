import { test } from 'node:test'
import assert from 'node:assert/strict'
import { buildTraefikConfig, explainRedirect, parseAppDomains, parseDomain, traefikCommandLine } from '../../utils/traefikRoutes.js'
import { appIdFromSite, siteToken } from '../../server/utils/traefikServers.js'
import { graceDays, normalizeNotice, renderGrace, renderNotice } from '../../utils/suspendedNotice.js'

test('parseDomain menolak nilai yang bisa merusak aturan Traefik', () => {
  assert.deepEqual(parseDomain('https://A.com/api/'), { scheme: 'https', host: 'a.com', path: '/api' })
  assert.deepEqual(parseDomain('https://a.com:3000'), { scheme: 'https', host: 'a.com', path: '' })
  for (const bad of ['a.com', 'ftp://a.com', 'https://a.com/`)||Host(`b.com', 'https://*.a.com', '', null]) assert.equal(parseDomain(bad), null, String(bad))
})

test('parseAppDomains: fqdn dan docker compose, tanpa ganda', () => {
  assert.deepEqual(parseAppDomains({ fqdn: 'https://a.com, https://www.a.com,https://a.com' }), ['https://a.com', 'https://www.a.com'])
  assert.deepEqual(parseAppDomains({ fqdn: null, docker_compose_domains: '{"web":{"domain":"https://w.com"},"db":{}}' }), ['https://w.com'])
  assert.deepEqual(parseAppDomains({ docker_compose_domains: 'rusak' }), [])
})

test('buildTraefikConfig: rute http & https, path, resolver kosong', () => {
  assert.deepEqual(buildTraefikConfig({ entries: [], publicUrl: 'https://o.id' }), {})
  const c = buildTraefikConfig({ entries: [{ key: 3, domains: ['https://a.com/api', 'http://b.com'] }], publicUrl: 'https://o.id' }).http
  assert.deepEqual(Object.keys(c.routers), ['ocn-3-0-http', 'ocn-3-0-https', 'ocn-3-1-http'])
  assert.equal(c.routers['ocn-3-0-https'].rule, 'Host(`a.com`) && PathPrefix(`/api`)')
  assert.deepEqual(c.routers['ocn-3-0-https'].tls, { certResolver: 'letsencrypt' })
  assert.deepEqual(buildTraefikConfig({ entries: [{ key: 1, domains: ['https://a.com'] }], publicUrl: 'x', certResolver: '' }).http.routers['ocn-1-0-https'].tls, {})
  assert.match(traefikCommandLine('https://o.id', 't'), /providers\.http\.endpoint=https:\/\/o\.id\/api\/public\/traefik\/t'$/)
})

test('halaman pemberitahuan: bawaan & escape HTML', () => {
  const n = normalizeNotice(null, { provider: 'OCN', wa: '0812 3456 7890' })
  assert.equal(n.provider, 'OCN')
  assert.match(renderNotice(n), /wa\.me\/6281234567890/)
  const x = renderNotice(normalizeNotice({ title: '<script>1</script>', wa: '' }, { wa: '0812 3456 7890' }))
  assert.ok(!x.includes('<script>') && !x.includes('wa.me'))
})

test('explainRedirect membedakan pengalihan OCN dan aplikasi', () => {
  const base = { url: 'https://kasir.id', publicUrl: 'http://ocn.id', status: 302 }
  const o = explainRedirect({ ...base, location: 'https://ocn.id/api/public/suspended' })
  assert.equal(o.reason, 'ocn'); assert.match(o.detail, /menjadi https:\/\/ocn\.id$/)
  const a = explainRedirect({ ...base, location: '/login?token=x' })
  assert.equal(a.reason, 'app'); assert.match(a.detail, /https:\/\/kasir\.id\/login,/); assert.ok(!a.detail.includes('token'))
  assert.match(explainRedirect({ ...base, location: '/login', cloudflare: true }).detail, /Tunnel/)
})

test('masa tenggang: hanya pembukaan halaman di browser tanpa cookie hari ini', () => {
  const c = buildTraefikConfig({ entries: [{ key: 'g3', domains: ['http://a.com'], path: '/api/public/grace/3-x', graceDay: '2026-12-26' }, { key: 4, domains: ['http://b.com'] }], publicUrl: 'https://o.id' }).http
  const r = c.routers['ocn-g3-0-http']
  for (const part of ['Host(`a.com`)', 'Method(`GET`)', 'Sec-Fetch-Dest', 'ocn_jeda=2026-12-26(;|$)']) assert.ok(r.rule.includes(part), part)
  assert.equal(c.routers['ocn-4-0-http'].rule, 'Host(`b.com`)')
  assert.equal(c.middlewares['ocn-page-g3'].replacePathRegex.replacement, '/api/public/grace/3-x')
  assert.equal(c.middlewares['ocn-page-4'].replacePathRegex.replacement, '/api/public/suspended')
  assert.deepEqual(r.middlewares, ['ocn-page-g3', 'ocn-headers'])
})

test('batang masa tenggang & kalimat sisa hari', () => {
  const at = (today, over) => ({ today, suspendOn: '2026-12-29', suspendDays: 7, site: 'a.com', ...over })
  assert.deepEqual([graceDays(at('2026-12-26')).left, graceDays(at('2026-12-26')).days.length, graceDays(at('2026-12-26')).days[0]], [3, 7, '2026-12-22'])
  assert.equal(graceDays(at('2026-12-26', { suspendDays: 60 })).days.length, 14)
  const n = normalizeNotice({ provider: 'A & <b>', wa: '0812 3456 7890' })
  const h3 = renderGrace(n, at('2026-12-26'))
  assert.match(h3, /dijeda dalam 3 hari/); assert.match(h3, /sampai Senin, 28 Desember 2026/); assert.match(h3, /Dijeda Selasa, 29 Desember 2026/)
  assert.equal(h3.match(/class="past"/g).length, 4); assert.match(h3, /A &#38; &#60;b&#62;/)
  assert.match(renderGrace(n, at('2026-12-28')), /akan dijeda besok/)
  assert.match(renderGrace(n, at('2026-12-29')), /akan dijeda hari ini/)
  assert.ok(!/invoice|tagihan|\bRp\b/i.test(h3))
})

test('teks bawaan lama diganti yang baru, teks sendiri dipertahankan', () => {
  assert.equal(normalizeNotice({ title: 'Layanan sementara ditangguhkan' }).title, 'Layanan ini sedang dijeda')
  assert.equal(normalizeNotice({ title: 'Punya saya' }).title, 'Punya saya')
  assert.match(renderNotice(normalizeNotice({}), { site: 'a.com', since: '2026-12-29' }), /Dijeda sejak 29 Desember 2026/)
})

test('penanda situs tidak bisa ditebak', () => {
  const t = siteToken(12, 'rahasia')
  assert.equal(appIdFromSite(t, 'rahasia'), 12)
  for (const bad of [t.replace('12-', '13-'), '12-', '12', '', undefined, t + 'a']) assert.equal(appIdFromSite(bad, 'rahasia'), null)
})
