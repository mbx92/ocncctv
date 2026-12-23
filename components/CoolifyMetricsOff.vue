<script setup>
// Kenapa pemakaian server belum tampil, dan cara menyalakannya di Coolify.
const props = defineProps({ metrics: { type: Object, required: true }, detail: { type: Boolean, default: false } })
const steps = computed(() => (props.metrics.reason === 'mcp'
  ? 'Nyalakan MCP Server di Coolify: Settings → Advanced. Kalau sudah, cek juga di pengaturan Team.'
  : 'Nyalakan di Coolify: Servers → server ini → Metrics → Enable Metrics.'))
</script>

<template>
  <div class="text-xs text-ink-600" :class="detail ? 'rounded-md bg-ink-50 px-3 py-3 text-sm' : ''">
    <template v-if="metrics.state === 'off'"><b class="font-semibold text-ink-800">Metrik belum aktif.</b> {{ steps }}</template>
    <template v-else><b class="font-semibold text-ink-800">Metrik tidak terbaca.</b> {{ metrics.message }}</template>
  </div>
</template>
