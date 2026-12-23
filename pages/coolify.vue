<script setup>
import { ArrowPathIcon, ArrowTopRightOnSquareIcon, MagnifyingGlassIcon } from '@heroicons/vue/24/outline'
import { APP_STATES, BACKUP_STATES, DISK_WARN_PERCENT, attentionItems, formatBytes, formatWhen, isUnbilled } from '~/utils/coolifyMonitor.js'

useHead({ title: 'Server Coolify' })
const route = useRoute()
const router = useRouter()
const authUser = useState('authUser')
const isAdmin = computed(() => authUser.value?.role === 'admin')

// Dibaca langsung dari Coolify, jadi dimuat setelah halaman terbuka.
const { data, pending, error, refresh } = useFetch('/api/coolify/overview', { server: false, lazy: true, immediate: isAdmin.value })
const apps = computed(() => data.value?.apps || [])
const servers = computed(() => data.value?.servers || [])
const databases = computed(() => data.value?.databases || null)
const connected = computed(() => !!data.value?.connected)
const errorText = computed(() => error.value?.data?.data?.message || error.value?.data?.statusMessage || 'Gagal memuat')

// ---------- Pemakaian server ----------
const metrics = ref({})
async function loadMetrics() {
  if (!connected.value) return
  await Promise.all(servers.value.filter((s) => s.reachable !== false).map(async (s) => {
    const m = await $fetch(`/api/coolify/metrics/${s.uuid}`).catch(() => ({ state: 'error', message: 'Gagal memuat' }))
    metrics.value = { ...metrics.value, [s.uuid]: m }
  }))
}
watch(data, loadMetrics)
const meters = (m) => [
  { label: 'CPU', percent: m.current?.cpuPercent ?? null },
  { label: 'RAM', percent: m.current?.memoryPercent ?? null, note: formatBytes(m.current?.memoryUsed) },
  { label: 'Disk', percent: m.current?.diskPercent ?? null, note: formatBytes(m.current?.diskUsed), warnAt: DISK_WARN_PERCENT }
]

// Tindakan di Coolify berjalan di antrean; baca ulang sebentar lagi.
const timers = []
function onChanged({ later } = {}) {
  if (!later) return refresh()
  timers.push(setTimeout(refresh, 4000), setTimeout(refresh, 15000))
}
onBeforeUnmount(() => timers.forEach(clearTimeout))

// ---------- Ringkasan & daftar ----------
const FILTERS = [
  { value: 'all', label: 'Semua', test: () => true },
  { value: 'running', label: 'Berjalan', test: (a) => a.state.key === 'running' },
  { value: 'check', label: 'Perlu dicek', test: (a) => a.state.key === 'check' },
  { value: 'down', label: 'Mati', test: (a) => a.state.key === 'down' },
  { value: 'suspended', label: 'Ditangguhkan', test: (a) => a.state.key === 'suspended' },
  { value: 'unbilled', label: 'Belum ditagih', test: isUnbilled }
]
const counts = computed(() => Object.fromEntries(FILTERS.map((f) => [f.value, apps.value.filter(f.test).length])))
const cards = computed(() => {
  const paid = apps.value.filter((a) => a.state.key === 'down' && a.subscription?.status === 'active').length
  return [
    { id: 'running', label: 'Berjalan', note: `dari ${apps.value.length} aplikasi` },
    { id: 'check', label: 'Perlu dicek', note: 'restarting atau tidak sehat', tone: 'text-amber-700' },
    { id: 'down', label: 'Mati', note: paid ? `${paid} punya langganan aktif` : 'tidak ada yang berlangganan', tone: 'text-red-600' },
    { id: 'unbilled', label: 'Jalan, belum ditagih', note: 'tidak terhubung ke langganan' }
  ]
})
const filter = ref('all')
const search = ref('')
const filtered = computed(() => {
  const q = search.value.trim().toLowerCase()
  const test = FILTERS.find((f) => f.value === filter.value).test
  return apps.value.filter((a) => test(a) && (!q || `${a.name} ${a.domain || ''} ${a.subscription?.customerName || ''}`.toLowerCase().includes(q)))
})
const { page, pageSize, paged, total, totalPages, rangeStart, rangeEnd } = usePagination(filtered)
const listRef = ref(null)
const backupRef = ref(null)
function setFilter(v) {
  filter.value = v
  page.value = 1
}
const scrollTo = (el) => el?.scrollIntoView({ behavior: 'smooth', block: 'start' })

