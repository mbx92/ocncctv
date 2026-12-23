import './setup.mjs'
import test from 'node:test'
import assert from 'node:assert/strict'
import { appState, attentionItems, backupState, formatBytes, formatWhen, isUnbilled, normalizeMetrics, sortApps } from '../../utils/coolifyMonitor.js'
import { createCoolifyClient } from '../../server/utils/coolify.js'

const json = (body, status = 200) => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } })
const app = (name, status, extra = {}) => ({ uuid: name, name, state: appState(status), subscription: null, own: false, ...extra })

test('status aplikasi Coolify', () => {
  assert.equal(appState('running:healthy').key, 'running')
  assert.equal(appState('running:unknown').key, 'running') // tanpa health check
  assert.equal(appState('running:unhealthy').label, 'Tidak sehat')
  assert.equal(appState('restarting:unknown').key, 'check')
  assert.equal(appState('exited:unhealthy').key, 'down')
  assert.equal(appState(null).key, 'unknown')
  assert.equal(appState('running:healthy', true).key, 'suspended')
})

test('status backup: gagal menang, Redis tidak dianggap lalai', () => {
  const ok = { enabled: true, latest: { status: 'success' } }
  const failed = { enabled: true, latest: { status: 'failed' } }
  assert.equal(backupState('postgresql', [ok, failed]), 'failed')
  assert.equal(backupState('postgresql', [ok, { ...failed, enabled: false }]), 'ok')
  assert.equal(backupState('postgresql', [{ enabled: false, latest: null }]), 'none')
  assert.equal(backupState('mysql', [{ enabled: true, latest: null }]), 'waiting')
  assert.equal(backupState('mysql', [{ enabled: true, latest: { status: 'running' } }]), 'running')
  assert.equal(backupState('redis', []), 'unsupported')
})

test('urutan dan yang belum ditagih', () => {
  const apps = [app('jalan', 'running'), app('mati', 'exited'), app('cek', 'restarting'), app('demo', 'exited', { own: true })]
  assert.deepEqual(sortApps(apps).map((a) => a.name), ['cek', 'mati', 'jalan', 'demo'])
  assert.deepEqual(apps.filter(isUnbilled).map((a) => a.name), ['jalan', 'cek'])
  assert.equal(isUnbilled(app('x', 'running', { subscription: { id: 1 } })), false)
})

test('perlu perhatian: yang mendesak di atas', () => {
  const items = attentionItems({
    apps: [app('a', 'running'), app('b', 'exited', { subscription: { status: 'active' } }), app('c', 'exited'), app('d', 'restarting', { lastDeploy: { status: 'failed' } })],
    databases: [{ uuid: 'p', name: 'pg', backup: { state: 'failed', lastSuccessAt: null } }, { uuid: 'q', name: 'my', backup: { state: 'none' } }],
    servers: [{ uuid: 's', name: 'hp', reachable: true, traefik: { status: 'ok' } }]
  }, { s: { current: { diskPercent: 81.4 } } })
  assert.deepEqual(items.map((i) => i.key), ['app-b', 'db-p', 'app-d', 'dsk-s', 'nobackup', 'unbilled'])
  assert.match(items[2].text, /Deploy terakhir gagal/)
  assert.deepEqual(attentionItems({}), [])
})

test('klien: metrik lewat MCP Coolify', async () => {
  const calls = []
  const data = { online: true, current: { cpu_percent: 12.5, memory_used_bytes: 4e9, memory_total_bytes: 8e9, disk_used_percent: 81, disk_used_bytes: 81, disk_total_bytes: 100 }, series: { cpu_percent: [[1000, 10], [2000, null], [3000, 12]], memory_used_bytes: [[1000, 2e9]], disk_used_percent: [] } }
  const make = (res) => createCoolifyClient({ baseUrl: 'https://c.id', token: 't', fetchImpl: async (url, o) => { calls.push([url, JSON.parse(o.body)]); return res() } })
  const m = await make(() => json({ jsonrpc: '2.0', id: 1, result: { content: [{ type: 'text', text: JSON.stringify({ data }) }] } })).serverMetrics('s1', 60)
  assert.equal(calls[0][0], 'https://c.id/mcp')
  assert.deepEqual(calls[0][1].params, { name: 'get_server_metrics', arguments: { server_uuid: 's1', minutes: 60 } })
  assert.equal(m.current.memoryPercent, 50)
  assert.deepEqual(m.series.cpu, [[1000, 10], [3000, 12]])
  assert.deepEqual(m.series.memory, [[1000, 25]])

  const off = (res) => make(res).serverMetrics('s1', 60).then(() => null, (e) => e.metricsOff)
  assert.equal(await off(() => json({ message: 'Not found.' }, 404)), 'mcp')
  assert.equal(await off(() => json({ message: 'MCP server is disabled for this team.' }, 403)), 'mcp')
  assert.equal(await off(() => json({ message: 'Missing required permissions: read' }, 403)), undefined)
  assert.equal(await off(() => json({ result: { isError: true, content: [{ type: 'text', text: 'Metrics are not enabled for this server.' }] } })), 'server')
  assert.equal(await off(() => json({ result: { content: [{ type: 'text', text: 'bukan json' }] } })), undefined)
})

test('klien: database & deploy hanya membawa field aman', async () => {
  const client = createCoolifyClient({ baseUrl: 'https://c.id', token: 't', fetchImpl: async (url) => json(String(url).includes('/deployments/')
    ? { count: 1, deployments: [{ deployment_uuid: 'd', status: 'finished', commit: 'a'.repeat(40), commit_message: 'satu\ndua', logs: 'RAHASIA', deployment_url: 'javascript:alert(1)' }] }
    : [{ uuid: 'p', name: 'pg', database_type: 'standalone-postgresql', postgres_password: 'RAHASIA', internal_db_url: 'RAHASIA', environment_id: 3, backup_configs: [{ uuid: 'b', enabled: 1, latest_log: { status: 'success', size: '2048', message: 'RAHASIA', created_at: 'x' } }] }]) })
  const dbs = await client.listDatabases()
  assert.deepEqual(dbs, [{ uuid: 'p', name: 'pg', engine: 'postgresql', status: null, environmentId: 3, backups: [{ uuid: 'b', enabled: true, latest: { status: 'success', createdAt: 'x', size: 2048 } }] }])
  const [d] = await client.deployments('a')
  assert.equal(d.message, 'satu')
  assert.equal(d.path, null)
  assert.ok(!JSON.stringify([dbs, d]).includes('RAHASIA'))
})

test('format ukuran dan waktu', () => {
  assert.equal(formatBytes(null), '—')
  assert.equal(formatBytes(2.5 * 1024 ** 3), '2,5 GB')
  assert.equal(formatBytes(144 * 1024 ** 2), '144 MB')
  const now = new Date(2026, 11, 22, 10)
  assert.equal(formatWhen(new Date(2026, 11, 22, 2), now), 'Hari ini 02.00')
  assert.equal(formatWhen(new Date(2026, 11, 21, 23, 5), now), 'Kemarin 23.05')
  assert.equal(formatWhen(new Date(2025, 11, 19), now), '19 Des 2025')
  assert.equal(normalizeMetrics(null).current, null)
})
