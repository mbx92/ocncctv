<script setup>
import { CheckIcon } from '@heroicons/vue/24/solid'

// Panel gelap di atas halaman detail: tahap, angka utama, dan lingkaran.
// steps: [{ label, note, state: 'done'|'current'|'todo', onClick? }], figures: [{ label, value, bad? }]
const props = defineProps({
  steps: { type: Array, required: true },
  figures: { type: Array, required: true },
  outer: { type: Number, default: 0 },
  inner: { type: Number, default: null },
  ringText: { type: String, default: 'terbayar' },
  ringLabel: { type: String, default: '' },
  stageText: { type: String, required: true },
  label: { type: String, default: 'Perkembangan proyek' }
})
// Tahap yang banyak butuh layar lebih lebar supaya namanya tidak bertumpuk.
const cls = computed(() => (props.steps.length > 5
  ? { wide: 'hidden xl:block', narrow: 'xl:hidden', ring: 'max-xl:!w-36 max-xl:!h-36' }
  : { wide: 'hidden md:block', narrow: 'md:hidden', ring: 'max-md:!w-36 max-md:!h-36' }))
</script>

<template>
  <section class="panel-dark p-4 sm:p-6 lg:px-8" :aria-label="label">
    <div class="flex items-center gap-5 lg:gap-10">
      <div class="min-w-0 flex-1" :class="cls.wide">
        <ol class="grid" :style="{ gridTemplateColumns: `repeat(${steps.length}, minmax(0, 1fr))` }">
          <li v-for="(s, i) in steps" :key="s.label" class="relative" :aria-current="s.state === 'current' ? 'step' : undefined">
            <span v-if="i < steps.length - 1" class="absolute left-2 right-0 top-2 h-1" :class="s.state === 'done' ? 'bg-accent-400' : 'bg-ink-700'" aria-hidden="true" />
            <component :is="s.onClick ? 'button' : 'div'" :type="s.onClick ? 'button' : undefined" :title="s.onClick ? `Pindah ke ${s.label}` : undefined" class="group relative block w-full pr-2 text-left" @click="s.onClick?.()">
              <span class="grid h-5 w-5 place-items-center rounded-full" :class="{ done: 'bg-accent-400 text-ink-900', current: 'bg-red-500', todo: 'bg-ink-700' }[s.state]"><CheckIcon v-if="s.state === 'done'" class="h-3 w-3" /></span>
              <span class="mt-2.5 block text-sm font-medium" :class="[s.state === 'todo' ? 'text-ink-300' : '', s.onClick ? 'group-hover:underline underline-offset-4' : '']">{{ s.label }}</span>
              <span class="block text-xs" :class="s.state === 'current' ? 'text-red-400' : 'text-ink-300'">{{ s.note }}</span>
            </component>
          </li>
        </ol>
        <dl class="mt-7 grid grid-cols-2 lg:grid-cols-4 gap-x-4 gap-y-4">
          <div v-for="f in figures" :key="f.label">
            <dt class="text-xs text-ink-300">{{ f.label }}</dt>
            <dd class="mt-0.5 text-lg xl:text-[1.375rem] xl:leading-7 font-semibold tracking-[-0.02em] whitespace-nowrap" :class="f.bad ? 'text-red-300' : ''">{{ f.value }}</dd>
          </div>
        </dl>
      </div>
      <DualRing :class="cls.ring" :outer="outer" :inner="inner" :label="ringLabel || `${outer}% ${ringText}`">
        <span class="block text-xl font-semibold tracking-[-0.02em]">{{ formatNumber(outer) }}%</span>
        <span class="block text-xs text-ink-300">{{ ringText }}</span>
      </DualRing>
      <dl class="min-w-0 space-y-2 sm:flex-1 sm:space-y-0 sm:grid sm:grid-cols-2 sm:gap-x-4 sm:gap-y-4" :class="cls.narrow">
        <div v-for="f in figures" :key="f.label">
          <dt class="text-xs text-ink-300">{{ f.label }}</dt>
          <dd class="font-semibold tracking-[-0.01em] whitespace-nowrap" :class="f.bad ? 'text-red-300' : ''">{{ f.value }}</dd>
        </div>
      </dl>
    </div>
    <div class="mt-4" :class="cls.narrow">
      <div class="flex gap-1" aria-hidden="true">
        <span v-for="s in steps" :key="s.label" class="h-1.5 flex-1 rounded-full" :class="{ done: 'bg-accent-400', current: 'bg-red-500', todo: 'bg-ink-700' }[s.state]" />
      </div>
      <p class="mt-2 text-sm">{{ stageText }}</p>
    </div>
  </section>
</template>
