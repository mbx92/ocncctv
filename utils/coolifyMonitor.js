// Aturan murni halaman Server Coolify (dipakai server & halaman; dites di tests/server/coolifyMonitor.test.mjs).

export const APP_STATES = {
  running: { label: 'Berjalan', badge: 'bg-emerald-100 text-emerald-700' },
  check: { label: 'Perlu dicek', badge: 'bg-amber-100 text-amber-700' },
  down: { label: 'Mati', badge: 'bg-red-100 text-red-700' },
  suspended: { label: 'Ditangguhkan', badge: 'bg-red-100 text-red-700' },
  unknown: { label: 'Tidak diketahui', badge: 'bg-ink-200 text-ink-600' }
}

// Status Coolify berbentuk "running:healthy", "restarting:unknown", "exited:unhealthy".
// running:unknown = berjalan tanpa health check, jadi bukan masalah.
export function appState(status, suspended = false) {
  if (suspended) return { key: 'suspended', label: 'Ditangguhkan' }
  const [state, health] = String(status || '').toLowerCase().split(':')
  if (!state) return { key: 'unknown', label: 'Tidak diketahui' }
  if (state === 'running') return health === 'unhealthy' ? { key: 'check', label: 'Tidak sehat' } : { key: 'running', label: 'Berjalan' }
  if (state === 'restarting') return { key: 'check', label: 'Restarting' }
  if (state === 'starting') return { key: 'check', label: 'Sedang mulai' }
  if (state === 'degraded') return { key: 'check', label: 'Sebagian mati' }
  if (state === 'paused') return { key: 'check', label: 'Dijeda' }
  return { key: 'down', label: 'Mati' }
}

export const BACKUP_STATES = {
  failed: { label: 'Gagal', badge: 'bg-red-100 text-red-700' },
  none: { label: 'Tidak dijadwalkan', badge: 'bg-amber-100 text-amber-700' },
  waiting: { label: 'Belum pernah jalan', badge: 'bg-amber-100 text-amber-700' },
  running: { label: 'Sedang jalan', badge: 'bg-ink-200 text-ink-600' },
  ok: { label: 'Berhasil', badge: 'bg-emerald-100 text-emerald-700' },
  unsupported: { label: 'Tidak didukung', badge: 'bg-ink-200 text-ink-600' }
}
const BACKUP_ORDER = ['failed', 'none', 'waiting', 'running', 'ok', 'unsupported']

// Jenis database yang bisa dijadwalkan backup-nya di Coolify; Redis dan sejenisnya tidak.
const BACKUP_ENGINES = ['postgresql', 'mysql', 'mariadb', 'mongodb', 'clickhouse', 'sqlite']

// configs: [{ enabled, latest: { status, createdAt, size } | null }]. Satu jadwal gagal = gagal.
export function backupState(engine, configs = []) {
  if (!BACKUP_ENGINES.includes(engine)) return 'unsupported'
  const active = configs.filter((c) => c.enabled)
  if (!active.length) return 'none'
  const states = active.map((c) => (!c.latest ? 'waiting' : c.latest.status === 'success' ? 'ok' : c.latest.status === 'failed' ? 'failed' : 'running'))
  return BACKUP_ORDER.find((s) => states.includes(s))
}

export const DEPLOY_STATES = {
  queued: { label: 'Antre', badge: 'bg-ink-200 text-ink-600' },
  in_progress: { label: 'Berjalan', badge: 'bg-amber-100 text-amber-700' },
  finished: { label: 'Berhasil', badge: 'bg-emerald-100 text-emerald-700' },
  failed: { label: 'Gagal', badge: 'bg-red-100 text-red-700' },
  'cancelled-by-user': { label: 'Dibatalkan', badge: 'bg-ink-200 text-ink-600' },
  skipped: { label: 'Dilewati', badge: 'bg-ink-200 text-ink-600' }
}

