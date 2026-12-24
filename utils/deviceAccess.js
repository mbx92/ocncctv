// Aturan akses perangkat yang dipakai server dan halaman.
export const ACCESS_KINDS = ['recorder', 'camera', 'wifi', 'app', 'server', 'technician', 'other']
export const accessKindLabel = {
  recorder: 'NVR atau DVR',
  camera: 'Kamera IP',
  wifi: 'WiFi atau router',
  app: 'Aplikasi',
  server: 'Server',
  technician: 'Akun teknisi',
  other: 'Lainnya'
}
export const UNLOCK_REASONS = ['Servis di lokasi', 'Bantuan jarak jauh', 'Pelanggan minta ulang', 'Pemeriksaan data']

export const DEFAULT_STATEMENTS = [
  'Saya sudah menerima akses di atas.',
  'Menyimpan dan menjaga kerahasiaannya menjadi tanggung jawab saya.',
  'OCN boleh menyimpan salinan untuk perawatan.',
  'Reset perangkat karena password hilang atau diubah dapat dikenai biaya kunjungan.'
]
const NO_COPY = 'OCN tidak menyimpan password ini, jadi tidak bisa mengirimnya ulang.'
const COPY_LINE = /menyimpan salinan/i

/** Pernyataan yang disetujui pelanggan; kalimat soal salinan menyesuaikan pilihan. */
export function handoverStatements(text, keepCopy = true) {
  const typed = String(text || '').split('\n').map((l) => l.trim()).filter(Boolean)
  const lines = typed.length ? typed : DEFAULT_STATEMENTS
  if (keepCopy) return lines
  return lines.some((l) => COPY_LINE.test(l)) ? lines.map((l) => (COPY_LINE.test(l) ? NO_COPY : l)) : [...lines, NO_COPY]
}

/** "192.168.1.64, user admin" */
export function accessPlace(a) {
  const address = [a.address, a.port].filter(Boolean).join(':')
  return [address, a.username && (address || a.kind !== 'app' ? `user ${a.username}` : a.username)].filter(Boolean).join(', ')
}

const COMMON = /^(admin|administrator|root|user|guest|password|passw0rd|pass|qwerty|supervisor|support|default|ubnt|mikrotik|hikvision|dahua|cctv|ocn)?[\W_]*(\d{0,4}|12345\d*|123123|666666|888888|111111|000000)$/i
/** Password bawaan pabrik atau yang terlalu mudah ditebak. */
export function isWeakPassword(value) {
  const v = String(value || '')
  return v.length > 0 && (v.length < 8 || COMMON.test(v) || /^(.)\1+$/.test(v))
}

const SETS = ['ABCDEFGHJKLMNPQRSTUVWXYZ', 'abcdefghijkmnpqrstuvwxyz', '23456789', '#@!%']
/** 12 karakter tanpa huruf yang mirip, memuat huruf besar, kecil, angka, dan tanda. */
export function randomPassword(length = 12) {
  const pick = (max) => {
    // Buang sisa bagi supaya setiap karakter sama peluangnya.
    const limit = 256 - (256 % max)
    const buf = new Uint8Array(1)
    do globalThis.crypto.getRandomValues(buf)
    while (buf[0] >= limit)
    return buf[0] % max
  }
  const all = SETS.join('')
  const out = SETS.map((s) => s[pick(s.length)])
  while (out.length < length) out.push(all[pick(all.length)])
  for (let i = out.length - 1; i > 0; i--) {
    const j = pick(i + 1)
    ;[out[i], out[j]] = [out[j], out[i]]
  }
  return out.join('')
}

export const handoverStatusLabel = { pending: 'Belum diserahkan', waiting: 'Menunggu', accepted: 'Diterima', none: 'Belum ada akses' }
export const handoverStatusClass = {
  pending: 'bg-red-100 text-red-600',
  waiting: 'bg-amber-100 text-amber-700',
  accepted: 'bg-green-100 text-green-700',
  none: 'bg-ink-200 text-ink-600'
}

/**
 * Keadaan serah terima satu proyek.
 * accesses: [{ id, handover, changedAt }], handovers: baris project_handovers.
 */
export function handoverState(accesses, handovers, now = new Date()) {
  const due = (accesses || []).filter((a) => a.handover)
  const time = (v) => (v ? new Date(v).getTime() : 0)
  const rows = [...(handovers || [])].sort((a, b) => b.id - a.id)
  const signed = rows.filter((h) => h.signedAt).sort((a, b) => time(b.signedAt) - time(a.signedAt))
  // Setiap akses harus ada di tanda terima yang ditandatangani setelah perubahan terakhirnya.
  const missing = due.filter((a) => !signed.some((h) => time(h.signedAt) >= time(a.changedAt) && h.items.some((i) => i.accessId === a.id)))
  const open = rows.find((h) => !h.signedAt && h.tokenHash)
  const latest = signed[0] || null
  if (!due.length) return { status: latest ? 'accepted' : 'none', latest, open: null, reason: '' }
  if (!missing.length) return { status: 'accepted', latest, open: null, reason: '' }
  if (open) {
    if (open.codeAttempts >= MAX_CODE_ATTEMPTS) return { status: 'pending', latest, open, reason: 'locked' }
    if (time(open.linkExpiresAt) <= now.getTime()) return { status: 'pending', latest, open, reason: 'expired' }
    return { status: 'waiting', latest, open, reason: '' }
  }
  return { status: 'pending', latest, open: null, reason: latest ? 'changed' : '' }
}

export const MAX_CODE_ATTEMPTS = 5

// Tanda tangan: jalur garis pada bidang 320 x 120, hanya perintah M dan L dengan angka.
const SIGNATURE = /^(?:[ML]\d{1,3}(?:\.\d)? \d{1,3}(?:\.\d)?)+$/
export function cleanSignature(value) {
  const path = String(value || '').trim()
  if (path.length < 20 || path.length > 20000 || !SIGNATURE.test(path)) return null
  const points = [...path.matchAll(/[ML](\S+?) ([\d.]+)/g)]
  if (points.length < 6 || points.some((p) => Number(p[1]) > 320 || Number(p[2]) > 120)) return null
  return path
}

/** "0812-xxxx-5521" */
export function maskPhone(phone) {
  const d = String(phone || '').replace(/\D/g, '')
  return d.length < 9 ? '' : `${d.slice(0, 4)}-xxxx-${d.slice(-4)}`
}
