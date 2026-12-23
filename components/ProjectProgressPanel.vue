<script setup>
import { CheckIcon } from '@heroicons/vue/24/solid'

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
  { label: 'Nilai proyek', value: props.revenue },
  { label: 'Sudah dibayar', value: props.paid },
  { label: 'Sisa', value: props.remaining },
  { label: props.margin == null ? 'Laba' : `Laba, margin ${props.margin}%`, value: props.profit, bad: props.profit < 0 }
])
const currentIndex = computed(() => props.steps.findIndex((s) => s.state === 'current'))
const stageText = computed(() => {
  if (currentIndex.value < 0) return 'Semua tahap selesai'
  const s = props.steps[currentIndex.value]
  return `Tahap ${currentIndex.value + 1} dari ${props.steps.length}, ${s.label === 'DP masuk' ? 'DP' : s.label}: ${s.note.charAt(0).toLowerCase()}${s.note.slice(1)}`
})
</script>

<template>
  <section class="panel-dark p-4 sm:p-6 lg:px-8" aria-label="Perkembangan proyek">
    <div class="flex items-center gap-5 lg:gap-10">
      <div class="hidden md:block min-w-0 flex-1">
        <ol class="grid grid-cols-5">
          <li v-for="(s, i) in steps" :key="s.label" class="relative pr-3" :aria-current="s.state === 'current' ? 'step' : undefined">
            <span v-if="i < steps.length - 1" class="absolute left-2 right-0 top-2 h-1" :class="s.state === 'done' ? 'bg-accent-400' : 'bg-ink-700'" aria-hidden="true" />
            <span class="relative grid h-5 w-5 place-items-center rounded-full" :class="{ done: 'bg-accent-400 text-ink-900', current: 'bg-red-500', todo: 'bg-ink-700' }[s.state]"><CheckIcon v-if="s.state === 'done'" class="h-3 w-3" /></span>
            <span class="mt-2.5 block text-sm font-medium" :class="s.state === 'todo' ? 'text-ink-300' : ''">{{ s.label }}</span>
            <span class="block text-xs" :class="s.state === 'current' ? 'text-red-400' : 'text-ink-300'">{{ s.note }}</span>
          </li>
        </ol>
        <dl class="mt-7 grid grid-cols-2 lg:grid-cols-4 gap-x-4 gap-y-4">
          <div v-for="f in figures" :key="f.label">
            <dt class="text-xs text-ink-300">{{ f.label }}</dt>
            <dd class="mt-0.5 text-lg xl:text-[1.375rem] xl:leading-7 font-semibold tracking-[-0.02em] whitespace-nowrap" :class="f.bad ? 'text-red-300' : ''">{{ formatIDR(f.value) }}</dd>
          </div>
        </dl>
      </div>
      <DualRing class="max-md:!w-36 max-md:!h-36" :outer="paidPercent" :inner="margin || 0" :label="`${paidPercent}% terbayar${margin == null ? '' : `, margin ${margin}%`}`">
        <span class="block text-xl font-semibold tracking-[-0.02em]">{{ paidPercent }}%</span>
        <span class="block text-xs text-ink-300">terbayar</span>
      </DualRing>
      <dl class="md:hidden min-w-0 space-y-2">
        <div v-for="f in figures" :key="f.label">
          <dt class="text-xs text-ink-300">{{ f.label }}</dt>
          <dd class="font-semibold tracking-[-0.01em] whitespace-nowrap" :class="f.bad ? 'text-red-300' : ''">{{ formatIDR(f.value) }}</dd>
        </div>
      </dl>
    </div>
    <div class="md:hidden mt-4">
      <div class="flex gap-1" aria-hidden="true">
        <span v-for="s in steps" :key="s.label" class="h-1.5 flex-1 rounded-full" :class="{ done: 'bg-accent-400', current: 'bg-red-500', todo: 'bg-ink-700' }[s.state]" />
      </div>
      <p class="mt-2 text-sm">{{ stageText }}</p>
    </div>
  </section>
</template>