const STATE_ORDER = { down: 1, check: 0, suspended: 2, unknown: 3, running: 4 }
// Bermasalah di atas. Aplikasi sendiri yang sengaja mati tidak perlu ikut naik.
export function sortApps(apps) {
  const rank = (a) => (a.own && a.state.key === 'down' ? 5 : STATE_ORDER[a.state.key])
  return [...apps].sort((a, b) => rank(a) - rank(b) || a.name.localeCompare(b.name))
}
export function sortDatabases(rows) {
  return [...rows].sort((a, b) => BACKUP_ORDER.indexOf(a.backup.state) - BACKUP_ORDER.indexOf(b.backup.state) || a.name.localeCompare(b.name))
}

// Berjalan, tidak terhubung ke langganan, dan bukan milik sendiri.
export const isUnbilled = (a) => ['running', 'check'].includes(a.state.key) && !a.subscription && !a.own

// Warna titik di topologi. "off" = aplikasi sendiri yang sengaja mati.
export function appTone(a) {
  if (a.state.key === 'running') return 'ok'
  if (a.state.key === 'check') return 'warn'
  if (a.state.key === 'suspended') return 'bad'
  if (a.state.key === 'down') return a.own ? 'off' : 'bad'
  return 'off'
}

// Tingkat dan jumlah masalah satu server: server putus atau aplikasi mati = merah.
export function serverTone(server, apps) {
  const count = apps.filter((a) => ['warn', 'bad'].includes(appTone(a))).length
  if (server.reachable === false) return { tone: 'bad', count: Math.max(count, 1) }
  if (!count) return { tone: server.reachable === null ? 'off' : 'ok', count: 0 }
  return { tone: apps.some((a) => a.state.key === 'down' && !a.own) ? 'bad' : 'warn', count }
}

export const DISK_WARN_PERCENT = 80

const listNames = (rows) => (rows.length > 2 ? `${rows.slice(0, 2).map((r) => r.name).join(', ')}, dan ${rows.length - 2} lainnya` : rows.map((r) => r.name).join(' dan '))

// Daftar "Perlu perhatian", yang paling mendesak dulu. metrics: { [serverUuid]: { current } }.
export function attentionItems({ apps = [], databases = [], servers = [] }, metrics = {}) {
  const items = []
  for (const s of servers) {
    if (s.reachable === false) items.push({ key: `srv-${s.uuid}`, tone: 'red', title: `Server ${s.name} tidak terjangkau`, text: 'Coolify tidak bisa menghubungi server ini.', action: { type: 'server', id: s.uuid, label: 'Lihat server' } })
    if (s.traefik?.status === 'down') items.push({ key: `trf-${s.uuid}`, tone: 'red', title: `Traefik di ${s.name} terputus`, text: 'Blokir dan pembukaan blokir di server ini tertunda.', action: { type: 'settings', label: 'Atur server' } })
  }
  for (const a of apps) {
    const failed = a.lastDeploy?.status === 'failed'
    if (a.state.key === 'down' && a.subscription?.status === 'active') {
      items.push({ key: `app-${a.uuid}`, tone: 'red', title: `${a.name} mati, langganannya aktif`, text: 'Klien membayar tapi aplikasinya tidak jalan.', action: { type: 'app', id: a.uuid, label: 'Lihat detail' } })
    } else if (a.state.key === 'check') {
      items.push({ key: `app-${a.uuid}`, tone: 'amber', title: `${a.name} ${a.state.label.toLowerCase()}`, text: failed ? 'Deploy terakhir gagal. Cek env dan log di Coolify.' : 'Cek log di Coolify bila tidak pulih sendiri.', action: { type: 'app', id: a.uuid, label: 'Lihat detail' } })
    }
  }
  for (const d of databases.filter((x) => x.backup.state === 'failed')) {
    items.push({ key: `db-${d.uuid}`, tone: 'red', title: `Backup ${d.name} gagal`, text: d.backup.lastSuccessAt ? null : 'Belum pernah ada backup yang berhasil.', at: d.backup.lastSuccessAt, action: { type: 'backup', label: 'Lihat backup' } })
  }
  for (const s of servers) {
    const disk = metrics[s.uuid]?.current?.diskPercent
    if (disk >= DISK_WARN_PERCENT) items.push({ key: `dsk-${s.uuid}`, tone: disk >= 90 ? 'red' : 'amber', title: `Disk server ${s.name} sudah ${Math.round(disk)}%`, text: 'Hapus image lama atau tambah kapasitas sebelum penuh.', action: { type: 'server', id: s.uuid, label: 'Lihat grafik' } })
  }
  const noBackup = databases.filter((x) => x.backup.state === 'none')
  if (noBackup.length) items.push({ key: 'nobackup', tone: 'amber', title: `${noBackup.length} database tanpa jadwal backup`, text: listNames(noBackup), action: { type: 'backup', label: 'Lihat backup' } })
  const unbilled = apps.filter(isUnbilled)
  if (unbilled.length) items.push({ key: 'unbilled', tone: 'blue', title: `${unbilled.length} aplikasi jalan tanpa langganan`, text: 'Hubungkan ke langganan, atau tandai milik sendiri.', action: { type: 'filter', id: 'unbilled', label: 'Tampilkan' } })
  const tone = { red: 0, amber: 1, blue: 2 }
  return items.map((x, i) => [x, i]).sort((a, b) => tone[a[0].tone] - tone[b[0].tone] || a[1] - b[1]).map(([x]) => x)
}

