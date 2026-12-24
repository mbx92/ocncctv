<script setup>
// Pendapatan dan laba bersih per bulan. Sorot, sentuh, atau fokus satu bulan untuk angkanya.
// months: [{ key, name, revenue, profit }]
const props = defineProps({ months: { type: Array, required: true } })

const active = ref(null)
const max = computed(() => Math.max(...props.months.flatMap((m) => [m.revenue, m.profit]), 1))
const min = computed(() => Math.min(...props.months.map((m) => m.profit), 0))
const range = computed(() => max.value - min.value)
const zero = computed(() => (-min.value / range.value) * 100)
const best = computed(() => props.months.reduce((a, m, i, all) => (m.revenue > (all[a]?.revenue || 0) ? i : a), -1))

function bar(value) {
  const height = Math.max((Math.abs(value) / range.value) * 100, value ? 0.6 : 0)
  return { height: `${height}%`, bottom: `${value < 0 ? zero.value - height : zero.value}%` }
}
const jt = (value) => (value / 1000000).toLocaleString('id-ID', { maximumFractionDigits: 1 })
// Keterangan tidak boleh keluar kartu di bulan paling pinggir.
const side = (i) => (i < 3 ? 'left-0' : i > props.months.length - 4 ? 'right-0' : 'left-1/2 -translate-x-1/2')
</script>

<template>
  <figure>
    <figcaption class="flex flex-wrap gap-x-4 gap-y-1 text-sm text-ink-600">
      <span class="inline-flex items-center gap-2"><span class="h-2.5 w-2.5 rounded-full bg-accent-500 dark:bg-accent-400"></span>Pendapatan</span>
      <span class="inline-flex items-center gap-2"><span class="h-2.5 w-2.5 rounded-full bg-emerald-700"></span>Laba bersih</span>
    </figcaption>
    <ul class="mt-3 flex pt-6" @mouseleave="active = null">
      <li v-for="(m, i) in months" :key="m.key" class="relative min-w-0 flex-1">
        <button
          type="button"
          class="block w-full rounded-lg outline-none focus-visible:ring-2 focus-visible:ring-accent-500"
          :aria-label="`${m.name}: pendapatan ${formatIDR(m.revenue)}, laba bersih ${formatIDR(m.profit)}`"
          @mouseenter="active = i"
          @focus="active = i"
          @blur="active = null"
          @click="active = i"
        >
          <span class="relative block h-52 sm:h-72 transition-opacity" :class="active !== null && active !== i ? 'opacity-50' : ''">
            <span class="absolute inset-x-0 h-px bg-ink-200" :style="{ bottom: `${zero}%` }"></span>
            <span class="absolute right-1/2 mr-px w-[38%] max-w-[18px] bg-accent-500 dark:bg-accent-400" :class="m.revenue < 0 ? 'rounded-b' : 'rounded-t'" :style="bar(m.revenue)"></span>
            <span class="absolute left-1/2 ml-px w-[38%] max-w-[18px] bg-emerald-700" :class="m.profit < 0 ? 'rounded-b' : 'rounded-t'" :style="bar(m.profit)"></span>
            <span v-if="i === best && active === null" class="absolute bottom-full mb-1 whitespace-nowrap text-xs font-medium" :class="i > months.length - 3 ? 'right-0' : 'left-1/2 -translate-x-1/2'">{{ jt(m.revenue) }} jt</span>
          </span>
          <span class="mt-2 block text-center text-xs text-ink-500" aria-hidden="true"><span class="sm:hidden">{{ m.name.slice(0, 1) }}</span><span class="hidden sm:inline">{{ m.name.slice(0, 3) }}</span></span>
        </button>
        <div v-if="active === i" class="pointer-events-none absolute bottom-full z-10 translate-y-4 whitespace-nowrap rounded-panel bg-ink-900 px-3 py-2 text-left text-xs text-white" :class="side(i)" aria-hidden="true">
          <p class="text-ink-300">{{ m.name }}</p>
          <p class="mt-1 flex items-center gap-2"><span class="h-0.5 w-3 bg-accent-400"></span><span class="text-sm font-semibold">{{ formatIDR(m.revenue) }}</span>pendapatan</p>
          <p class="flex items-center gap-2"><span class="h-0.5 w-3 bg-emerald-400"></span><span class="text-sm font-semibold">{{ formatIDR(m.profit) }}</span>laba bersih</p>
        </div>
      </li>
    </ul>
  </figure>
</template>
