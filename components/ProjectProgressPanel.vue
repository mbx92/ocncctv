<script setup>
// Panel gelap di atas detail proyek: tahap, empat angka, dan dua lingkaran.
const props = defineProps({
  steps: { type: Array, required: true },
  revenue: { type: Number, default: 0 },
  paid: { type: Number, default: 0 },
  remaining: { type: Number, default: 0 },
  profit: { type: Number, default: 0 },
  margin: { type: Number, default: null }
})
const paidPercent = computed(() => (props.revenue > 0 ? Math.min(Math.round((props.paid / props.revenue) * 100), 100) : 0))
const figures = computed(() => [
  { label: 'Nilai proyek', value: formatIDR(props.revenue) },
  { label: 'Sudah dibayar', value: formatIDR(props.paid) },
  { label: 'Sisa', value: formatIDR(props.remaining) },
  { label: props.margin == null ? 'Laba' : `Laba, margin ${props.margin}%`, value: formatIDR(props.profit), bad: props.profit < 0 }
])
const currentIndex = computed(() => props.steps.findIndex((s) => s.state === 'current'))
const stageText = computed(() => {
  if (currentIndex.value < 0) return 'Semua tahap selesai'
  const s = props.steps[currentIndex.value]
  return `Tahap ${currentIndex.value + 1} dari ${props.steps.length}, ${s.label === 'DP masuk' ? 'DP' : s.label}: ${s.note.charAt(0).toLowerCase()}${s.note.slice(1)}`
})
</script>

<template>
  <StagePanel
    :steps="steps" :figures="figures" :outer="paidPercent" :inner="margin || 0" :stage-text="stageText"
    :ring-label="`${paidPercent}% terbayar${margin == null ? '' : `, margin ${margin}%`}`"
  />
</template>
