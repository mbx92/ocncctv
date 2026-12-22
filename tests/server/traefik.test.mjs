import { test } from 'node:test'
import assert from 'node:assert/strict'
import { buildTraefikConfig, explainRedirect, parseAppDomains, parseDomain, traefikCommandLine } from '../../utils/traefikRoutes.js'
import { normalizeNotice, renderNotice } from '../../utils/suspendedNotice.js'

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
