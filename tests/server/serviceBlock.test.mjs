import { test } from 'node:test'
import assert from 'node:assert/strict'
import { billingSteps, serviceState, normalizeBlockDays, waNumber } from '../../utils/serviceBlock.js'
import { sealSecret, openSecret } from '../../server/utils/secretBox.js'
import { createCoolifyClient, normalizeCoolifyUrl } from '../../server/utils/coolify.js'

const inv = { id: 1, number: 'INVL-1', dueDate: '2026-12-02' }
const run = (today, over = {}) => serviceState({ today, invoices: [inv], apps: [{ suspendedMode: null }], ...over })
const warned = { warnedInvoiceId: 1, warnedOn: '2026-12-05' }
const blocked = { apps: [{ suspendedMode: 'env' }], suspendedBy: 'auto', ...warned }

test('alur normal: H+3 peringatan, H+7 tangguhkan', () => {
  assert.equal(run('2026-12-04').action, null)
  assert.equal(run('2026-12-04').suspendOn, '2026-12-09')
  assert.deepEqual([run('2026-12-05').key, run('2026-12-05').action], ['warning', 'warn'])
  assert.equal(run('2026-12-08', warned).action, null)
  assert.equal(run('2026-12-09', warned).action, 'suspend')
})

test('tagihan lama tanpa peringatan tidak langsung diblokir', () => {
  assert.equal(run('2026-12-22').action, 'warn')
  assert.equal(run('2026-12-22', { warnedInvoiceId: 1, warnedOn: '2026-12-22' }).action, null)
  assert.equal(run('2026-12-22', { warnedInvoiceId: 1, warnedOn: '2026-12-22' }).suspendOn, '2026-12-23')
  assert.equal(run('2026-12-23', { warnedInvoiceId: 1, warnedOn: '2026-12-22' }).action, 'suspend')
  assert.equal(run('2026-12-23', { warnedInvoiceId: 9, warnedOn: '2026-12-01' }).action, 'warn')
})

test('lunas → aktif lagi, kecuali masih ada invoice lain lewat tenggat', () => {
  assert.equal(run('2026-12-20', { ...blocked, invoices: [] }).action, 'resume')
  assert.equal(run('2026-12-20', blocked).action, null)
  assert.equal(run('2026-12-20', { ...blocked, invoices: [{ ...inv, id: 2, dueDate: '2026-12-18' }] }).action, 'resume')
  assert.equal(run('2026-12-20', { ...blocked, invoices: [], autoResume: false }).action, null)
  assert.equal(run('2026-12-20', { ...blocked, invoices: [], subStatus: 'ended' }).action, null)
})

test('manual tidak diubah jadwal', () => {
  assert.equal(run('2026-12-20', { ...blocked, suspendedBy: 'manual', invoices: [] }).action, null)
  assert.equal(run('2026-12-20', { ...blocked, suspendedBy: 'manual' }).action, null)
})

test('pengecualian, dimatikan, dijeda, tanpa aplikasi', () => {
  const ex = run('2026-12-09', { ...warned, exemptUntil: '2026-12-12' })
  assert.deepEqual([ex.key, ex.action, ex.suspendOn], ['exempt', null, '2026-12-13'])
  assert.equal(run('2026-12-13', { ...warned, exemptUntil: '2026-12-12' }).action, 'suspend')
  assert.equal(run('2026-12-09', { ...blocked, exemptUntil: '2026-12-12' }).action, 'resume')
  assert.equal(run('2026-12-09', { ...warned, enabled: false }).action, null)
  assert.equal(run('2026-12-09', { ...warned, subStatus: 'paused' }).action, null)
  assert.deepEqual([run('2026-12-09', { apps: [] }).key, run('2026-12-09', { apps: [] }).action], ['none', null])
})

test('sebagian gagal → diulang', () => {
  const s = run('2026-12-10', { ...blocked, apps: [{ suspendedMode: 'env' }, { suspendedMode: null }] })
  assert.deepEqual([s.partial, s.action], [true, 'suspend'])
})

