<script setup>
defineProps({ server: { type: Object, required: true } })
</script>

<template>
  <span class="badge" :class="server.reachable === false ? 'bg-red-100 text-red-700' : server.reachable ? 'bg-emerald-100 text-emerald-700' : 'bg-ink-200 text-ink-600'">{{ server.reachable === false ? 'Tidak terjangkau' : server.reachable ? 'Tersambung' : 'Tidak diketahui' }}</span>
</template>
