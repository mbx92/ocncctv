<script setup>
import { ChevronDownIcon, CloudIcon, CubeIcon, ServerStackIcon, XMarkIcon } from '@heroicons/vue/24/outline'
import { APP_STATES, DISK_WARN_PERCENT, appTone, formatBytes, formatWhen, serverTone } from '~/utils/coolifyMonitor.js'

// Peta OCN, Coolify, server, lalu aplikasi. Aplikasi baru tampil setelah servernya dibuka.
const props = defineProps({
  apps: { type: Array, required: true },
  servers: { type: Array, required: true },
  databases: { type: Array, default: null },
  metrics: { type: Object, default: () => ({}) },
  connected: Boolean,
  // Aplikasi yang lolos filter & pencarian; sisanya diredupkan.
  matches: { type: Function, default: () => true },
  filtering: Boolean,
  traefikNote: { type: Function, required: true }
})
const emit = defineEmits(['server', 'app', 'list', 'changed'])

const NO_SERVER = 'tanpa-server'
const nodes = computed(() => {
  const known = new Set(props.servers.map((s) => s.uuid))
  const loose = props.apps.filter((a) => !known.has(a.serverUuid))
  const list = props.servers.map((s) => ({ server: s, apps: props.apps.filter((a) => a.serverUuid === s.uuid) }))
  if (loose.length) list.push({ server: { uuid: NO_SERVER, name: 'Server tidak diketahui', reachable: null }, apps: loose })
  return list.map((n) => ({ ...n, ...serverTone(n.server, n.apps), dim: props.filtering && !n.apps.some(props.matches) }))
})

const openId = ref('')
const appId = ref('')
const openNode = computed(() => nodes.value.find((n) => n.server.uuid === openId.value) || null)
const openIndex = computed(() => nodes.value.indexOf(openNode.value))
const app = computed(() => openNode.value?.apps.find((a) => a.uuid === appId.value) || null)
function toggle(id) {
  openId.value = openId.value === id ? '' : id
  appId.value = ''
}
const DOT = { ok: 'bg-green-400', warn: 'bg-amber-400', bad: 'bg-red-500', off: 'bg-ink-500' }
const BORDER = { ok: 'border-ink-700', warn: 'border-amber-400', bad: 'border-red-500', off: 'border-ink-700' }
const LEGEND = [['ok', 'Berjalan'], ['warn', 'Perlu dicek'], ['bad', 'Mati atau ditangguhkan'], ['off', 'Sengaja mati atau tidak diketahui']]

const metric = computed(() => (openNode.value ? props.metrics[openNode.value.server.uuid] : null))
const meters = computed(() => {
  const c = metric.value?.current
  if (metric.value?.state !== 'ok') return []
  return [
    { label: 'CPU', percent: c?.cpuPercent ?? null },
    { label: 'RAM', percent: c?.memoryPercent ?? null, note: formatBytes(c?.memoryUsed) },
    { label: 'Disk', percent: c?.diskPercent ?? null, note: formatBytes(c?.diskUsed), warnAt: DISK_WARN_PERCENT }
  ]
})
const meterText = computed(() => meters.value.filter((m) => m.percent !== null).map((m, i) => `${i && m.label === 'Disk' ? 'disk' : m.label} ${Math.round(m.percent)}%`).join(', '))
const serverFacts = computed(() => {
  const n = openNode.value
  if (!n) return []
  const dbs = (props.databases || []).filter((d) => d.serverUuid === n.server.uuid)
  const failed = dbs.filter((d) => d.backup.state === 'failed').length
  const missing = dbs.filter((d) => ['none', 'waiting'].includes(d.backup.state)).length
  const down = n.apps.filter((a) => a.state.key === 'down' && !a.own).length
  const check = n.apps.filter((a) => a.state.key === 'check').length
  const issue = down ? `, ${down} mati` : check ? `, ${check} perlu dicek` : ''
  return [
    { label: 'Aplikasi', value: `${n.apps.length}${issue}` },
    props.databases && { label: 'Database', value: dbs.length ? `${dbs.length}, ${failed ? `${failed} backup gagal` : missing ? `${missing} belum dibackup` : 'semua aman'}` : 'Tidak ada', tone: failed ? 'text-red-600' : missing ? 'text-amber-700' : '' },
    n.server.uuid !== NO_SERVER && { label: 'Traefik', value: props.traefikNote(n.server).replace(/^Traefik (mengambil daftar )?/, '').replace(/^./, (c) => c.toUpperCase()), tone: n.server.traefik?.status === 'down' ? 'text-red-600' : '' }
  ].filter(Boolean)
})
const appFacts = computed(() => {
  const a = app.value
  if (!a) return []
  const inv = a.subscription?.invoice
  const dbs = a.environmentId ? (props.databases || []).filter((d) => d.environmentId === a.environmentId) : []
  return [
    { label: 'Server', value: openNode.value.server.name },
    { label: 'Langganan', value: a.subscription?.customerName || (a.own ? 'Milik sendiri' : 'Belum terhubung') },
    a.subscription && { label: 'Tagihan', value: !inv ? 'Tidak ada tunggakan' : inv.lateDays ? `Telat ${inv.lateDays} hari` : `Jatuh tempo ${formatDate(inv.dueDate)}`, tone: inv?.lateDays ? 'text-red-600' : '' },
    a.lastDeploy && { label: 'Deploy terakhir', value: `${formatWhen(a.lastDeploy.createdAt)}${a.lastDeploy.status === 'failed' ? ', gagal' : ''}`, tone: a.lastDeploy.status === 'failed' ? 'text-red-600' : '' },
    dbs.length && { label: 'Backup', value: dbs[0].backup.lastSuccessAt ? formatWhen(dbs[0].backup.lastSuccessAt) : 'Belum pernah berhasil', tone: dbs[0].backup.state === 'failed' ? 'text-red-600' : '' }
  ].filter(Boolean)
})
const canStart = computed(() => props.connected && app.value?.state.key === 'down' && !app.value.self && app.value.suspendedMode !== 'stop')
const { busy, run } = useCoolifyAction(() => emit('changed', { later: true }))

