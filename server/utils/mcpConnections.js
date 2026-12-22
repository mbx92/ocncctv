// Periksa layanan yang dipakai OCN. Hanya membaca, memakai endpoint tes yang sama
// dengan Pengaturan → Integrasi.
const CHECK_TIMEOUT_MS = 25_000

const SERVER_STATUS = {
  ok: 'tersambung',
  waiting: 'belum pernah mengambil daftar blokir; pasang baris konfigurasi di proxy Coolify',
  down: 'terputus, lebih dari 5 menit tidak mengambil daftar blokir'
}
const ok = (keterangan, extra) => ({ status: 'ok', keterangan, ...extra })
const failed = (keterangan, extra) => ({ status: 'gagal', keterangan, ...extra })
const notConfigured = (keterangan) => ({ status: 'belum_diatur', keterangan })

export const CONNECTION_CHECKS = {
  async coolify(api) {
    const settings = await api('/api/coolify/settings')
    if (!settings.configured) return notConfigured('URL atau token Coolify belum diisi di Pengaturan → Integrasi')
    const r = await api('/api/coolify/test', { method: 'POST', body: {} })
    if (!r.ok) return failed(r.error, { url: settings.baseUrl })
    return ok('Panel Coolify terhubung', { url: settings.baseUrl, versi: r.version, jumlah_aplikasi: r.applications, latency_ms: r.latencyMs, mode_uji: settings.dryRun })
  },
  async traefik(api) {
    const rows = await api('/api/coolify/servers')
    if (!rows.length) return notConfigured('Belum ada server Traefik yang dipasang di Pengaturan → Integrasi')
    const server = rows.map((s) => ({ nama: s.name, status: s.status, keterangan: SERVER_STATUS[s.status], detik_sejak_terakhir: s.secondsAgo, aplikasi: s.apps, ditangguhkan: s.suspended }))
    const bad = rows.filter((s) => s.status !== 'ok').length
    return bad ? failed(`${bad} dari ${rows.length} server tidak tersambung`, { server }) : ok('Semua server tersambung', { server })
  },
  async minio(api) {
    const r = await api('/api/system/minio-status')
    const info = { endpoint: r.endpoint, bucket: r.bucket, latency_ms: r.latencyMs, jumlah_file: r.fileCount }
    if (!r.reachable) return failed(r.error || 'Tidak terjangkau', info)
    return ok(r.bucketExists ? 'Terhubung' : 'Terhubung, bucket belum ada (dibuat otomatis saat upload pertama)', info)
  },
  async erp(api) {
    const settings = await api('/api/settings')
    try {
      const r = await api('/api/projects/test-erp', { method: 'POST', body: {} })
      return ok('ERP terhubung', { perusahaan: r.companyName, total_proyek: r.totalProjects, latency_ms: r.latencyMs })
    } catch (e) {
      // 400 = URL/key kosong, baik di Pengaturan maupun environment.
      if (e.status === 400 && !(settings.erpSyncBaseUrl && settings.erpSyncApiKeySet)) return notConfigured(e.message)
      throw e
    }
  },
  async katalog(api) {
    const { lastSyncedAt, supplierName } = await api('/api/catalog')
    if (!lastSyncedAt) return notConfigured('Katalog supplier belum pernah disinkronkan')
    return ok('Waktu sinkron terakhir saja; Google Sheet tidak dihubungi', { supplier: supplierName, sinkron_terakhir: lastSyncedAt })
  }
}

function withTimeout(promise, ms) {
  let timer
  const timeout = new Promise((_resolve, reject) => {
    timer = setTimeout(() => reject(new Error(`Tidak menjawab dalam ${Math.round(ms / 1000)} detik`)), ms)
  })
  return Promise.race([promise, timeout]).finally(() => clearTimeout(timer))
}

/** Satu layanan yang gagal tidak menggagalkan pemeriksaan lainnya. */
export async function checkConnections(api, names, timeoutMs = CHECK_TIMEOUT_MS) {
  return Promise.all(
    names.map(async (layanan) => {
      try {
        return { layanan, ...(await withTimeout(CONNECTION_CHECKS[layanan](api), timeoutMs)) }
      } catch (e) {
        return { layanan, status: e.status === 403 ? 'tanpa_izin' : 'gagal', keterangan: e.message }
      }
    })
  )
}
