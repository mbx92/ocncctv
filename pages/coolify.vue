<script setup>
import { ArrowPathIcon, ArrowTopRightOnSquareIcon, Cog6ToothIcon, MagnifyingGlassIcon, ServerStackIcon } from '@heroicons/vue/24/outline'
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
const shownFilters = computed(() => FILTERS.filter((f) => ['all', 'running'].includes(f.value) || counts.value[f.value] || filter.value === f.value))
const backed = computed(() => {
  const list = (databases.value || []).filter((d) => d.backup.state !== 'unsupported')
  return { total: list.length, ok: list.filter((d) => ['ok', 'running'].includes(d.backup.state)).length }
})
const share = (n, of) => (of ? (n / of) * 100 : 0)

const view = computed({
  get: () => (route.query.tampilan === 'topologi' ? 'topologi' : 'daftar'),
  set: (v) => router.replace({ query: v === 'topologi' ? { tampilan: v } : {} })
})
const filter = ref('all')
const search = ref('')
function matches(a) {
  const q = search.value.trim().toLowerCase()
  return FILTERS.find((f) => f.value === filter.value).test(a) && (!q || `${a.name} ${a.domain || ''} ${serverName(a.serverUuid) || ''} ${a.subscription?.customerName || ''}`.toLowerCase().includes(q))
}
const filtered = computed(() => apps.value.filter(matches))
const { page, pageSize, paged, total, totalPages, rangeStart, rangeEnd } = usePagination(filtered)
const listRef = ref(null)
const backupRef = ref(null)
function setFilter(v) {
  filter.value = v
  page.value = 1
}
// Dari topologi, pindah dulu ke daftar supaya bagiannya ada.
async function showInList(el) {
  if (view.value !== 'daftar') {
    await router.replace({ query: {} })
    await nextTick()
  }
  el.value?.scrollIntoView({ behavior: 'smooth', block: 'start' })
}
function listServer(s) {
  setFilter('all')
  search.value = s.name
  showInList(listRef)
}

const attention = computed(() => (connected.value ? attentionItems({ apps: apps.value, databases: databases.value || [], servers: servers.value }, metrics.value) : []))
const ENGINES = { postgresql: 'PostgreSQL', mysql: 'MySQL', mariadb: 'MariaDB', mongodb: 'MongoDB', clickhouse: 'ClickHouse', redis: 'Redis', sqlite: 'SQLite' }
function act(a) {
  if (a.type === 'app') open('app', a.id)
  else if (a.type === 'server') open('server', a.id)
  else if (a.type === 'backup') showInList(backupRef)
  else if (a.type === 'settings') navigateTo('/settings?tab=integrasi')
  else { setFilter(a.id); search.value = ''; showInList(listRef) }
}
const serverName = (uuid) => servers.value.find((s) => s.uuid === uuid)?.name || null
const place = (...parts) => parts.filter(Boolean).join(', ')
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
const base = () => (route.query.tampilan ? { tampilan: route.query.tampilan } : {})
const open = (kind, id) => router.replace({ query: { ...base(), [kind]: id } })
const close = () => router.replace({ query: base() })
const appDatabases = computed(() => (openApp.value?.environmentId ? (databases.value || []).filter((d) => d.environmentId === openApp.value.environmentId) : []))
const linking = ref(null)
const menuItems = computed(() => [
  { label: 'Muat ulang', icon: ArrowPathIcon, disabled: pending.value, onClick: () => refresh() },
  { label: 'Buka Coolify', icon: ArrowTopRightOnSquareIcon, onClick: () => window.open(data.value.baseUrl, '_blank', 'noopener') },
  { label: 'Pengaturan integrasi', icon: Cog6ToothIcon, to: '/settings?tab=integrasi' }
])
function onLinked() {
  linking.value = null
  refresh()
}
</script>