const num = (v) => (v !== null && v !== '' && Number.isFinite(Number(v)) ? Number(v) : null)

// Jawaban alat MCP get_server_metrics → bentuk yang dipakai halaman.
export function normalizeMetrics(data) {
  const c = data?.current || {}
  const total = num(c.memory_total_bytes)
  const used = num(c.memory_used_bytes)
  const series = (rows, map = (v) => v) => (Array.isArray(rows) ? rows : [])
    .map((r) => [num(r?.[0]), num(r?.[1])]).filter(([t, v]) => t !== null && v !== null).map(([t, v]) => [t, Math.round(map(v) * 10) / 10])
  return {
    online: data?.online === true,
    current: data?.current ? {
      cpuPercent: num(c.cpu_percent),
      memoryPercent: total && used !== null ? (used / total) * 100 : null,
      memoryUsed: used,
      memoryTotal: total,
      diskPercent: num(c.disk_used_percent),
      diskUsed: num(c.disk_used_bytes),
      diskTotal: num(c.disk_total_bytes)
    } : null,
    series: {
      cpu: series(data?.series?.cpu_percent),
      memory: total ? series(data?.series?.memory_used_bytes, (v) => (v / total) * 100) : [],
      disk: series(data?.series?.disk_used_percent)
    }
  }
}

export function formatBytes(n) {
  if (n === null || n === undefined || !Number.isFinite(Number(n))) return '—'
  let v = Number(n)
  const units = ['B', 'KB', 'MB', 'GB', 'TB']
  let i = 0
  while (v >= 1024 && i < units.length - 1) { v /= 1024; i += 1 }
  const digits = v < 10 && i > 1 ? 1 : 0
  return `${v.toFixed(digits).replace('.', ',')} ${units[i]}`
}

const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des']
// "Hari ini 02.00", "Kemarin 02.00", "19 Des 02.00", "19 Des 2025". Zona waktu perangkat.
export function formatWhen(value, now = new Date()) {
  const d = value ? new Date(value) : null
  if (!d || Number.isNaN(d.getTime())) return '—'
  const time = `${String(d.getHours()).padStart(2, '0')}.${String(d.getMinutes()).padStart(2, '0')}`
  const diff = Math.round((new Date(now.getFullYear(), now.getMonth(), now.getDate()) - new Date(d.getFullYear(), d.getMonth(), d.getDate())) / 86400000)
  if (diff === 0) return `Hari ini ${time}`
  if (diff === 1) return `Kemarin ${time}`
  const day = `${d.getDate()} ${MONTHS[d.getMonth()]}`
  return d.getFullYear() === now.getFullYear() ? `${day} ${time}` : `${day} ${d.getFullYear()}`
}
