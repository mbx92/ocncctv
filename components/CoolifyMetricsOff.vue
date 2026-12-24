<script setup>
// Kenapa pemakaian server belum tampil, dan cara menyalakannya di Coolify.
const props = defineProps({ metrics: { type: Object, required: true }, detail: Boolean, dark: Boolean })
const steps = computed(() => (props.metrics.reason === 'mcp'
  ? 'Nyalakan MCP Server di Coolify: Settings, lalu Advanced. Kalau sudah, cek juga di pengaturan Team.'
  : 'Nyalakan di Coolify: Servers, pilih server ini, Metrics, Enable Metrics.'))
</script>

<template>
  <div class="text-xs" :class="[dark ? 'text-ink-300' : 'text-ink-600', detail ? 'rounded-panel bg-ink-50 px-4 py-3 text-sm' : '']">
    <template v-if="metrics.state === 'off'"><b :class="dark ? 'font-semibold text-white' : 'font-semibold text-ink-900'">Metrik belum aktif.</b> {{ steps }}</template>
    <template v-else><b :class="dark ? 'font-semibold text-white' : 'font-semibold text-ink-900'">Metrik tidak terbaca.</b> {{ metrics.message }}</template>
  </div>
</template>
