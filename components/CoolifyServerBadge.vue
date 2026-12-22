<script setup>
defineProps({ server: { type: Object, required: true } })
</script>

<template>
  <span class="badge" :class="server.reachable === false ? 'bg-red-50 text-red-700' : server.reachable ? 'bg-emerald-50 text-emerald-700' : 'bg-ink-100 text-ink-600'">{{ server.reachable === false ? 'Tidak terjangkau' : server.reachable ? 'Tersambung' : 'Tidak diketahui' }}</span>
</template>
