import { createHash, createHmac, randomBytes, randomInt } from 'node:crypto'
import { timingSafeEquals } from './session.js'

// Aturan murni serah terima akses (tanpa DB), diuji di tests/server/deviceAccess.test.mjs.

// "STA-2612-004", urut per bulan.
export const handoverPrefix = (ymd) => `STA-${String(ymd).slice(2, 4)}${String(ymd).slice(5, 7)}-`
export function nextHandoverNumber(existing, ymd) {
  const prefix = handoverPrefix(ymd)
  const max = (existing || []).reduce((m, n) => (String(n || '').startsWith(prefix) ? Math.max(m, Number(String(n).slice(prefix.length)) || 0) : m), 0)
  return `${prefix}${String(max + 1).padStart(3, '0')}`
}

export const tokenHash = (token) => createHash('sha256').update(String(token || '')).digest('hex')
// Kode hanya 6 angka, jadi hash-nya memakai kunci server supaya tidak bisa ditebak dari cadangan database.
export const codeHash = (code, hash, secret) =>
  createHmac('sha256', `ocn-kode-akses:${secret}`).update(`${hash}:${String(code || '').replace(/\D/g, '')}`).digest('hex')

export function newLink(secret, days) {
  const token = randomBytes(16).toString('base64url')
  const code = String(randomInt(0, 1_000_000)).padStart(6, '0')
  const hash = tokenHash(token)
  return {
    token,
    code,
    row: { tokenHash: hash, codeHash: codeHash(code, hash, secret), codeAttempts: 0, linkExpiresAt: new Date(Date.now() + days * 86_400_000), sentAt: new Date() }
  }
}

const mac = (purpose, body, secret) => createHmac('sha256', `ocn-izin:${purpose}:${secret}`).update(body).digest('base64url')

/** Izin sementara dalam cookie bertanda tangan; purpose memisahkan pemakaiannya. */
export function signGrant(purpose, parts, seconds, secret) {
  const body = Buffer.from(JSON.stringify({ p: parts, e: Date.now() + seconds * 1000 })).toString('base64url')
  return `${body}.${mac(purpose, body, secret)}`
}

export function openGrant(purpose, token, secret) {
  const [body, sig, extra] = String(token || '').split('.')
  if (!body || !sig || extra !== undefined || !timingSafeEquals(sig, mac(purpose, body, secret))) return null
  const { p, e } = JSON.parse(Buffer.from(body, 'base64url').toString('utf8'))
  return e > Date.now() ? { parts: p, expiresAt: e } : null
}
