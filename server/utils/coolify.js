import { openSecret } from './secretBox.js'
import { parseAppDomains } from '../../utils/traefikRoutes.js'
import { normalizeMetrics } from '../../utils/coolifyMonitor.js'

// Klien kecil API Coolify v4 (Pengaturan → Integrasi).
export const SUSPEND_ENV_KEY = 'SUSPENDED'
const TIMEOUT_MS = 15_000

export function normalizeCoolifyUrl(raw) {
  const s = String(raw || '').trim()
  if (!s) return ''
  let url
  try { url = new URL(s) } catch { return null }
  if (!['http:', 'https:'].includes(url.protocol) || url.username || url.password) return null
  return `${url.origin}${url.pathname}`.replace(/\/+$/, '').replace(/\/api(\/v1)?$/, '')
}

function fail(message, status = 0) {
  return Object.assign(new Error(message), { coolifyStatus: status })
}

export function createCoolifyClient({ baseUrl, token, fetchImpl = fetch }) {
  if (!baseUrl) throw fail('URL Coolify belum diisi di Pengaturan')
  if (!token) throw fail('Token Coolify belum diisi atau tidak terbaca. Isi ulang di Pengaturan.')

  async function request(method, path, body, prefix = '/api/v1') {
    let res
    try {
      res = await fetchImpl(`${baseUrl}${prefix}${path}`, {
        method,
        redirect: 'error',
        headers: { Authorization: `Bearer ${token}`, Accept: prefix ? 'application/json' : 'application/json, text/event-stream', ...(body ? { 'Content-Type': 'application/json' } : {}) },
        body: body ? JSON.stringify(body) : undefined,
        signal: AbortSignal.timeout(TIMEOUT_MS)
      })
    } catch (e) {
      throw fail(e?.name === 'TimeoutError' ? 'Coolify tidak menjawab (timeout)' : 'Coolify tidak terjangkau dari server OCN')
    }
    const raw = await res.text().catch(() => '')
    let data = raw
    try { data = JSON.parse(raw) } catch { /* teks biasa, mis. /version */ }
    if (res.ok) return data
    const detail = typeof data?.message === 'string' ? `: ${data.message.slice(0, 200)}` : ''
    if (res.status === 401) throw fail('Token Coolify ditolak (401)', 401)
    if (res.status === 403) throw fail(`Coolify menolak (403). Cek izin token, API access, dan IP yang diizinkan${detail}`, 403)
    if (res.status === 404) throw fail(`Tidak ditemukan di Coolify (404)${detail}`, 404)
    throw fail(`Coolify error ${res.status}${detail}`, res.status)
  }

  const app = (uuid) => `/applications/${encodeURIComponent(uuid)}`

  // Versi lama hanya menerima GET untuk start/stop/restart.
  async function control(uuid, action) {
    try {
      return await request('POST', `${app(uuid)}/${action}`)
    } catch (e) {
      if (e.coolifyStatus !== 405) throw e
      return request('GET', `${app(uuid)}/${action}`)
    }
  }

  async function setEnv(uuid, key, value) {
    const list = await request('GET', `${app(uuid)}/envs`)
    const exists = Array.isArray(list) && list.some((e) => e.key === key && !e.is_preview)
    const body = { key, value, is_preview: false }
    if (exists) return request('PATCH', `${app(uuid)}/envs`, body)
    try {
      // Runtime saja, supaya restart tidak perlu build ulang.
      return await request('POST', `${app(uuid)}/envs`, { ...body, is_buildtime: false, is_runtime: true })
    } catch (e) {
      if (e.coolifyStatus !== 422) throw e
      return request('POST', `${app(uuid)}/envs`, body) // versi lama tidak mengenal flag itu
    }
  }

  return {
    async version() {
      const v = await request('GET', '/version')
      return typeof v === 'string' ? v.trim().slice(0, 40) : null
    },
    async listApplications() {
      const rows = await request('GET', '/applications')
      if (!Array.isArray(rows)) throw fail('Jawaban Coolify tidak dikenali. Cek URL panel.')
      return rows.map(presentApplication)
    },
    async getApplication(uuid) {
      return presentApplication(await request('GET', app(uuid)))
    },
    async listServers() {
      const rows = await request('GET', '/servers')
      return (Array.isArray(rows) ? rows : []).map((s) => ({
        uuid: String(s.uuid), name: String(s.name || s.uuid), reachable: typeof s.is_reachable === 'boolean' ? s.is_reachable : null
      }))
    },
    // UUID semua aplikasi/layanan di satu server.
    async serverResources(uuid) {
      const rows = await request('GET', `/servers/${encodeURIComponent(uuid)}/resources`)
      return new Set((Array.isArray(rows) ? rows : []).map((r) => String(r.uuid)))
    },
    async listDatabases() {
      const rows = await request('GET', '/databases')
      return (Array.isArray(rows) ? rows : []).map(presentDatabase)
    },
    // Backup berhasil terakhir satu jadwal, dipakai saat backup terbarunya gagal.
    async lastBackupSuccess(dbUuid, backupUuid) {
      const r = await request('GET', `/databases/${encodeURIComponent(dbUuid)}/backups/${encodeURIComponent(backupUuid)}/executions`)
      return presentRun((r?.executions || []).find((x) => x?.status === 'success'))
    },
    async deployments(uuid, take = 5) {
      const r = await request('GET', `/deployments${app(uuid)}?take=${take}`)
      return (Array.isArray(r?.deployments) ? r.deployments : []).slice(0, take).map(presentDeployment)
    },
    control: (uuid, action) => control(uuid, action),
    // Coolify 4.7 hanya memberi pemakaian server lewat server MCP-nya, bukan REST.
    async serverMetrics(uuid, minutes) {
      let r
      try {
        r = await request('POST', '/mcp', { jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'get_server_metrics', arguments: { server_uuid: uuid, minutes } } }, '')
      } catch (e) {
        // MCP mati untuk panel = 404, mati untuk tim = 403 dengan pesan ini.
        if (e.coolifyStatus === 404 || (e.coolifyStatus === 403 && /MCP server is disabled/i.test(e.message))) throw Object.assign(fail('Server MCP Coolify belum dinyalakan', e.coolifyStatus), { metricsOff: 'mcp' })
        throw e
      }
      const text = r?.result?.content?.find?.((c) => c?.type === 'text')?.text || ''
      if (r?.result?.isError) {
        if (/not enabled/i.test(text)) throw Object.assign(fail('Metrics belum dinyalakan di server ini'), { metricsOff: 'server' })
        throw fail(`Coolify: ${text.slice(0, 200) || 'metrik tidak terbaca'}`)
      }
      let data
      try { data = JSON.parse(text).data } catch { throw fail('Jawaban metrik Coolify tidak dikenali') }
      return normalizeMetrics(data)
    },
    async suspend(uuid, mode) {
      if (mode === 'stop') return control(uuid, 'stop')
      await setEnv(uuid, SUSPEND_ENV_KEY, 'true')
      try {
        return await control(uuid, 'restart')
      } catch (e) {
        // Jangan tinggalkan env aktif: deploy berikutnya bisa memblokir klien yang sudah bayar.
        await setEnv(uuid, SUSPEND_ENV_KEY, 'false').catch(() => {})
        throw e
      }
    },
    async resume(uuid, mode) {
      if (mode === 'stop') return control(uuid, 'start')
      await setEnv(uuid, SUSPEND_ENV_KEY, 'false')
      return control(uuid, 'restart')
    }
  }
}