const mobile = ref(false)
let mq = null
const sync = () => { mobile.value = !mq.matches }
onMounted(() => {
  mq = window.matchMedia('(min-width: 1024px)')
  sync()
  mq.addEventListener('change', sync)
})
onBeforeUnmount(() => mq?.removeEventListener('change', sync))
</script>

<template>
  <section class="panel-dark p-4 lg:p-6" aria-label="Topologi server">
    <!-- HP dan tablet kecil: daftar yang bisa dibuka -->
    <template v-if="mobile">
      <div class="flex items-center gap-3 pb-4">
        <span class="topo-node"><OcnMark class="h-7 w-7" /><i class="topo-dot" :class="DOT.ok" /></span><b class="font-semibold">OCN</b>
        <span class="h-px w-8 bg-ink-600" />
        <span class="topo-node"><CloudIcon class="h-6 w-6" /><i class="topo-dot" :class="connected ? DOT.ok : DOT.bad" /></span><b class="font-semibold">Coolify</b>
      </div>
      <ul class="divide-y divide-ink-700 border-t border-ink-700">
        <li v-for="n in nodes" :key="n.server.uuid" :class="n.dim ? 'opacity-40' : ''">
          <button type="button" class="flex w-full items-center gap-4 py-4 text-left" :aria-expanded="openId === n.server.uuid" @click="toggle(n.server.uuid)">
            <span class="topo-node"><ServerStackIcon class="h-6 w-6" /><i v-if="n.count" class="topo-count" :class="DOT[n.tone]">{{ n.count }}</i><i v-else class="topo-dot" :class="DOT[n.tone]" /></span>
            <span class="min-w-0 flex-1"><b class="block font-semibold break-words">{{ n.server.name }}</b><span class="block text-sm text-ink-300">{{ n.server.reachable === false ? 'Tidak terjangkau' : `${n.apps.length} aplikasi` }}</span></span>
            <ChevronDownIcon class="h-5 w-5 shrink-0 text-ink-300 transition-transform" :class="openId === n.server.uuid ? '' : '-rotate-90'" />
          </button>
          <div v-if="openId === n.server.uuid" class="pb-5">
            <p v-if="meterText" class="mb-3 text-sm">{{ meterText }}</p>
            <ul class="grid grid-cols-4 gap-x-2 gap-y-4 sm:grid-cols-6">
              <li v-for="a in n.apps" :key="a.uuid" class="min-w-0">
                <button type="button" class="flex w-full flex-col items-center gap-1.5" :class="matches(a) ? '' : 'opacity-40'" :aria-label="`${a.name}, ${a.state.label}`" @click="appId = a.uuid">
                  <span class="topo-app" :class="BORDER[appTone(a)]"><CubeIcon class="h-5 w-5" /><i class="topo-dot" :class="DOT[appTone(a)]" /></span>
                  <span class="w-full truncate text-center text-xs text-ink-300">{{ a.name }}</span>
                </button>
              </li>
            </ul>
            <p v-if="!n.apps.length" class="text-sm text-ink-300">Belum ada aplikasi di server ini.</p>
            <div class="mt-4 flex gap-2">
              <button v-if="metrics[n.server.uuid]?.state === 'ok'" type="button" class="btn-night flex-1" @click="emit('server', n.server.uuid)">Lihat grafik</button>
              <button type="button" class="btn-night flex-1" @click="emit('list', n.server)">Buka daftar</button>
            </div>
          </div>
        </li>
      </ul>
    </template>

    <!-- Desktop: pohon -->
    <template v-else>
      <div class="flex flex-col items-center">
        <div class="relative"><span class="topo-node"><OcnMark class="h-7 w-7" /><i class="topo-dot" :class="DOT.ok" /></span><b class="topo-side">OCN</b></div>
        <span class="h-4 w-px bg-ink-600" />
        <div class="relative"><span class="topo-node"><CloudIcon class="h-6 w-6" /><i class="topo-dot" :class="connected ? DOT.ok : DOT.bad" /></span><b class="topo-side">Coolify</b></div>
        <span v-if="nodes.length" class="h-4 w-px bg-ink-600" />
      </div>
      <p v-if="!nodes.length" class="py-6 text-center text-sm text-ink-300">Belum ada server.</p>
      <div class="overflow-x-auto no-scrollbar">
        <ul class="grid min-w-full" :style="{ gridTemplateColumns: `repeat(${nodes.length}, minmax(8.5rem, 1fr))` }">
          <li v-for="(n, i) in nodes" :key="n.server.uuid" class="relative flex flex-col items-center pt-4">
            <span v-if="i" class="absolute left-0 top-0 h-px w-1/2 bg-ink-600" /><span v-if="i < nodes.length - 1" class="absolute right-0 top-0 h-px w-1/2 bg-ink-600" />
            <span class="absolute left-1/2 top-0 h-4 w-px bg-ink-600" />
            <button type="button" class="group flex flex-col items-center px-2" :class="n.dim ? 'opacity-40' : ''" :aria-expanded="openId === n.server.uuid" @click="toggle(n.server.uuid)">
              <span class="topo-node group-hover:bg-ink-700" :class="openId === n.server.uuid ? '!border-2 !border-accent-400' : ''"><ServerStackIcon class="h-6 w-6" /><i v-if="n.count" class="topo-count" :class="DOT[n.tone]">{{ n.count }}</i><i v-else class="topo-dot" :class="DOT[n.tone]" /></span>
              <b class="mt-2 text-sm font-semibold text-center break-words">{{ n.server.name }}</b>
              <span class="text-xs text-ink-300">{{ n.server.reachable === false ? 'Tidak terjangkau' : `${n.apps.length} aplikasi` }}</span>
            </button>
            <span class="mt-2 h-4 w-px" :class="openId === n.server.uuid ? 'bg-accent-400' : 'bg-transparent'" />
          </li>
        </ul>
        <div v-if="openNode" class="grid items-start gap-5 rounded-card border border-ink-700 p-5" :class="app ? 'grid-cols-[17rem_minmax(0,1fr)_18rem]' : 'grid-cols-[17rem_minmax(0,1fr)]'">
          <div class="rounded-card bg-white p-5 text-ink-900">
            <div class="flex items-start gap-2">
              <div class="min-w-0 flex-1"><h3 class="font-semibold break-words">{{ openNode.server.name }}</h3><CoolifyServerBadge class="mt-1" :server="openNode.server" /></div>
              <button type="button" class="topo-close" aria-label="Tutup server" @click="toggle(openId)"><XMarkIcon class="h-5 w-5" /></button>
            </div>
            <div class="mt-3 space-y-2">
              <template v-if="meters.length">
                <CoolifyMeter v-for="m in meters" :key="m.label" v-bind="m" />
              </template>
              <CoolifyMetricsOff v-else-if="metric" :metrics="metric" />
              <p v-else-if="connected && openNode.server.reachable" class="text-xs text-ink-500">Membaca pemakaian…</p>
            </div>
            <dl class="mt-3 space-y-2 text-sm"><div v-for="f in serverFacts" :key="f.label" class="flex justify-between gap-3"><dt class="text-ink-500">{{ f.label }}</dt><dd class="text-right" :class="f.tone">{{ f.value }}</dd></div></dl>
            <div class="mt-4 grid grid-cols-2 gap-2">
              <button type="button" class="btn-secondary !px-2" :disabled="metric?.state !== 'ok'" @click="emit('server', openId)">Lihat grafik</button>
              <button type="button" class="btn-secondary !px-2" @click="emit('list', openNode.server)">Buka daftar</button>
            </div>
          </div>
          <ul class="grid grid-cols-[repeat(auto-fill,minmax(6.5rem,1fr))] gap-x-2 gap-y-5 pt-2">
            <li v-for="a in openNode.apps" :key="a.uuid" class="min-w-0">
              <button type="button" class="group flex w-full flex-col items-center gap-2" :class="matches(a) ? '' : 'opacity-40'" :aria-label="`${a.name}, ${a.state.label}`" :aria-pressed="appId === a.uuid" @click="appId = appId === a.uuid ? '' : a.uuid">
                <span class="topo-app group-hover:bg-ink-700" :class="appId === a.uuid ? 'border-accent-400' : BORDER[appTone(a)]"><CubeIcon class="h-5 w-5" /><i class="topo-dot" :class="DOT[appTone(a)]" /></span>
                <span class="w-full truncate text-center text-xs text-ink-300" :title="a.name">{{ a.name }}</span>
              </button>
            </li>
            <li v-if="!openNode.apps.length" class="col-span-full text-sm text-ink-300">Belum ada aplikasi di server ini.</li>
          </ul>
          <div v-if="app" class="rounded-card bg-white p-5 text-ink-900">
            <div class="flex items-start gap-2">
              <div class="min-w-0 flex-1">
                <h3 class="font-semibold [overflow-wrap:anywhere]">{{ app.name }} <span class="badge ml-1" :class="APP_STATES[app.state.key].badge">{{ app.state.label }}</span></h3>
                <a v-if="app.url" :href="app.url" target="_blank" rel="noopener" class="text-sm text-accent-500 hover:text-accent-700 [overflow-wrap:anywhere]">{{ app.domain }}</a>
              </div>
              <button type="button" class="topo-close" aria-label="Tutup aplikasi" @click="appId = ''"><XMarkIcon class="h-5 w-5" /></button>
            </div>
            <dl class="mt-3 space-y-2 text-sm"><div v-for="f in appFacts" :key="f.label" class="flex justify-between gap-3"><dt class="shrink-0 text-ink-500">{{ f.label }}</dt><dd class="text-right break-words min-w-0" :class="f.tone">{{ f.value }}</dd></div></dl>
            <div class="mt-4 flex gap-2 [&>*]:flex-1">
              <button v-if="canStart" type="button" class="btn-primary !px-2" :disabled="!!busy" @click="run(app, 'start')">{{ busy ? 'Mengirim…' : 'Nyalakan' }}</button>
              <button type="button" class="btn-secondary !px-2" @click="emit('app', app.uuid)">Detail lengkap</button>
            </div>
          </div>
        </div>
      </div>
    </template>

    <div class="mt-4 flex flex-wrap items-center gap-x-4 gap-y-1.5 text-xs text-ink-300">
      <p class="w-full lg:mr-auto lg:w-auto">{{ openNode ? 'Pilih aplikasi untuk melihat rincian' : 'Pilih server untuk melihat aplikasinya' }}</p>
      <span v-for="[tone, label] in LEGEND" :key="tone" class="flex items-center gap-1.5"><i class="h-2 w-2 rounded-full" :class="DOT[tone]" />{{ label }}</span>
    </div>

    <AppModal v-if="mobile && app" :title="app.name" @close="appId = ''">
      <span class="badge" :class="APP_STATES[app.state.key].badge">{{ app.state.label }}</span>
      <a v-if="app.url" :href="app.url" target="_blank" rel="noopener" class="mt-3 block text-sm text-accent-500 [overflow-wrap:anywhere]">{{ app.domain }}</a>
      <dl class="mt-4 space-y-3 text-sm"><div v-for="f in appFacts" :key="f.label" class="flex justify-between gap-3"><dt class="shrink-0 text-ink-500">{{ f.label }}</dt><dd class="text-right break-words min-w-0" :class="f.tone">{{ f.value }}</dd></div></dl>
      <div class="mt-5 flex gap-2 [&>*]:flex-1">
        <button v-if="canStart" type="button" class="btn-primary" :disabled="!!busy" @click="run(app, 'start')">{{ busy ? 'Mengirim…' : 'Nyalakan' }}</button>
        <button type="button" class="btn-secondary" @click="emit('app', app.uuid); appId = ''">Detail lengkap</button>
      </div>
    </AppModal>
  </section>
</template>

<style scoped>
.topo-node { @apply relative grid h-12 w-12 shrink-0 place-items-center rounded-2xl border border-ink-700 bg-ink-800; }
.topo-app { @apply relative grid h-11 w-11 place-items-center rounded-xl border-2 bg-ink-800; }
.topo-dot { @apply absolute -right-1 -top-1 h-2.5 w-2.5 rounded-full; }
.topo-count { @apply absolute -right-2 -top-2 grid h-5 min-w-5 place-items-center rounded-full px-1 text-xs font-semibold not-italic text-ink-900; }
.topo-side { @apply absolute left-full top-1/2 ml-3 -translate-y-1/2 font-semibold; }
.topo-close { @apply -mr-1 -mt-1 grid h-8 w-8 shrink-0 place-items-center rounded-lg text-ink-500 hover:bg-ink-100 hover:text-ink-900; }
</style>
