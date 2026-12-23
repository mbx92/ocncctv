<script setup>
// Grafik garis satu seri dalam persen. points: [[timestampMs, nilai]].
const props = defineProps({
  title: { type: String, required: true },
  points: { type: Array, default: () => [] },
  current: { type: Number, default: null },
  note: { type: String, default: '' },
  limit: { type: Number, default: null },
  days: { type: Boolean, default: false }
})
const W = 512
const H = 104
const box = ref(null)
const hover = ref(null)
const warn = computed(() => props.limit !== null && props.current !== null && props.current >= props.limit)

const range = computed(() => {
  const p = props.points
  return p.length > 1 ? { from: p[0][0], to: p[p.length - 1][0] } : null
})
const x = (t) => ((t - range.value.from) / (range.value.to - range.value.from || 1)) * W
const y = (v) => 4 + (H - 8) * (1 - Math.min(Math.max(v, 0), 100) / 100)
const line = computed(() => (range.value ? props.points.map(([t, v], i) => `${i ? 'L' : 'M'}${x(t).toFixed(1)} ${y(v).toFixed(1)}`).join('') : ''))
const area = computed(() => (line.value ? `${line.value}L${W} ${y(0)}L0 ${y(0)}Z` : ''))
const two = (n) => String(n).padStart(2, '0')
const clock = (t) => { const d = new Date(t); return `${two(d.getHours())}.${two(d.getMinutes())}` }
const stamp = (t) => (props.days ? `${formatDate(new Date(t)).slice(0, 6)}` : clock(t))
const ticks = computed(() => (range.value ? [0, 0.25, 0.5, 0.75].map((p) => stamp(range.value.from + (range.value.to - range.value.from) * p)) : []))
const peak = computed(() => props.points.reduce((m, p) => (!m || p[1] > m[1] ? p : m), null))
const summary = computed(() => props.note || (peak.value ? `puncak ${Math.round(peak.value[1])}% ${props.days ? `${stamp(peak.value[0])} ` : ''}pukul ${clock(peak.value[0])}` : ''))

function move(e) {
  if (!range.value) return
  const r = box.value.getBoundingClientRect()
  const t = range.value.from + ((e.clientX - r.left) / r.width) * (range.value.to - range.value.from)
  hover.value = props.points.reduce((a, b) => (Math.abs(b[0] - t) < Math.abs(a[0] - t) ? b : a))
}
const tip = computed(() => {
  if (!hover.value) return null
  const left = (x(hover.value[0]) / W) * 100
  return { left: `${left}%`, shift: left > 80 ? '-100%' : left < 20 ? '0' : '-50%', top: `${(y(hover.value[1]) / H) * 100}%`, text: `${Math.round(hover.value[1] * 10) / 10}%`.replace('.', ','), time: `${props.days ? `${stamp(hover.value[0])}, ` : ''}${clock(hover.value[0])}` }
})
</script>

<template>
  <section>
    <div class="flex items-center justify-between gap-3 mb-2">
      <h3 class="flex items-center gap-2 text-xs font-semibold uppercase tracking-wide text-ink-600">
        {{ title }}
        <span v-if="current !== null" class="text-lg font-bold font-mono tabular-nums normal-case" :class="warn ? 'text-amber-800' : 'text-ink-900'">{{ Math.round(current) }}%</span>
        <span v-if="warn" class="badge bg-amber-50 text-amber-700 normal-case tracking-normal">Hampir penuh</span>
      </h3>
      <span class="text-xs text-ink-500 text-right">{{ summary }}</span>
    </div>
    <p v-if="!range" class="rounded-md bg-ink-50 px-3 py-6 text-center text-sm text-ink-500">Riwayat belum terkumpul.</p>
    <div v-else class="flex gap-2">
      <div class="w-8 shrink-0 relative text-[11px] text-ink-500 tabular-nums" aria-hidden="true">
        <span v-for="g in [100, 50, 0]" :key="g" class="absolute -translate-y-1/2" :style="{ top: `${(y(g) / H) * 104}px` }">{{ g }}%</span>
      </div>
      <div class="flex-1 min-w-0">
        <div ref="box" class="relative h-[104px] touch-pan-y" role="img" :aria-label="`${title}, sekarang ${current === null ? 'tidak diketahui' : `${Math.round(current)}%`}, ${summary}`" @pointermove="move" @pointerdown="move" @pointerleave="hover = null">
          <svg :viewBox="`0 0 ${W} ${H}`" preserveAspectRatio="none" class="absolute inset-0 w-full h-full" aria-hidden="true">
            <line v-for="g in [0, 50, 100]" :key="g" x1="0" :x2="W" :y1="y(g)" :y2="y(g)" class="stroke-ink-200" vector-effect="non-scaling-stroke" />
            <path :d="area" class="fill-accent-600" opacity="0.1" />
            <path :d="line" fill="none" class="stroke-accent-600" stroke-width="2" stroke-linejoin="round" stroke-linecap="round" vector-effect="non-scaling-stroke" />
            <line v-if="limit !== null" x1="0" :x2="W" :y1="y(limit)" :y2="y(limit)" class="stroke-amber-700" stroke-dasharray="4 4" vector-effect="non-scaling-stroke" />
          </svg>
          <span v-if="limit !== null" class="absolute left-1 text-[11px] text-amber-800 pointer-events-none" :style="{ top: `${(y(limit) / H) * 100 + 2}%` }">Batas peringatan {{ limit }}%</span>
          <template v-if="tip">
            <span class="absolute inset-y-0 w-px bg-ink-400 pointer-events-none" :style="{ left: tip.left }"></span>
            <span class="absolute w-2.5 h-2.5 -ml-[5px] -mt-[5px] rounded-full bg-accent-600 ring-2 ring-white pointer-events-none" :style="{ left: tip.left, top: tip.top }"></span>
            <span class="absolute -top-2 rounded bg-ink-900 px-2 py-1 text-xs text-white whitespace-nowrap pointer-events-none" :style="{ left: tip.left, transform: `translateX(${tip.shift})` }"><b>{{ tip.text }}</b> · {{ tip.time }}</span>
          </template>
        </div>
        <div class="flex justify-between text-[11px] text-ink-500 tabular-nums mt-1" aria-hidden="true"><span v-for="(t, i) in ticks" :key="i">{{ t }}</span><span>Terbaru</span></div>
      </div>
    </div>
  </section>
</template>
