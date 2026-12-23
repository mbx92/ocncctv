<script setup>
// Bidang tanda tangan 320 x 120; hasilnya jalur SVG "M10 20L11 21…".
const path = defineModel({ type: String, default: '' })
const props = defineProps({ invalid: { type: Boolean, default: false } })
const box = ref(null)
let last = null

function point(e) {
  const r = box.value.getBoundingClientRect()
  const clamp = (v, max) => Math.min(Math.max(v, 0), max).toFixed(1)
  return [clamp(((e.clientX - r.left) / r.width) * 320, 320), clamp(((e.clientY - r.top) / r.height) * 120, 120)]
}
function start(e) {
  if (e.button) return
  box.value.setPointerCapture(e.pointerId)
  last = point(e)
  path.value += `M${last.join(' ')}`
}
function move(e) {
  if (!last || path.value.length > 19000) return
  const p = point(e)
  if (Math.hypot(p[0] - last[0], p[1] - last[1]) < 1.2) return
  last = p
  path.value += `L${p.join(' ')}`
}
const stop = () => { last = null }
</script>

<template>
  <div>
    <div class="flex items-center justify-between gap-3">
      <span class="label">Tanda tangan</span>
      <button v-if="path" type="button" class="link-action mb-1" @click="path = ''">Ulangi</button>
    </div>
    <div class="relative rounded-panel border bg-white" :class="props.invalid ? 'border-red-500' : 'border-ink-200'">
      <svg ref="box" viewBox="0 0 320 120" preserveAspectRatio="none" class="block aspect-[8/3] w-full cursor-crosshair touch-none select-none" role="img" aria-label="Bidang tanda tangan" @pointerdown.prevent="start" @pointermove="move" @pointerup="stop" @pointercancel="stop">
        <path :d="path || 'M0 0'" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" vector-effect="non-scaling-stroke" />
      </svg>
      <p v-if="!path" class="pointer-events-none absolute inset-0 grid place-items-center text-sm text-ink-500">Tanda tangan di sini</p>
    </div>
    <p v-if="props.invalid" class="field-error">Tanda tangan dulu di bidang ini.</p>
  </div>
</template>
