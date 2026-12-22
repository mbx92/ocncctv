import { createHash, createHmac, randomBytes } from 'node:crypto'
import { timingSafeEquals } from './session.js'

// Aturan OAuth untuk sambungan Claude (tanpa akses database, supaya mudah dites).
export const MCP_SCOPE_READ = 'ocn:read'
export const MCP_SCOPE_WRITE = 'ocn:write'
export const MCP_SCOPES = [MCP_SCOPE_READ, MCP_SCOPE_WRITE]

export const grantScopes = (canWrite) => (canWrite ? MCP_SCOPES : [MCP_SCOPE_READ])
export const hashSecret = (value) => createHash('sha256').update(String(value)).digest('hex')
export const newSecret = () => randomBytes(32).toString('base64url')

const LOOPBACK = new Set(['localhost', '127.0.0.1', '[::1]'])
const CLAUDE_HOSTS = new Set(['claude.ai', 'claude.com'])

function parseUrl(value) {
  try {
    return new URL(String(value))
  } catch {
    return null
  }
}

// Pendaftaran client terbuka untuk umum, jadi tujuan kode dibatasi ke Claude sendiri
// (claude.ai / claude.com) dan aplikasi di komputer user (Claude Code, MCP Inspector).
export function redirectUriAllowed(value) {
  const url = parseUrl(value)
  if (!url || url.username || url.password || url.hash || String(value).length > 500) return false
  if (LOOPBACK.has(url.hostname)) return url.protocol === 'http:'
  return url.protocol === 'https:' && CLAUDE_HOSTS.has(url.host) && url.pathname === '/api/mcp/auth_callback'
}

// Port aplikasi lokal boleh berbeda dari saat mendaftar (RFC 8252 §7.3).
export function redirectUriMatches(registered, requested) {
  if (!redirectUriAllowed(requested)) return false
  const want = parseUrl(requested)
  return registered.some((item) => {
    if (item === requested) return true
    const have = parseUrl(item)
    return (
      !!have &&
      LOOPBACK.has(have.hostname) &&
      have.hostname === want.hostname &&
      have.pathname === want.pathname &&
      have.search === want.search
    )
  })
}

const signClient = (payload, secret) =>
  createHmac('sha256', secret).update(`ocn-mcp-client:${payload}`).digest('base64url')

// client_id memuat data pendaftarannya sendiri + tanda tangan, jadi pendaftaran
// tidak menulis apa pun ke database.
export function createClientId({ name, redirectUris }, secret) {
  const payload = Buffer.from(JSON.stringify({ n: name, r: redirectUris })).toString('base64url')
  return `${payload}.${signClient(payload, secret)}`
}

export function readClientId(clientId, secret) {
  const [payload, sig, extra] = String(clientId || '').split('.')
  if (!payload || !sig || extra !== undefined) return null
  if (!timingSafeEquals(sig, signClient(payload, secret))) return null
  try {
    const data = JSON.parse(Buffer.from(payload, 'base64url').toString('utf8'))
    return { name: data.n, redirectUris: data.r }
  } catch {
    return null
  }
}

export function pkceMatches(verifier, challenge) {
  if (!/^[A-Za-z0-9\-._~]{43,128}$/.test(String(verifier || ''))) return false
  return timingSafeEquals(createHash('sha256').update(verifier).digest('base64url'), challenge)
}

// Token OCN hanya boleh diminta untuk server MCP ini. Tanpa cek ini, server lain
// bisa menunjuk OCN sebagai tempat login lalu menerima token OCN milik user.
export function resourceMatches(resource, baseUrl) {
  if (!resource) return true
  const url = parseUrl(resource)
  if (!url || url.search) return false
  return url.host === new URL(baseUrl).host && ['/mcp', ''].includes(url.pathname.replace(/\/+$/, ''))
}

// Alamat publik OCN dari header permintaan. Domain biasa selalu https: Claude
// mewajibkannya, dan proxy di depan kadang meneruskan sebagai http.
export function publicBaseUrl({ host, proto }) {
  const url = parseUrl(`${proto === 'https' ? 'https' : 'http'}://${host}`)
  if (!url) return 'http://localhost'
  const isDomain = /[a-z]/i.test(url.hostname) && url.hostname.includes('.') && !url.hostname.endsWith('.local')
  return isDomain ? `https://${url.host}` : url.origin
}

/** Validasi parameter halaman izin. `client` null = jangan pernah redirect. */
export function parseAuthorizeRequest(query, { secret, baseUrl }) {
  const one = (key) => String((Array.isArray(query[key]) ? query[key][0] : query[key]) || '')
  const client = readClientId(one('client_id'), secret)
  const redirectUri = one('redirect_uri')
  if (!client) {
    return { client: null, error: 'invalid_client', message: 'Aplikasi tidak dikenali. Hapus sambungan di Claude, lalu tambahkan lagi.' }
  }
  if (!redirectUriMatches(client.redirectUris, redirectUri)) {
    return { client: null, error: 'invalid_request', message: 'Alamat kembali aplikasi tidak cocok dengan pendaftarannya.' }
  }
  const req = {
    client,
    redirectUri,
    params: {
      response_type: one('response_type'),
      client_id: one('client_id'),
      redirect_uri: redirectUri,
      code_challenge: one('code_challenge'),
      code_challenge_method: one('code_challenge_method'),
      state: one('state'),
      scope: one('scope'),
      resource: one('resource')
    }
  }
  const p = req.params
  if (p.response_type !== 'code') return { ...req, error: 'unsupported_response_type' }
  if (p.code_challenge_method !== 'S256' || !/^[A-Za-z0-9_-]{43}$/.test(p.code_challenge)) {
    return { ...req, error: 'invalid_request' }
  }
  if (!resourceMatches(p.resource, baseUrl)) return { ...req, error: 'invalid_target' }
  return req
}

export function redirectWith(redirectUri, params) {
  const url = new URL(redirectUri)
  for (const [key, value] of Object.entries(params)) if (value) url.searchParams.set(key, value)
  return url.toString()
}