const attention = computed(() => (connected.value ? attentionItems({ apps: apps.value, databases: databases.value || [], servers: servers.value }, metrics.value) : []))
const TONES = { red: 'bg-red-600', amber: 'bg-amber-600', blue: 'bg-accent-600' }
function act(a) {
  if (a.type === 'app') open('app', a.id)
  else if (a.type === 'server') open('server', a.id)
  else if (a.type === 'backup') scrollTo(backupRef.value)
  else if (a.type === 'settings') navigateTo('/settings?tab=integrasi')
  else { setFilter(a.id); scrollTo(listRef.value) }
}
const serverName = (uuid) => servers.value.find((s) => s.uuid === uuid)?.name || null
const place = (...parts) => parts.filter(Boolean).join(' · ')
const badBackups = computed(() => (databases.value || []).filter((d) => ['failed', 'none', 'waiting'].includes(d.backup.state)).length)
const ago = (s) => (s < 90 ? `${s} detik` : s < 5400 ? `${Math.round(s / 60)} menit` : s < 172800 ? `${Math.round(s / 3600)} jam` : `${Math.round(s / 86400)} hari`)
function traefikNote(s) {
  if (!s.traefik) return 'Traefik belum dipasang'
  if (s.traefik.status === 'waiting') return 'Traefik menunggu dipasang'
  return s.traefik.status === 'down' ? `Traefik terputus ${ago(s.traefik.secondsAgo)}` : `Traefik mengambil daftar ${ago(s.traefik.secondsAgo)} lalu`
}

// ---------- Panel samping (alamatnya bisa dibuka ulang) ----------
const openApp = computed(() => apps.value.find((a) => a.uuid === route.query.app) || null)
const openServer = computed(() => servers.value.find((s) => s.uuid === route.query.server) || null)
const open = (kind, id) => router.replace({ query: { [kind]: id } })
const close = () => router.replace({ query: {} })
const appDatabases = computed(() => (openApp.value?.environmentId ? (databases.value || []).filter((d) => d.environmentId === openApp.value.environmentId) : []))
const linking = ref(null)
function onLinked() {
  linking.value = null
  refresh()
}
</script>

