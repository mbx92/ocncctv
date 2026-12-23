<script setup>
import { DISK_WARN_PERCENT, formatBytes } from '~/utils/coolifyMonitor.js'

// Panel detail server: grafik CPU, RAM, dan disk dari Sentinel.
const props = defineProps({
  server: { type: Object, required: true },
  databaseCount: { type: Number, default: null }
})
defineEmits(['close'])
const RANGES = [{ id: '24h', label: '24 jam' }, { id: '7d', label: '7 hari' }]
const range = ref('24h')
const { data: m, pending, error } = useFetch(() => `/api/coolify/metrics/${props.server.uuid}`, { query: { range }, server: false, lazy: true })
const usage = (used, total) => (used !== null && total ? `${formatBytes(used)} dari ${formatBytes(total)}` : '')
</script>

<template>
  <AppDrawer :label="`Detail server ${server.name}`" @close="$emit('close')">
    <template #title>
      <div class="flex items-center gap-2 flex-wrap">
        <h2 class="text-lg font-bold break-words">{{ server.name }}</h2>
        <CoolifyServerBadge :server="server" />
      </div>
      <p class="text-sm text-ink-500">{{ server.apps }} aplikasi<template v-if="databaseCount !== null"> · {{ databaseCount }} database</template></p>
    </template>
    <div class="flex gap-2" role="group" aria-label="Rentang waktu">
      <button v-for="r in RANGES" :key="r.id" type="button" class="rounded-full border px-3 py-1.5 text-xs font-medium" :class="range === r.id ? 'bg-ink-900 border-ink-900 text-white' : 'border-ink-300 text-ink-700 hover:bg-ink-50'" :aria-pressed="range === r.id" @click="range = r.id">{{ r.label }}</button>
    </div>
    <p v-if="error" class="text-sm text-red-700">Grafik gagal dimuat. {{ error.data?.data?.message || error.data?.statusMessage }}</p>
    <p v-else-if="!m" class="text-sm text-ink-500">Membaca metrik dari server…</p>
    <CoolifyMetricsOff v-else-if="m.state !== 'ok'" :metrics="m" detail />
    <div v-else class="space-y-7" :class="pending ? 'opacity-50' : ''">
      <CoolifyMetricChart title="CPU" :points="m.series.cpu" :current="m.current?.cpuPercent ?? null" :days="range === '7d'" />
      <CoolifyMetricChart title="RAM" :points="m.series.memory" :current="m.current?.memoryPercent ?? null" :days="range === '7d'" :note="usage(m.current?.memoryUsed ?? null, m.current?.memoryTotal)" />
      <CoolifyMetricChart title="Disk" :points="m.series.disk" :current="m.current?.diskPercent ?? null" :days="range === '7d'" :limit="DISK_WARN_PERCENT" :note="usage(m.current?.diskUsed ?? null, m.current?.diskTotal)" />
      <p class="rounded-md bg-ink-50 px-3 py-3 text-xs text-ink-600">Diukur oleh Sentinel di server dan dibaca lewat Coolify. Lama riwayat mengikuti pengaturan Sentinel, bawaannya 7 hari.</p>
    </div>
  </AppDrawer>
</template>
