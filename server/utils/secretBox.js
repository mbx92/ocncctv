import { createCipheriv, createDecipheriv, createHash, randomBytes } from 'node:crypto'

// Enkripsi rahasia yang harus disimpan di database (AES-256-GCM, kunci dari SESSION_SECRET),
// supaya backup SQL tidak memuat token apa adanya.
const keyOf = (secret) => createHash('sha256').update(`ocn-secret-box:${secret}`).digest()

export function sealSecret(plain, secret) {
  const iv = randomBytes(12)
  const c = createCipheriv('aes-256-gcm', keyOf(secret), iv)
  const data = Buffer.concat([c.update(String(plain), 'utf8'), c.final()])
  return Buffer.concat([iv, c.getAuthTag(), data]).toString('base64')
}

// null bila rusak atau SESSION_SECRET sudah berubah.
export function openSecret(sealed, secret) {
  if (!sealed) return null
  try {
    const buf = Buffer.from(sealed, 'base64')
    const d = createDecipheriv('aes-256-gcm', keyOf(secret), buf.subarray(0, 12))
    d.setAuthTag(buf.subarray(12, 28))
    return Buffer.concat([d.update(buf.subarray(28)), d.final()]).toString('utf8')
  } catch {
    return null
  }
}
