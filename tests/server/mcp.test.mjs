import test from 'node:test'
import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import {
  createClientId, parseAuthorizeRequest, pkceMatches, publicBaseUrl, readClientId, redirectUriAllowed, redirectUriMatches, resourceMatches
} from '../../server/utils/mcpOAuth.js'
import { cleanForMcp, detailOf, matchesQuery, MCP_CHAR_LIMIT, pageOf } from '../../server/utils/mcpFormat.js'
import { resolveRabLines } from '../../server/utils/mcpRab.js'
import { checkConnections } from '../../server/utils/mcpConnections.js'

const CLAUDE = 'https://claude.ai/api/mcp/auth_callback'

test('redirect hanya ke Claude atau aplikasi lokal', () => {
  for (const ok of [CLAUDE, 'https://claude.com/api/mcp/auth_callback', 'http://localhost:51234/callback', 'http://127.0.0.1/cb']) assert.ok(redirectUriAllowed(ok), ok)
  for (const bad of ['https://claude.ai.evil.com/api/mcp/auth_callback', 'https://claude.ai/lain', 'http://claude.ai/api/mcp/auth_callback', 'https://claude.ai:8443/api/mcp/auth_callback', 'https://x@claude.ai/api/mcp/auth_callback', 'https://evil.com/cb', 'javascript:alert(1)', 'http://localhost.evil.com/cb', '']) assert.ok(!redirectUriAllowed(bad), bad)
  assert.ok(redirectUriMatches(['http://localhost:1/callback'], 'http://localhost:2/callback'))
  assert.ok(!redirectUriMatches(['http://localhost:1/callback'], 'http://localhost:2/lain'))
  assert.ok(!redirectUriMatches(['http://localhost:1/callback'], CLAUDE))
})

test('client_id tidak bisa dipalsukan', () => {
  const id = createClientId({ name: 'Claude', redirectUris: [CLAUDE] }, 's')
  assert.deepEqual(readClientId(id, 's'), { name: 'Claude', redirectUris: [CLAUDE] })
  assert.equal(readClientId(id, 'lain'), null)
  const forged = Buffer.from(JSON.stringify({ n: 'x', r: ['https://evil.com'] })).toString('base64url')
  assert.equal(readClientId(`${forged}.${id.split('.')[1]}`, 's'), null)
  assert.equal(readClientId('', 's'), null)
})

test('PKCE, resource, dan alamat publik', () => {
  const v = 'a'.repeat(43)
  const challenge = createHash('sha256').update(v).digest('base64url')
  assert.ok(pkceMatches(v, challenge))
  assert.ok(!pkceMatches('b'.repeat(43), challenge))
  assert.ok(!pkceMatches('', challenge))
  assert.ok(resourceMatches('https://ocn.test/mcp', 'https://ocn.test'))
  assert.ok(!resourceMatches('https://evil.test/mcp', 'https://ocn.test'))
  assert.equal(publicBaseUrl({ host: 'ocn.test.com', proto: 'http' }), 'https://ocn.test.com')
  assert.equal(publicBaseUrl({ host: 'localhost:3000', proto: 'http' }), 'http://localhost:3000')
  assert.equal(publicBaseUrl({ host: '192.168.1.5:3018', proto: 'http' }), 'http://192.168.1.5:3018')
})

test('permintaan izin tanpa PKCE ditolak, client palsu tidak di-redirect', () => {
  const opts = { secret: 's', baseUrl: 'https://ocn.test' }
  const q = { client_id: createClientId({ name: 'Claude', redirectUris: [CLAUDE] }, 's'), redirect_uri: CLAUDE, response_type: 'code', code_challenge: 'a'.repeat(43), code_challenge_method: 'S256' }
  assert.equal(parseAuthorizeRequest(q, opts).error, undefined)
  assert.equal(parseAuthorizeRequest({ ...q, code_challenge_method: 'plain' }, opts).error, 'invalid_request')
  assert.equal(parseAuthorizeRequest({ ...q, resource: 'https://evil.test/mcp' }, opts).error, 'invalid_target')
  assert.equal(parseAuthorizeRequest({ ...q, client_id: 'x.y' }, opts).client, null)
  assert.equal(parseAuthorizeRequest({ ...q, redirect_uri: 'http://localhost/x' }, opts).client, null)
})