// Hanya field yang dipakai; respons asli bisa memuat rahasia aplikasi.
export function presentApplication(a) {
  const domains = parseAppDomains(a)
  const domain = (domains[0] || '').replace(/^https?:\/\//, '')
  return {
    domains,
    uuid: String(a?.uuid || ''),
    name: String(a?.name || a?.uuid || ''),
    domain: domain || null,
    status: a?.status ? String(a.status) : null,
    environmentId: Number(a?.environment_id) || null,
    // "0" di Coolify berarti tanpa batas.
    limits: { memory: limit(a?.limits_memory), cpus: limit(a?.limits_cpus) }
  }
}
const limit = (v) => (v && String(v) !== '0' ? String(v).slice(0, 20) : null)

const presentRun = (x) => (x ? { status: String(x.status || ''), createdAt: x.created_at || null, size: Number(x.size) || null } : null)

function presentDatabase(d) {
  return {
    uuid: String(d?.uuid || ''),
    name: String(d?.name || d?.uuid || ''),
    engine: String(d?.database_type || '').replace(/^standalone-/, ''),
    status: d?.status ? String(d.status) : null,
    environmentId: Number(d?.environment_id) || null,
    backups: (Array.isArray(d?.backup_configs) ? d.backup_configs : []).map((b) => ({ uuid: String(b?.uuid || ''), enabled: !!b?.enabled, latest: presentRun(b?.latest_log) }))
  }
}

function presentDeployment(d) {
  return {
    uuid: String(d?.deployment_uuid || ''),
    status: String(d?.status || ''),
    message: String(d?.commit_message || '').split('\n')[0].slice(0, 140) || null,
    commit: /^[0-9a-f]{7,40}$/i.test(d?.commit || '') ? d.commit.slice(0, 7) : null,
    restartOnly: !!d?.restart_only,
    createdAt: d?.created_at || null,
    // Alamat halaman di panel, hanya path-nya: /project/…/application/…/deployment/…
    path: /^\/project\/[\w/-]+$/.test(d?.deployment_url || '') ? d.deployment_url : null
  }
}

export function coolifyFromSettings(settings, secret) {
  return createCoolifyClient({ baseUrl: settings.coolifyBaseUrl, token: openSecret(settings.coolifyTokenEnc, secret) })
}

export function presentCoolifySettings(s) {
  return {
    configured: !!(s.coolifyBaseUrl && s.coolifyTokenEnc),
    baseUrl: s.coolifyBaseUrl || '',
    tokenHint: s.coolifyTokenEnc ? `••••${s.coolifyTokenHint || ''}` : null,
    warnDays: s.coolifyWarnDays,
    suspendDays: s.coolifySuspendDays,
    mode: s.coolifyMode,
    autoResume: s.coolifyAutoResume,
    dryRun: s.coolifyDryRun,
    publicUrl: s.coolifyPublicUrl || ''
  }
}
