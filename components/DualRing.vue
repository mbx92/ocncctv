<script setup>
// Dua lingkaran di panel gelap: luar biru, dalam hijau. 100% berarti penuh.
const props = defineProps({
  outer: { type: Number, default: 0 },
  // null = satu lingkaran saja
  inner: { type: Number, default: 0 },
  size: { type: Number, default: 168 },
  label: { type: String, default: '' }
})
const clamp = (v) => Math.min(Math.max(Number(v) || 0, 0), 100)
const rings = computed(() => [
  { r: 75.5, value: clamp(props.outer), class: 'stroke-accent-400' },
  { r: 50.5, value: clamp(props.inner), class: 'stroke-emerald-400' }
].filter((ring, i) => i === 0 || props.inner !== null).map((ring) => ({ ...ring, length: 2 * Math.PI * ring.r })))
</script>

<template>
  <div class="relative grid place-items-center shrink-0" :style="{ width: `${size}px`, height: `${size}px` }" role="img" :aria-label="label">
    <svg viewBox="0 0 168 168" class="w-full h-full -rotate-45" aria-hidden="true">
      <template v-for="ring in rings" :key="ring.r">
        <circle cx="84" cy="84" :r="ring.r" fill="none" stroke-width="17" class="stroke-ink-700" />
        <circle v-if="ring.value > 0" cx="84" cy="84" :r="ring.r" fill="none" stroke-width="17" :class="ring.class" :stroke-dasharray="`${(ring.length * ring.value) / 100} ${ring.length}`" />
      </template>
    </svg>
    <div class="absolute inset-0 grid place-items-center text-center"><div><slot /></div></div>
  </div>
</template>