test('validasi hari, nomor WA, URL, enkripsi', () => {
  assert.deepEqual(normalizeBlockDays('', ''), { warnDays: 3, suspendDays: 7 })
  assert.ok(normalizeBlockDays(7, 7).error)
  assert.ok(normalizeBlockDays(0, 7).error)
  assert.equal(waNumber('Pak Andi · 0812-1234-5678'), '6281212345678')
  assert.equal(waNumber('+62 812 1234 5678'), '6281212345678')
  assert.equal(waNumber('andi@x.id'), null)
  assert.equal(normalizeCoolifyUrl('https://c.id/api/v1/'), 'https://c.id')
  assert.equal(normalizeCoolifyUrl('ftp://c.id'), null)
  const box = sealSecret('1|abc', 's')
  assert.ok(!box.includes('abc'))
  assert.equal(openSecret(box, 's'), '1|abc')
  assert.equal(openSecret(box, 'lain'), null)
})

function fake(handler) {
  const calls = []
  const client = createCoolifyClient({ baseUrl: 'https://c.id', token: 't', fetchImpl: async (url, o) => {
    const c = { method: o.method, path: url.replace('https://c.id/api/v1', ''), body: o.body ? JSON.parse(o.body) : null }
    calls.push(c)
    const [status, data] = handler(c) || [200, {}]
    return { ok: status < 400, status, text: async () => JSON.stringify(data) }
  } })
  return { calls, client }
}
const seq = (calls) => calls.map((c) => `${c.method} ${c.path}`)

test('klien Coolify: env dibuat/diubah lalu restart', async () => {
  const a = fake((c) => (c.method === 'GET' ? [200, []] : null))
  await a.client.suspend('u1', 'env')
  assert.deepEqual(seq(a.calls), ['GET /applications/u1/envs', 'POST /applications/u1/envs', 'POST /applications/u1/restart'])
  assert.equal(a.calls[1].body.value, 'true')
  const b = fake((c) => (c.method === 'GET' ? [200, [{ key: 'SUSPENDED' }]] : null))
  await b.client.resume('u1', 'env')
  assert.deepEqual([b.calls[1].method, b.calls[1].body.value], ['PATCH', 'false'])
})

test('klien Coolify: fallback versi lama & pemulihan env bila restart gagal', async () => {
  const old = fake((c) => (c.method === 'POST' ? [405, {}] : null))
  await old.client.suspend('u1', 'stop')
  assert.deepEqual(seq(old.calls), ['POST /applications/u1/stop', 'GET /applications/u1/stop'])
  const bad = fake((c) => (c.path.endsWith('/restart') ? [500, {}] : c.method === 'GET' ? [200, [{ key: 'SUSPENDED' }]] : null))
  await assert.rejects(bad.client.suspend('u1', 'env'), /500/)
  assert.equal(bad.calls.at(-1).body.value, 'false')
})

test('alur tagihan: tahap mengikuti invoice, penangguhan, dan pengaturan', () => {
  const base = { today: '2026-12-16', autoResume: true, dryRun: false, apps: [{ suspendedMode: null }], config: { enabled: true, warnDays: 3, suspendDays: 7 } }
  const invoice = { id: 1, dueDate: '2026-12-10', issueDate: '2026-12-03' }
  const tones = (s) => s.map((x) => x.tone).join()
  let s = billingSteps({ ...base, invoice, warnOn: '2026-12-13', suspendOn: '2026-12-17' })
  assert.equal(tones(s), 'done,done,done,todo,todo')
  assert.deepEqual(s.map((x) => x.date), ['2026-12-03', '2026-12-10', '2026-12-13', '2026-12-17', null])
  s = billingSteps({ ...base, invoice, warnOn: '2026-12-13', apps: [{ suspendedMode: 'traefik' }], suspendedOn: '2026-12-16', suspendedBy: 'manual' })
  assert.equal(s[3].tone, 'bad')
  assert.equal(s[4].label, 'Aktifkan manual')
  // Belum ada invoice: semua tahap periode berikutnya masih di depan.
  s = billingSteps({ ...base, invoice: null }, { nextDueDate: '2027-01-10' })
  assert.equal(tones(s), 'todo,todo,todo,todo,todo')
  assert.equal(s[3].date, '2027-01-17')
  s = billingSteps({ ...base, invoice, warnOn: '2026-12-13', suspendOn: null, config: { ...base.config, enabled: false } })
  assert.equal(s[3].date, null)
  assert.deepEqual(billingSteps({ ...base, invoice: null }), [])
})
