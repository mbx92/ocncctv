<script setup>
// Lingkaran persentase: 100% berarti penuh.
const props = defineProps({
  percent: { type: Number, default: 0 },
  size: { type: Number, default: 40 },
  stroke: { type: Number, default: 6 },
  label: { type: String, default: '' }
})
const r = computed(() => (props.size - props.stroke) / 2)
const length = computed(() => 2 * Math.PI * r.value)
const value = computed(() => Math.min(Math.max(props.percent || 0, 0), 100))
</script>

<template>
  <span class="relative inline-grid place-items-center shrink-0" :style="{ width: `${size}px`, height: `${size}px` }" role="img" :aria-label="label || `${Math.round(value)}%`">
    <svg :width="size" :height="size" class="-rotate-90" aria-hidden="true">
      <circle :cx="size / 2" :cy="size / 2" :r="r" fill="none" class="stroke-ink-200" :stroke-width="stroke" />
      <circle v-if="value > 0" :cx="size / 2" :cy="size / 2" :r="r" fill="none" class="stroke-accent-500" :stroke-width="stroke" :stroke-dasharray="`${(length * value) / 100} ${length}`" />
    </svg>
    <span class="absolute inset-0 grid place-items-center text-center"><slot /></span>
  </span>
</template>