test('format: rahasia dibuang, halaman tidak melewati batas dan bisa dilanjutkan', () => {
  assert.deepEqual(cleanForMcp({ a: 1, b: null, shareToken: 'x', nested: [{ imageKey: 'k', c: 0 }] }), { a: 1, nested: [{ c: 0 }] })
  const rows = Array.from({ length: 90 }, (_, i) => ({ i, teks: 'x'.repeat(900) }))
  const seen = []
  let offset = 0
  while (offset !== undefined) {
    const page = pageOf(rows, { limit: 50, offset })
    assert.ok(JSON.stringify(page).length <= MCP_CHAR_LIMIT)
    seen.push(...page.data.map((r) => r.i))
    offset = page.offset_berikutnya
  }
  assert.deepEqual(seen, rows.map((r) => r.i))
  assert.ok(JSON.stringify(detailOf({ rows })).length <= MCP_CHAR_LIMIT)
  assert.ok(matchesQuery({ n: 'Kamera Dome 2MP' }, 'dome kamera', ['n']))
  assert.ok(!matchesQuery({ n: 'Kamera Dome' }, 'bullet', ['n']))
})

test('baris RAB: harga dari katalog, kabel per meter, jasa dari daftar', () => {
  const settings = { defaultMarginPercent: 50, salePriceRounding: 0 }
  const lookup = {
    catalog: new Map([[1, { id: 1, name: 'Kamera', code: 'K1', unit: 'pcs', supplierPrice: 100000 }], [2, { id: 2, name: 'Kabel LAN roll', code: 'C1', unit: 'roll', contentQty: 305, supplierPrice: 610000 }]]),
    services: new Map([[5, { id: 5, name: 'Pasang', unit: 'titik', salePrice: 75000 }]]),
    stock: new Map()
  }
  const [cam, cable, svc] = resolveRabLines([{ katalog_id: 1, qty: 2 }, { katalog_id: 2, qty: 50 }, { jasa_id: 5, qty: 2 }], lookup, settings)
  assert.deepEqual([cam.costPrice, cam.salePrice, cam.unit], [100000, 200000, 'pcs'])
  assert.deepEqual([cable.costPrice, cable.salePrice, cable.unit], [2000, 4000, 'meter'])
  assert.deepEqual([svc.lineType, svc.salePrice, svc.name], ['service', 75000, 'Pasang'])
  assert.throws(() => resolveRabLines([{ katalog_id: 2, qty: 1, satuan: 'roll' }], lookup, settings), /per meter/)
  assert.throws(() => resolveRabLines([{ katalog_id: 9, qty: 1 }], lookup, settings), /tidak ditemukan/)
})

test('periksa koneksi: satu gagal tidak menggagalkan yang lain', async () => {
  const api = async (path) => {
    if (path === '/api/coolify/settings') return { configured: true, baseUrl: 'https://c.test' }
    if (path === '/api/coolify/test') return { ok: false, error: 'Token Coolify ditolak (401)' }
    if (path === '/api/coolify/servers') throw Object.assign(new Error('Aksi ini khusus admin'), { status: 403 })
    if (path === '/api/system/minio-status') return new Promise(() => {})
    if (path === '/api/catalog') return { lastSyncedAt: '2026-01-01T00:00:00Z', supplierName: 'S' }
    if (path === '/api/settings') return {}
    throw Object.assign(new Error('Isi URL ERP dan API key.'), { status: 400 })
  }
  const rows = await checkConnections(api, ['coolify', 'traefik', 'minio', 'erp', 'katalog'], 30)
  assert.deepEqual(rows.map((r) => r.status), ['gagal', 'tanpa_izin', 'gagal', 'belum_diatur', 'ok'])
  assert.match(rows[0].keterangan, /401/)
})
