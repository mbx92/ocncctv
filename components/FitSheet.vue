<script setup>
// Mengecilkan lembar dokumen A4 (794 px) supaya pas dengan lebar wadah di layar.
// Di HP lembarnya sudah cair, dan saat dicetak selalu ukuran asli.
const SHEET = 794
defineProps({ center: { type: Boolean, default: false } })
const box = ref(null)
const zoom = ref(1)
let observer = null

function measure() {
  const width = box.value?.clientWidth || 0
  zoom.value = width && window.matchMedia('(min-width: 640px)').matches ? Math.min(1, width / SHEET) : 1
}
onMounted(() => {
  measure()
  observer = new ResizeObserver(measure)
  observer.observe(box.value)
})
onUnmounted(() => observer?.disconnect())
</script>

<template>
  <div ref="box" class="fit-sheet min-w-0 overflow-hidden">
    <div class="fit-sheet__page" :class="{ 'is-center': center }" :style="{ zoom }"><slot /></div>
  </div>
</template>

<style scoped>
.fit-sheet__page:not(.is-center) :deep(.doc) {
  margin: 0;
}
@media print {
  .fit-sheet {
    overflow: visible;
  }
  .fit-sheet__page {
    zoom: 1 !important;
  }
}
</style>