<template>
  <div v-if="!isAdmin" class="panel p-8 text-center text-sm text-ink-600">Halaman ini khusus admin.</div>
  <div v-else class="space-y-3 md:space-y-4">
    <div class="flex flex-wrap items-start justify-between gap-3">
      <div class="min-w-0 max-md:flex-1">
        <h1 class="page-title">Server Coolify</h1>
        <p class="mt-0.5 text-sm text-ink-500">
          <template v-if="data?.configured">{{ place(data.baseUrl.replace(/^https?:\/\//, ''), data.version && `versi ${data.version}`, `${connected ? 'dibaca' : 'dicoba'} ${formatWhen(data.checkedAt).toLowerCase()}`) }}
            <span class="badge ml-1" :class="connected ? 'bg-green-100 text-green-700' : 'bg-red-100 text-red-700'">{{ connected ? 'Terhubung' : 'Terputus' }}</span></template>
          <template v-else>Status aplikasi, backup, dan pemakaian server klien</template>
        </p>
      </div>
      <template v-if="data?.configured">
        <RowMenu class="md:hidden" :items="menuItems" label="Aksi Server Coolify" />
        <div class="flex w-full flex-wrap gap-2 md:w-auto">
          <div v-if="connected" class="tab-bar !h-10 max-md:w-full max-md:[&>*]:flex-1 max-md:[&>*]:justify-center" role="group" aria-label="Tampilan">
            <button v-for="v in [['daftar', 'Daftar'], ['topologi', 'Topologi']]" :key="v[0]" type="button" class="tab" :class="view === v[0] ? 'tab--active' : ''" :aria-pressed="view === v[0]" @click="view = v[0]">{{ v[1] }}</button>
          </div>
          <button type="button" :class="connected ? 'btn-secondary max-md:hidden' : 'btn-primary max-md:flex-1'" :disabled="pending" @click="refresh()"><ArrowPathIcon :class="pending ? 'animate-spin' : ''" />{{ pending ? 'Memuat…' : connected ? 'Muat ulang' : 'Coba lagi' }}</button>
          <a v-if="connected" :href="data.baseUrl" target="_blank" rel="noopener" class="btn-secondary max-md:hidden"><ArrowTopRightOnSquareIcon />Buka Coolify</a>
          <NuxtLink v-else to="/settings?tab=integrasi" class="btn-secondary max-md:flex-1"><Cog6ToothIcon />Cek pengaturan</NuxtLink>
        </div>
      </template>
    </div>

    <div v-if="error" class="panel px-4 py-10 text-center text-sm" role="alert"><p class="font-semibold">Halaman gagal dimuat</p><p class="mt-1 text-ink-500">{{ errorText }}</p><button type="button" class="btn-secondary mt-4" @click="refresh()"><ArrowPathIcon />Coba lagi</button></div>
    <div v-else-if="!data" class="space-y-3 md:space-y-4" role="status">
      <span class="sr-only">Membaca data dari Coolify…</span>
      <div class="panel-dark h-48 animate-pulse" /><div class="panel h-72 animate-pulse" />
    </div>
    <div v-else-if="!data.configured" class="panel grid place-items-center px-6 py-20 text-center">
      <ServerStackIcon class="h-9 w-9 text-ink-400" />
      <h2 class="panel-title mt-3">Coolify belum dihubungkan</h2>
      <p class="mt-1 max-w-sm text-sm text-ink-500">Isi alamat panel dan API token dulu. Setelah itu semua aplikasi klien, backup, dan servernya tampil di sini.</p>
      <NuxtLink to="/settings?tab=integrasi" class="btn-primary mt-4"><Cog6ToothIcon />Buka pengaturan integrasi</NuxtLink>
    </div>

    <template v-else>
      <div v-if="!connected" class="rounded-card bg-red-100 px-5 py-4 text-sm" role="alert">
        <p class="font-semibold text-red-700">{{ data.error }}</p>
        <p class="mt-1">Status aplikasi tidak terbaca, jadi daftar ini hanya berisi aplikasi yang terhubung ke langganan. Situs klien bisa saja tetap berjalan normal.</p>
        <p class="mt-1">Blokir lewat Traefik tetap bekerja karena server mengambil daftarnya langsung dari OCN.</p>
      </div>
      <div v-else-if="data.warnings?.length" class="rounded-card bg-amber-100 px-5 py-4 text-sm text-amber-800" role="status">Sebagian data tidak terbaca. {{ data.warnings.join('. ') }}</div>

      <section v-if="connected && view === 'daftar'" class="panel-dark grid gap-6 p-5 md:p-7 lg:grid-cols-[auto_minmax(0,1fr)] lg:gap-10" aria-label="Ringkasan server">
        <div class="flex items-center gap-4">
          <DualRing :outer="share(counts.running, apps.length)" :inner="backed.total ? share(backed.ok, backed.total) : null" :label="`${counts.running} dari ${apps.length} aplikasi berjalan, ${backed.ok} dari ${backed.total} database aman`">
            <span class="block text-xl font-semibold tracking-[-0.02em]">{{ counts.running }}/{{ apps.length }}</span><span class="block text-xs text-ink-300">berjalan</span>
          </DualRing>
          <dl class="space-y-3 text-sm">
            <div class="flex gap-2"><span class="mt-1.5 h-2 w-2 shrink-0 rounded-full bg-accent-400" /><div><dt class="text-ink-300">Aplikasi berjalan</dt><dd class="font-semibold">{{ counts.running }} dari {{ apps.length }}</dd></div></div>
            <div v-if="backed.total" class="flex gap-2"><span class="mt-1.5 h-2 w-2 shrink-0 rounded-full bg-green-400" /><div><dt class="text-ink-300">Backup aman</dt><dd class="font-semibold">{{ backed.ok }} dari {{ backed.total }}</dd></div></div>
          </dl>
        </div>
        <ul class="grid min-w-0 content-center gap-x-8 gap-y-6" :class="servers.length > 1 ? 'md:grid-cols-2' : ''">
          <li v-for="s in servers" :key="s.uuid" class="min-w-0">
            <div class="flex items-baseline justify-between gap-3">
              <h2 class="font-semibold break-words min-w-0">{{ s.name }}</h2>
              <button v-if="metrics[s.uuid]?.state === 'ok'" type="button" class="shrink-0 text-sm font-medium text-accent-400 hover:text-accent-300" :aria-label="`Lihat grafik ${s.name}`" @click="open('server', s.uuid)">Lihat grafik</button>
              <CoolifyServerBadge v-else-if="s.reachable === false" :server="s" />
            </div>
            <div v-if="s.reachable !== false" class="mt-2.5">
              <p v-if="!metrics[s.uuid]" class="text-xs text-ink-300">Membaca pemakaian…</p>
              <div v-else-if="metrics[s.uuid].state === 'ok'" class="space-y-2"><CoolifyMeter v-for="m in meters(metrics[s.uuid])" :key="m.label" v-bind="m" dark /></div>
              <CoolifyMetricsOff v-else :metrics="metrics[s.uuid]" dark />
            </div>
            <p class="mt-2.5 text-xs" :class="s.traefik?.status === 'down' ? 'text-red-300' : 'text-ink-300'">{{ s.apps }} aplikasi. {{ traefikNote(s) }}</p>
          </li>
          <li v-if="!servers.length" class="text-sm text-ink-300">Belum ada server.</li>
        </ul>
      </section>

      <div v-if="connected" ref="listRef" class="flex scroll-mt-20 flex-col gap-2 lg:flex-row lg:items-center lg:justify-between">
        <div class="tab-bar max-lg:order-last" role="group" aria-label="Status aplikasi">
          <button v-for="f in shownFilters" :key="f.value" type="button" class="tab" :class="filter === f.value ? 'tab--active' : ''" :aria-pressed="filter === f.value" @click="setFilter(f.value)">{{ f.label }} <span class="text-xs font-medium" :class="filter === f.value ? 'text-accent-500' : 'text-ink-500'">{{ counts[f.value] }}</span></button>
        </div>
        <div class="relative w-full lg:w-60">
          <MagnifyingGlassIcon class="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-ink-400" />
          <input v-model="search" type="search" class="input pl-9" placeholder="Nama, domain, klien" aria-label="Cari aplikasi" autocomplete="off" @input="page = 1" />
        </div>
      </div>

      <CoolifyTopology v-if="connected && view === 'topologi'" :apps="apps" :servers="servers" :databases="databases" :metrics="metrics" :connected="connected" :matches="matches" :filtering="filter !== 'all' || !!search.trim()" :traefik-note="traefikNote" @server="open('server', $event)" @app="open('app', $event)" @list="listServer" @changed="onChanged" />

      <div class="grid grid-cols-[minmax(0,1fr)] items-start gap-3 md:gap-4 lg:grid-cols-[minmax(0,1fr)_21.25rem]">
        <div v-if="view === 'daftar' || !connected" class="max-lg:contents min-w-0 lg:space-y-4">
          <section class="panel overflow-hidden">
            <h2 class="panel-title px-4 pt-4 md:sr-only">Aplikasi</h2>
            <ul class="divide-y divide-ink-200 px-4 md:hidden">
              <li v-for="a in paged" :key="a.uuid" class="py-3.5">
                <button type="button" class="flex w-full items-start justify-between gap-2 text-left" @click="open('app', a.uuid)">
                  <span class="min-w-0"><span class="block text-sm font-semibold [overflow-wrap:anywhere]">{{ a.name }}</span><span class="block text-xs text-ink-500 [overflow-wrap:anywhere]">{{ place(a.domain, serverName(a.serverUuid)) || 'Tanpa domain' }}</span></span>
                  <span class="badge shrink-0" :class="APP_STATES[a.state.key].badge">{{ a.state.label }}</span>
                </button>
                <NuxtLink v-if="a.subscription" :to="`/subscriptions/${a.subscription.id}`" class="mt-1 block text-xs">{{ a.subscription.customerName }} <span :class="a.subscription.invoice?.lateDays ? 'text-red-600' : 'text-ink-500'">{{ a.subscription.invoice?.lateDays ? `telat ${a.subscription.invoice.lateDays} hari` : a.subscription.name }}</span></NuxtLink>
                <span v-else-if="a.own" class="badge mt-1 bg-ink-50 text-ink-600">Milik sendiri</span>
                <button v-else type="button" class="link-action mt-1 py-1" @click="linking = a">Hubungkan langganan</button>
              </li>
            </ul>
            <div class="hidden overflow-x-auto md:block">
              <table class="table-std table-roomy">
                <thead><tr><th>Aplikasi</th><th>Status</th><th>Langganan</th><th><span class="sr-only">Aksi</span></th></tr></thead>
                <tbody>
                  <tr v-for="a in paged" :key="a.uuid" class="hover:bg-ink-50/60">
                    <td><p class="font-medium [overflow-wrap:anywhere]">{{ a.name }}</p><p class="text-xs text-ink-500 [overflow-wrap:anywhere]">{{ place(a.domain, serverName(a.serverUuid)) || 'Tanpa domain' }}</p></td>
                    <td><span class="badge whitespace-nowrap" :class="APP_STATES[a.state.key].badge">{{ a.state.label }}</span><p v-if="a.suspendedMode && a.suspendedMode !== 'stop'" class="mt-0.5 text-xs text-ink-500">aplikasi tetap jalan</p></td>
                    <td>
                      <template v-if="a.subscription"><NuxtLink :to="`/subscriptions/${a.subscription.id}`" class="font-medium hover:text-accent-600">{{ a.subscription.customerName }}</NuxtLink><p class="text-xs" :class="a.subscription.invoice?.lateDays ? 'text-red-600' : 'text-ink-500'">{{ a.subscription.invoice?.lateDays ? `telat ${a.subscription.invoice.lateDays} hari` : a.subscription.name }}</p></template>
                      <span v-else-if="a.own" class="badge bg-ink-50 text-ink-600">Milik sendiri</span>
                      <button v-else type="button" class="link-action" @click="linking = a">Hubungkan langganan</button>
                    </td>
                    <td class="!py-1.5 text-right"><button type="button" class="btn-secondary" :aria-label="`Detail ${a.name}`" @click="open('app', a.uuid)">Detail</button></td>
                  </tr>
                </tbody>
              </table>
            </div>
            <p v-if="!total" class="px-4 py-10 text-center text-sm text-ink-500">{{ apps.length ? 'Tidak ada aplikasi yang cocok.' : connected ? 'Belum ada aplikasi di Coolify.' : 'Belum ada aplikasi yang terhubung ke langganan.' }}</p>
            <AppPagination v-if="total" v-model:page="page" v-model:page-size="pageSize" :total="total" :total-pages="totalPages" :range-start="rangeStart" :range-end="rangeEnd" />
          </section>

          <section v-if="connected" ref="backupRef" class="panel scroll-mt-20 overflow-hidden">
            <div class="flex items-baseline justify-between gap-3 px-4 pt-4 md:px-6 md:pt-6"><h2 class="panel-title">Backup database</h2><span v-if="badBackups" class="text-sm text-amber-700">{{ badBackups }} dari {{ databases.length }} perlu dicek</span></div>
            <p v-if="!databases" class="px-4 py-8 text-center text-sm text-ink-500">Data database tidak terbaca.</p>
            <p v-else-if="!databases.length" class="px-4 py-8 text-center text-sm text-ink-500">Tidak ada database terpisah di Coolify.</p>
            <template v-else>
              <ul class="mt-1 divide-y divide-ink-200 px-4 md:hidden">
                <li v-for="d in databases" :key="d.uuid" class="flex items-start justify-between gap-3 py-3.5">
                  <div class="min-w-0"><p class="text-sm font-semibold [overflow-wrap:anywhere]">{{ d.name }}</p><p class="text-xs text-ink-500">{{ d.backup.lastSuccessAt ? place(formatWhen(d.backup.lastSuccessAt), d.backup.size && formatBytes(d.backup.size)) : 'Belum pernah berhasil' }}</p></div>
                  <span class="badge shrink-0" :class="BACKUP_STATES[d.backup.state].badge">{{ BACKUP_STATES[d.backup.state].label }}</span>
                </li>
              </ul>
              <table class="table-std table-roomy mt-1 hidden md:table">
                <thead><tr><th>Database</th><th>Status</th><th>Terakhir berhasil</th><th class="text-right !pr-6">Ukuran</th></tr></thead>
                <tbody>
                  <tr v-for="d in databases" :key="d.uuid">
                    <td><p class="font-medium [overflow-wrap:anywhere]">{{ d.name }}</p><p class="text-xs text-ink-500">{{ place(d.customerName, ENGINES[d.engine] || d.engine) }}</p></td>
                    <td><span class="badge whitespace-nowrap" :class="BACKUP_STATES[d.backup.state].badge">{{ BACKUP_STATES[d.backup.state].label }}</span></td>
                    <td class="whitespace-nowrap">{{ d.backup.lastSuccessAt ? formatWhen(d.backup.lastSuccessAt) : d.backup.state === 'unsupported' ? '–' : 'Belum pernah' }}</td>
                    <td class="num !pr-6">{{ d.backup.size ? formatBytes(d.backup.size) : '–' }}</td>
                  </tr>
                </tbody>
              </table>
            </template>
            <p class="border-t border-ink-200 px-4 py-3 text-xs text-ink-500 md:px-6">Waktu dan ukuran dari backup berhasil terakhir. Database di dalam Docker Compose tidak terbaca di sini.</p>
          </section>
        </div>

        <section v-if="connected && view === 'topologi'" class="panel p-5 md:p-6"><CoolifyAttention :items="attention" @act="act" /></section>

        <aside class="max-lg:contents min-w-0 lg:space-y-4">
          <section v-if="connected && view === 'daftar'" class="panel p-5 max-lg:order-first"><CoolifyAttention :items="attention" @act="act" /></section>
          <section v-if="!connected" class="panel p-5">
            <div class="flex items-baseline justify-between gap-3"><h2 class="panel-title">Server</h2><NuxtLink to="/settings?tab=integrasi" class="link-action">Atur server</NuxtLink></div>
            <p v-if="!servers.length" class="mt-2 text-sm text-ink-500">Belum ada server.</p>
            <ul v-else class="mt-1 divide-y divide-ink-200">
              <li v-for="s in servers" :key="s.uuid" class="flex items-start justify-between gap-3 py-3 text-sm"><div class="min-w-0"><p class="font-semibold break-words">{{ s.name }}</p><p class="text-xs" :class="s.traefik?.status === 'down' ? 'text-red-600' : 'text-ink-500'">{{ traefikNote(s) }}</p></div><CoolifyServerBadge class="shrink-0" :server="s" /></li>
            </ul>
          </section>
          <section class="panel p-5">
            <div class="flex items-baseline justify-between gap-3"><h2 class="panel-title">Blokir otomatis</h2><NuxtLink to="/subscriptions" class="link-action">Buka langganan</NuxtLink></div>
            <dl class="mt-3 space-y-2.5 text-sm [&>div]:flex [&>div]:justify-between [&>div]:gap-3 [&_dt]:text-ink-500 [&_dd]:font-medium">
              <div><dt>Status</dt><dd><span class="badge" :class="data.block.dryRun ? 'bg-amber-100 text-amber-700' : 'bg-green-100 text-green-700'">{{ data.block.dryRun ? 'Mode uji' : 'Menyala' }}</span></dd></div>
              <div><dt>Ditangguhkan</dt><dd>{{ data.block.suspended ? `${data.block.suspended} layanan` : 'Tidak ada' }}</dd></div>
              <div><dt>Masa peringatan</dt><dd>{{ data.block.warning ? `${data.block.warning} layanan` : 'Tidak ada' }}</dd></div>
              <div><dt>Peringatan</dt><dd>H+{{ data.block.warnDays }}</dd></div>
              <div><dt>Tangguhkan</dt><dd>H+{{ data.block.suspendDays }}</dd></div>
            </dl>
            <p v-if="data.block.dryRun" class="mt-3 text-xs text-ink-500">Mode uji hanya mencatat. Tidak ada aplikasi yang benar-benar diblokir otomatis.</p>
          </section>
        </aside>
      </div>
    </template>

    <CoolifyAppPanel v-if="openApp" :key="openApp.uuid" :app="openApp" :server-name="serverName(openApp.serverUuid)" :databases="appDatabases" :base-url="data.baseUrl" :connected="connected" @close="close" @changed="onChanged" @link="linking = openApp" />
    <CoolifyServerPanel v-if="openServer" :key="openServer.uuid" :server="openServer" :database-count="databases ? databases.filter((d) => d.serverUuid === openServer.uuid).length : null" @close="close" />
    <CoolifyLinkModal v-if="linking" :app="linking" @close="linking = null" @linked="onLinked" />
  </div>
</template>
