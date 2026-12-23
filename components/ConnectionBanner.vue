<script setup>
// Koneksi putus saat aplikasi sedang dibuka.
const lostAt = ref('')
const lost = () => { lostAt.value = nowTimeStr() }
const back = () => {
  if (!lostAt.value) return
  lostAt.value = ''
  refreshNuxtData()
}
onMounted(() => {
  if (!navigator.onLine) lost()
  window.addEventListener('offline', lost)
  window.addEventListener('online', back)
})
onUnmounted(() => {
  window.removeEventListener('offline', lost)
  window.removeEventListener('online', back)
})
const nowTimeStr = () => new Date().toLocaleTimeString('id-ID', { hour: '2-digit', minute: '2-digit' }).replace(':', '.')
</script>

<template>
  <div v-if="lostAt" class="app-float z-[92] rounded-card bg-amber-100 px-4 py-3 text-sm text-amber-700 shadow-lg" role="status">
    <p class="font-semibold">Koneksi terputus</p>
    <p>Data terakhir dari pukul {{ lostAt }}. Perubahan belum bisa disimpan.</p>
  </div>
</template>
