import test from 'node:test'
import assert from 'node:assert/strict'
import { accessPlace, cleanSignature, handoverState, handoverStatements, isWeakPassword, maskPhone, randomPassword } from '../../utils/deviceAccess.js'
import { codeHash, nextHandoverNumber, openGrant, signGrant } from '../../server/utils/handoverRules.js'

const at = (d) => new Date(`2026-12-${d}T10:00:00Z`)
const now = at('20')
const access = (id, changed = '01', handover = true) => ({ id, handover, changedAt: at(changed) })
const signed = (id, day, ids) => ({ id, signedAt: at(day), items: ids.map((accessId) => ({ accessId })), codeAttempts: 0 })
const link = (id, extra = {}) => ({ id, signedAt: null, tokenHash: 'x', codeAttempts: 0, linkExpiresAt: at('25'), items: [], ...extra })

test('status serah terima mengikuti isi dan waktu perubahan akses', () => {
  assert.equal(handoverState([], [], now).status, 'none')
  assert.equal(handoverState([access(1, '01', false)], [], now).status, 'none')
  assert.equal(handoverState([access(1)], [], now).status, 'pending')
  assert.equal(handoverState([access(1)], [link(1)], now).status, 'waiting')
  assert.equal(handoverState([access(1), access(2, '01', false)], [signed(1, '02', [1])], now).status, 'accepted')
  // Akses diubah setelah diterima, atau ditambah belakangan
  assert.equal(handoverState([access(1, '05')], [signed(1, '02', [1])], now).reason, 'changed')
  assert.equal(handoverState([access(1), access(2)], [signed(1, '02', [1])], now).status, 'pending')
  assert.equal(handoverState([access(1), access(2)], [signed(1, '02', [1]), signed(2, '03', [2])], now).status, 'accepted')
})

test('tautan yang habis atau terkunci tidak lagi dihitung menunggu', () => {
  assert.equal(handoverState([access(1)], [link(1, { linkExpiresAt: at('19') })], now).reason, 'expired')
  assert.equal(handoverState([access(1)], [link(1, { codeAttempts: 5 })], now).reason, 'locked')
})

test('password bawaan dan umum dikenali, password acak lolos', () => {
  for (const p of ['admin', '12345', 'admin123', 'admin12345', '888888', 'Admin@1234', 'aaaaaaaaaa', 'password']) assert.ok(isWeakPassword(p), p)
  for (const p of ['Cendana#7Timur', 'Hik#5Cendana', '']) assert.ok(!isWeakPassword(p), p)
  for (let i = 0; i < 200; i++) {
    const p = randomPassword()
    assert.equal(p.length, 12)
    assert.match(p, /[A-Z]/)
    assert.match(p, /[a-z]/)
    assert.match(p, /\d/)
    assert.match(p, /[#@!%]/)
    assert.ok(!isWeakPassword(p), p)
  }
})

test('pernyataan salinan menyesuaikan pilihan penyimpanan', () => {
  assert.match(handoverStatements('', true)[2], /boleh menyimpan salinan/)
  assert.match(handoverStatements('', false)[2], /tidak menyimpan password/)
  assert.deepEqual(handoverStatements('Satu\n\nDua', true), ['Satu', 'Dua'])
  assert.equal(handoverStatements('Satu', false).length, 2)
})

test('tanda tangan hanya menerima jalur garis di dalam bidang', () => {
  assert.ok(cleanSignature('M10 20L11.5 21L20 30L40 50L60 70L80 90'))
  for (const bad of ['', 'M1 1L2 2', 'M10 20L11 21"/><script>alert(1)</script>', 'M10 20L999 21L20 30L40 50L60 70L80 90']) assert.equal(cleanSignature(bad), null)
})

test('nomor bukti urut per bulan', () => {
  assert.equal(nextHandoverNumber([], '2026-12-02'), 'STA-2612-001')
  assert.equal(nextHandoverNumber(['STA-2612-003', 'STA-2611-009', null], '2026-12-02'), 'STA-2612-004')
})

test('izin sementara terikat pada pemegang, tujuan, dan waktu', () => {
  const t = signGrant('buka', ['7', '3', 'Servis di lokasi'], 60, 'rahasia')
  assert.deepEqual(openGrant('buka', t, 'rahasia').parts, ['7', '3', 'Servis di lokasi'])
  assert.equal(openGrant('serah', t, 'rahasia'), null)
  assert.equal(openGrant('buka', t, 'lain'), null)
  assert.equal(openGrant('buka', `${t}x`, 'rahasia'), null)
  assert.equal(openGrant('buka', signGrant('buka', ['7'], -1, 'rahasia'), 'rahasia'), null)
  assert.equal(openGrant('buka', undefined, 'rahasia'), null)
})

test('kode terikat pada tautannya', () => {
  assert.notEqual(codeHash('482016', 'a', 's'), codeHash('482016', 'b', 's'))
  assert.equal(codeHash('482016', 'a', 's'), codeHash('482 016', 'a', 's'))
})

test('alamat dan nomor ditulis ringkas', () => {
  assert.equal(accessPlace({ kind: 'recorder', address: '192.168.1.64', port: '8000', username: 'admin' }), '192.168.1.64:8000, user admin')
  assert.equal(accessPlace({ kind: 'app', username: 'cctv@cendana.contoh.id' }), 'cctv@cendana.contoh.id')
  assert.equal(maskPhone('0812 3456 5521'), '0812-xxxx-5521')
  assert.equal(maskPhone(''), '')
})
