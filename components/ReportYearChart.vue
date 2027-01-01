<script setup>
import { lineChart, millions } from '~/utils/reportChart.js'
import { monthName } from '~/utils/period.js'

// Garis pendapatan dan laba bersih (putus-putus). Tiap bulan punya lingkaran putih berisi panah:
// hijau naik, merah turun dari bulan sebelumnya. Sorot, sentuh, atau fokus satu bulan untuk angkanya.
// months: bulan dari /api/reports/monthly.
const props = defineProps({ months: { type: Array, required: true } })

const root = ref(null)
const width = ref(1000)
const active = ref(null)
let observer
onMounted(() => {
  const measure = () => (width.value = root.value?.clientWidth || width.value)
  measure()
  observer = new ResizeObserver(measure)
  observer.observe(root.value)
})
onBeforeUnmount(() => observer?.disconnect())

const small = computed(() => width.value < 560)
const r = computed(() => (small.value ? 7.75 : 10))
const height = computed(() => (small.value ? 340 : 440))
const box = computed(() => (small.value ? { left: 42, right: width.value - 68, top: 12, bottom: 300 } : { left: 58, right: width.value - 150, top: 12, bottom: 392 }))
const chart = computed(() => lineChart(props.months, { box: box.value, r: r.value, labelGap: small.value ? 20 : 42 }))

const SERIES = [
  { key: 'profit', label: 'Laba bersih', field: 'netProfit', stroke: 'stroke-ink-700', dash: '7 7' },
  { key: 'revenue', label: 'Pendapatan', field: 'netRevenue', stroke: 'stroke-accent-500' }
]
const path = (points) => points.map((p, i) => `${i ? 'L' : 'M'}${p.x} ${p.y}`).join('')
const ARROW = { up: 'M0 4.5V-4.5M-3.6 -1 0 -4.5 3.6 -1', down: 'M0 -4.5V4.5M-3.6 1 0 4.5 3.6 1', same: 'M-3.5 0H3.5' }
const arrowTone = { up: 'stroke-green-600', down: 'stroke-red-600', same: 'stroke-ink-500' }
const TREND_TEXT = { up: 'naik', down: 'turun', same: 'sama' }

const spoken = (m, i) => {
  const part = (label, value, trend) => `${label} ${formatIDR(value)}${trend ? `, ${TREND_TEXT[trend]}` : ''}`
  return `${monthName(m.month)}: ${part('pendapatan', m.netRevenue, chart.value.revenue[i].trend)}; ${part('laba bersih', m.netProfit, chart.value.profit[i].trend)}`
}
const slotStyle = (i) => {
  const w = Math.min(chart.value.slot, 160)
  return { left: `${chart.value.centers[i] - w / 2}px`, width: `${w}px` }
}
// Keterangan tidak boleh keluar kartu di bulan paling pinggir.
const TIP = 200
const tipStyle = computed(() => {
  const i = active.value
  const top = Math.min(chart.value.revenue[i].y, chart.value.profit[i].y) - r.value - 8
  const left = Math.min(Math.max(chart.value.centers[i] - TIP / 2, 0), width.value - TIP)
  // Di atas titik bila muat; kalau tidak, di sisi bawahnya.
  return top > 84 ? { left: `${left}px`, top: `${top}px`, transform: 'translateY(-100%)' } : { left: `${left}px`, top: `${Math.max(chart.value.revenue[i].y, chart.value.profit[i].y) + r.value + 8}px` }
})
const monthLabel = (m) => monthName(m.month).slice(0, 3)
// 12 bulan di HP sempit: nama bulan ditulis selang-seling dari yang terakhir.
const showMonth = (i) => chart.value.slot >= 28 || (props.months.length - 1 - i) % 2 === 0
</script>