<template>
  <div v-if="!isAdmin" class="panel p-8 text-center text-sm text-ink-600">Halaman ini khusus admin.</div>
  <div v-else class="space-y-4">
    <div class="flex items-start justify-between gap-3 flex-wrap">
      <div class="min-w-0">
        <div class="flex items-center gap-2 flex-wrap">
          <h1 class="text-xl font-bold">Server Coolify</h1>
          <span v-if="data?.configured" class="badge" :class="connected ? 'bg-emerald-50 text-emerald-700' : 'bg-red-50 text-red-700'">{{ connected ? 'Terhubung' : 'Terputus' }}</span>
        </div>
        <p class="text-sm text-ink-500">
          <template v-if="data?.configured">{{ place(data.baseUrl.replace(/^https?:\/\//, ''), data.version && `versi ${data.version}`, `dibaca ${formatWhen(data.checkedAt).toLowerCase()}`) }}</template>
          <template v-else>Status aplikasi, backup, dan pemakaian server klien.</template>
        </p>
      </div>
      <div v-if="data?.configured" class="flex gap-2">
        <button type="button" class="btn-secondary" :disabled="pending" @click="refresh()"><ArrowPathIcon class="w-4 h-4" :class="pending ? 'animate-spin' : ''" />{{ pending ? 'Memuat…' : connected ? 'Muat ulang' : 'Coba lagi' }}</button>
        <a :href="data.baseUrl" target="_blank" rel="noopener" class="btn-secondary">Buka Coolify <ArrowTopRightOnSquareIcon class="w-4 h-4" /></a>
      </div>
    </div>

    <div v-if="error" class="panel p-6 text-sm"><p class="font-semibold text-red-700">Halaman gagal dimuat</p><p class="text-ink-600 mt-1">{{ errorText }}</p><button type="button" class="btn-secondary mt-3" @click="refresh()">Coba lagi</button></div>
    <div v-else-if="!data" class="panel p-10 text-center text-sm text-ink-500" role="status">Membaca data dari Coolify…</div>
    <div v-else-if="!data.configured" class="panel p-8 text-center space-y-3">
      <p class="text-sm text-ink-600">Coolify belum dihubungkan. Isi alamat panel dan API token dulu.</p>
      <NuxtLink to="/settings?tab=integrasi" class="btn-primary inline-flex">Buka pengaturan integrasi</NuxtLink>
    </div>

    <template v-else>
      <div v-if="!connected" class="rounded-lg bg-red-50 px-4 py-4 text-sm space-y-1" role="alert">
        <p class="font-semibold text-red-800">{{ data.error }}</p>
        <p class="text-ink-700">Status aplikasi tidak bisa dibaca, jadi daftar di bawah hanya berisi aplikasi yang terhubung ke langganan. Situs klien bisa saja tetap berjalan normal.</p>
        <p class="text-ink-700">Blokir lewat Traefik tetap bekerja karena server mengambil daftarnya langsung dari OCN.</p>
        <NuxtLink to="/settings?tab=integrasi" class="inline-block pt-1 font-semibold text-accent-700 hover:underline">Cek pengaturan Coolify →</NuxtLink>
      </div>
      <div v-else-if="data.warnings?.length" class="rounded-lg bg-amber-50 px-4 py-3 text-sm text-amber-900" role="status">Sebagian data tidak terbaca. {{ data.warnings.join('. ') }}</div>

      <div v-if="connected" class="grid grid-cols-2 lg:grid-cols-4 gap-3">
        <button v-for="c in cards" :key="c.id" type="button" class="panel p-3 sm:p-4 text-left hover:border-ink-300" @click="setFilter(c.id)">
          <span class="block text-sm text-ink-600">{{ c.label }}</span>
          <span class="block text-xl sm:text-2xl font-bold font-mono tabular-nums mt-1" :class="counts[c.id] ? c.tone : ''">{{ counts[c.id] }}</span>
          <span class="block text-xs text-ink-500 mt-1">{{ c.note }}</span>
        </button>
      </div>

      <div class="grid gap-4 grid-cols-[minmax(0,1fr)] lg:grid-cols-[minmax(0,1fr)_340px] items-start">
        <div class="max-lg:contents lg:space-y-4 min-w-0">
          <section ref="listRef" class="panel scroll-mt-20">
            <div class="panel-header flex-wrap gap-2">
              <h2 class="panel-title">Aplikasi</h2>
              <div class="relative w-full sm:w-56">
                <MagnifyingGlassIcon class="w-4 h-4 absolute left-2.5 top-1/2 -translate-y-1/2 text-ink-400" />
                <input v-model="search" class="input pl-8" placeholder="Cari nama atau domain…" aria-label="Cari aplikasi" @input="page = 1" />
              </div>
            </div>
            <div v-if="connected" class="flex gap-2 overflow-x-auto px-4 py-3 border-b border-ink-200">
              <button v-for="f in FILTERS.filter((x) => x.value !== 'suspended' || counts.suspended)" :key="f.value" type="button" class="shrink-0 rounded-full border px-3 py-1 text-xs font-medium" :class="filter === f.value ? 'bg-ink-900 border-ink-900 text-white' : 'border-ink-300 text-ink-700 hover:bg-ink-50'" :aria-pressed="filter === f.value" @click="setFilter(f.value)">{{ f.label }} {{ counts[f.value] }}</button>
            </div>

            <ul class="md:hidden divide-y divide-ink-200">
              <li v-for="a in paged" :key="a.uuid" class="p-4 space-y-1">
                <button type="button" class="w-full flex items-start justify-between gap-2 text-left" @click="open('app', a.uuid)">
                  <span class="font-semibold text-sm [overflow-wrap:anywhere]">{{ a.name }}</span><span class="badge shrink-0" :class="APP_STATES[a.state.key].badge">{{ a.state.label }}</span>
                </button>
                <p class="text-xs text-ink-500 [overflow-wrap:anywhere]">{{ place(a.domain, serverName(a.serverUuid)) || 'Tanpa domain' }}</p>
                <NuxtLink v-if="a.subscription" :to="`/subscriptions/${a.subscription.id}`" class="block text-xs text-ink-700">{{ a.subscription.customerName }}<span v-if="a.subscription.invoice?.lateDays" class="text-red-700"> · telat {{ a.subscription.invoice.lateDays }} hari</span></NuxtLink>
                <span v-else-if="a.own" class="badge bg-ink-100 text-ink-600">Milik sendiri</span>
                <button v-else type="button" class="text-xs font-semibold text-accent-700 py-1" @click="linking = a">+ Hubungkan langganan</button>
              </li>
            </ul>
            <div class="hidden md:block overflow-x-auto">
              <table class="table-std">
                <thead><tr><th>Aplikasi</th><th>Status</th><th>Langganan</th><th></th></tr></thead>
                <tbody>
                  <tr v-for="a in paged" :key="a.uuid">
                    <td><div class="font-medium [overflow-wrap:anywhere]">{{ a.name }}</div><div class="text-xs text-ink-500 [overflow-wrap:anywhere]">{{ place(a.domain, serverName(a.serverUuid)) || 'Tanpa domain' }}</div></td>
                    <td><span class="badge whitespace-nowrap" :class="APP_STATES[a.state.key].badge">{{ a.state.label }}</span><div v-if="a.suspendedMode && a.suspendedMode !== 'stop'" class="text-xs text-ink-500 mt-0.5">aplikasi tetap jalan</div></td>
                    <td>
                      <template v-if="a.subscription"><NuxtLink :to="`/subscriptions/${a.subscription.id}`" class="hover:underline">{{ a.subscription.customerName }}</NuxtLink><div class="text-xs" :class="a.subscription.invoice?.lateDays ? 'text-red-700' : 'text-ink-500'">{{ a.subscription.invoice?.lateDays ? `telat ${a.subscription.invoice.lateDays} hari` : a.subscription.name }}</div></template>
                      <span v-else-if="a.own" class="badge bg-ink-100 text-ink-600">Milik sendiri</span>
                      <button v-else type="button" class="text-xs font-semibold text-accent-700 hover:underline whitespace-nowrap" @click="linking = a">+ Hubungkan langganan</button>
                    </td>
                    <td class="text-right"><button type="button" class="text-xs font-semibold text-accent-700 hover:underline whitespace-nowrap" :aria-label="`Detail ${a.name}`" @click="open('app', a.uuid)">Detail →</button></td>
                  </tr>
                </tbody>
              </table>
            </div>
            <p v-if="!total" class="p-6 text-center text-sm text-ink-500">{{ apps.length ? 'Tidak ada aplikasi yang cocok.' : connected ? 'Belum ada aplikasi di Coolify.' : 'Belum ada aplikasi yang terhubung ke langganan.' }}</p>
            <AppPagination v-if="total" v-model:page="page" v-model:page-size="pageSize" :total="total" :total-pages="totalPages" :range-start="rangeStart" :range-end="rangeEnd" />
          </section>

          <section v-if="connected" ref="backupRef" class="panel scroll-mt-20">
            <div class="panel-header"><h2 class="panel-title">Backup database</h2><span v-if="badBackups" class="text-xs font-semibold text-amber-800">{{ badBackups }} dari {{ databases.length }} perlu dicek</span></div>
            <p v-if="!databases" class="p-6 text-center text-sm text-ink-500">Data database tidak terbaca.</p>
            <p v-else-if="!databases.length" class="p-6 text-center text-sm text-ink-500">Tidak ada database terpisah di Coolify.</p>
            <ul v-else class="divide-y divide-ink-200">
              <li v-for="d in databases" :key="d.uuid" class="px-4 py-3 grid grid-cols-[minmax(0,1fr)_auto] md:grid-cols-[minmax(0,1fr)_9rem_10rem_5rem] gap-x-3 gap-y-1 items-center text-sm">
                <div class="min-w-0"><div class="font-medium [overflow-wrap:anywhere]">{{ d.name }}</div><div class="text-xs text-ink-500">{{ place(d.customerName, d.engine, serverName(d.serverUuid)) }}</div></div>
                <div><span class="badge whitespace-nowrap" :class="BACKUP_STATES[d.backup.state].badge">{{ BACKUP_STATES[d.backup.state].label }}</span></div>
                <div class="text-xs md:text-sm text-ink-700">{{ d.backup.lastSuccessAt ? formatWhen(d.backup.lastSuccessAt) : d.backup.state === 'unsupported' ? '—' : 'Belum pernah berhasil' }}</div>
                <div class="text-xs md:text-sm font-mono tabular-nums text-right text-ink-700">{{ formatBytes(d.backup.size) }}</div>
              </li>
            </ul>
            <p class="px-4 py-3 border-t border-ink-200 text-xs text-ink-500">Waktu dan ukuran dari backup berhasil terakhir. Database di dalam Docker Compose tidak terbaca di sini.</p>
          </section>
        </div>

        <aside class="max-lg:contents lg:space-y-4 min-w-0">
          <section v-if="connected" class="panel max-lg:order-first">
            <div class="panel-header"><h2 class="panel-title">Perlu perhatian</h2><span v-if="attention.length" class="badge bg-amber-50 text-amber-700">{{ attention.length }}</span></div>
            <p v-if="!attention.length" class="p-4 text-sm text-ink-500">Tidak ada masalah.</p>
            <ul v-else class="divide-y divide-ink-200 px-4">
              <li v-for="i in attention" :key="i.key" class="py-3 flex gap-2.5 text-sm">
                <span class="mt-1.5 w-2 h-2 rounded-full shrink-0" :class="TONES[i.tone]" aria-hidden="true"></span>
                <div class="min-w-0"><p class="font-semibold break-words">{{ i.title }}</p><p class="text-xs text-ink-600 break-words">{{ i.at ? `Terakhir berhasil ${formatWhen(i.at)}.` : i.text }}</p><button type="button" class="text-xs font-semibold text-accent-700 hover:underline py-0.5" @click="act(i.action)">{{ i.action.label }}</button></div>
              </li>
            </ul>
          </section>

          <section class="panel">
            <div class="panel-header"><h2 class="panel-title">Server</h2></div>
            <p v-if="!servers.length" class="p-4 text-sm text-ink-500">Belum ada server.</p>
            <ul v-else class="divide-y divide-ink-200 px-4">
              <li v-for="s in servers" :key="s.uuid" class="py-3 space-y-2">
                <div class="flex items-center justify-between gap-2"><span class="font-semibold text-sm [overflow-wrap:anywhere]">{{ s.name }}</span><CoolifyServerBadge :server="s" /></div>
                <template v-if="connected && s.reachable !== false">
                  <p v-if="!metrics[s.uuid]" class="text-xs text-ink-500">Membaca pemakaian…</p>
                  <div v-else-if="metrics[s.uuid].state === 'ok'" class="space-y-1.5"><CoolifyMeter v-for="m in meters(metrics[s.uuid])" :key="m.label" v-bind="m" /></div>
                  <CoolifyMetricsOff v-else :metrics="metrics[s.uuid]" />
                </template>
                <p class="text-xs" :class="s.traefik?.status === 'down' ? 'text-red-700' : 'text-ink-500'">{{ s.apps }} aplikasi · {{ traefikNote(s) }}</p>
                <button v-if="metrics[s.uuid]?.state === 'ok'" type="button" class="text-xs font-semibold text-accent-700 hover:underline" @click="open('server', s.uuid)">Lihat grafik →</button>
              </li>
            </ul>
            <div class="px-4 py-3 border-t border-ink-200"><NuxtLink to="/settings?tab=integrasi" class="text-xs font-semibold text-accent-700 hover:underline">Atur server &amp; Traefik →</NuxtLink></div>
          </section>

          <section class="panel">
            <div class="panel-header"><h2 class="panel-title">Blokir otomatis</h2><span class="badge" :class="data.block.dryRun ? 'bg-amber-50 text-amber-700' : 'bg-emerald-50 text-emerald-700'">{{ data.block.dryRun ? 'Mode uji' : 'Menyala' }}</span></div>
            <div class="p-4 text-sm text-ink-700 space-y-2">
              <p>{{ data.block.suspended }} layanan ditangguhkan, {{ data.block.warning }} dalam masa peringatan. Peringatan H+{{ data.block.warnDays }}, tangguhkan H+{{ data.block.suspendDays }}.</p>
              <p v-if="data.block.dryRun" class="text-xs text-ink-500">Mode uji hanya mencatat. Tidak ada aplikasi yang benar-benar diblokir otomatis.</p>
              <NuxtLink to="/subscriptions" class="inline-block text-xs font-semibold text-accent-700 hover:underline">Buka langganan →</NuxtLink>
            </div>
          </section>
        </aside>
      </div>
    </template>

    <CoolifyAppPanel v-if="openApp" :key="openApp.uuid" :app="openApp" :server-name="serverName(openApp.serverUuid)" :databases="appDatabases" :base-url="data.baseUrl" :connected="connected" @close="close" @changed="onChanged" @link="linking = openApp" />
    <CoolifyServerPanel v-if="openServer" :key="openServer.uuid" :server="openServer" :database-count="databases ? databases.filter((d) => d.serverUuid === openServer.uuid).length : null" @close="close" />
    <CoolifyLinkModal v-if="linking" :app="linking" @close="linking = null" @linked="onLinked" />
  </div>
</template>