<template>
  <figure>
    <figcaption class="flex flex-wrap items-center gap-x-2 gap-y-1.5 text-xs text-ink-600 sm:gap-x-5 sm:text-sm">
      <span class="inline-flex items-center gap-1.5 sm:gap-2"><svg class="w-5 sm:w-6" width="24" height="4" aria-hidden="true"><path d="M0 2H24" class="stroke-accent-500" stroke-width="2.5" /></svg>Pendapatan</span>
      <span class="inline-flex items-center gap-1.5 sm:gap-2"><svg class="w-5 sm:w-6" width="24" height="4" aria-hidden="true"><path d="M0 2H24" class="stroke-ink-700" stroke-width="2.5" stroke-dasharray="5 4.5" /></svg>Laba bersih</span>
      <span v-for="t in ['up', 'down']" :key="t" class="inline-flex items-center gap-1.5 sm:gap-2">
        <svg width="18" height="18" viewBox="-9 -9 18 18" fill="none" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle r="8" class="stroke-ink-500" stroke-width="1.5" /><path :d="ARROW[t]" :class="arrowTone[t]" stroke-width="2" transform="scale(.85)" /></svg>
        <span>{{ t === 'up' ? 'Naik' : 'Turun' }}<span class="hidden sm:inline"> dari bulan sebelumnya</span></span>
      </span>
    </figcaption>

    <div ref="root" class="relative mt-4 overflow-hidden" :style="{ height: `${height}px` }" @mouseleave="active = null">
      <svg :width="width" :height="height" class="absolute left-0 top-0" fill="none" aria-hidden="true">
        <g v-for="t in chart.ticks" :key="t.value">
          <line :x1="box.left - 12" :x2="box.right + 12" :y1="t.y" :y2="t.y" :stroke="`rgb(var(--l-ink-${t.value ? 100 : 300}))`" />
          <text :x="box.left - 20" :y="t.y + 4" text-anchor="end" class="axis">{{ t.label }}</text>
        </g>
        <line v-if="active !== null" :x1="chart.centers[active]" :x2="chart.centers[active]" :y1="box.top" :y2="box.bottom" stroke="rgb(var(--l-ink-300))" />
        <path v-for="s in SERIES" :key="s.key" :d="path(chart[s.key])" :class="s.stroke" :stroke-dasharray="s.dash" stroke-width="2.5" stroke-linejoin="round" />
        <template v-for="s in SERIES" :key="s.key">
          <g v-for="(p, i) in chart[s.key]" :key="i" :transform="`translate(${p.x} ${p.y})`" stroke-linecap="round" stroke-linejoin="round">
            <circle :r="r" :class="s.stroke" :stroke-width="small ? 1.75 : 2.25" style="fill: rgb(var(--surface))" />
            <path v-if="p.trend" :d="ARROW[p.trend]" :class="arrowTone[p.trend]" stroke-width="2" :transform="small ? 'scale(.8)' : undefined" />
          </g>
        </template>
        <template v-for="(m, i) in months" :key="m.month"><text v-if="showMonth(i)" :x="chart.centers[i]" :y="height - 8" text-anchor="middle" class="axis">{{ monthLabel(m) }}</text></template>
        <g v-for="s in SERIES" :key="s.key" :transform="`translate(${box.right + (small ? 14 : 24)} ${chart.ends[s.key]})`">
          <text :y="small ? 4 : -2" class="end">{{ millions(months.at(-1)[s.field]) }}</text>
          <text v-if="!small" y="16" class="axis">{{ s.label }}</text>
        </g>
      </svg>
      <ul>
        <li v-for="(m, i) in months" :key="m.month">
          <button
            type="button"
            class="absolute inset-y-0 rounded-lg outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-accent-500"
            :style="slotStyle(i)"
            :aria-label="spoken(m, i)"
            @mouseenter="active = i"
            @focus="active = i"
            @blur="active = null"
            @click="active = i"
          ></button>
        </li>
      </ul>
      <div v-if="active !== null && months[active]" class="pointer-events-none absolute z-10 rounded-panel bg-ink-900 px-3 py-2 text-xs text-white" :style="{ ...tipStyle, width: `${TIP}px` }" aria-hidden="true">
        <p class="text-ink-300">{{ monthName(months[active].month) }}</p>
        <p class="mt-1 flex justify-between gap-2"><span>Pendapatan</span><span class="font-semibold">{{ formatIDR(months[active].netRevenue) }}</span></p>
        <p class="flex justify-between gap-2"><span>Laba bersih</span><span class="font-semibold">{{ formatIDR(months[active].netProfit) }}</span></p>
      </div>
    </div>
  </figure>
</template>

<style scoped>
.axis {
  fill: rgb(var(--t-ink-500));
  font-size: 12px;
}
.end {
  fill: rgb(var(--t-ink-900));
  font-size: 13px;
  font-weight: 600;
}
</style>
