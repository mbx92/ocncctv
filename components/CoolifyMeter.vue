<script setup>
// Bilah pemakaian: label, isi, dan angkanya. Peringatan ditandai warna dan teks tebal.
const props = defineProps({
  label: { type: String, required: true },
  percent: { type: Number, default: null },
  note: { type: String, default: '' },
  warnAt: { type: Number, default: 101 },
  dark: Boolean
})
const warn = computed(() => props.percent !== null && props.percent >= props.warnAt)
const width = computed(() => `${Math.min(Math.max(props.percent || 0, 1), 100)}%`)
const barClass = computed(() => (warn.value ? (props.dark ? 'bg-amber-400' : 'bg-amber-700') : props.dark ? 'bg-accent-400' : 'bg-accent-500 dark:bg-accent-400'))
const textClass = computed(() => (warn.value ? (props.dark ? 'text-amber-400' : 'text-amber-700') : ''))
</script>

<template>
  <div class="grid grid-cols-[2.25rem_minmax(3rem,1fr)_6.5rem] items-center gap-2.5 text-sm">
    <span :class="dark ? 'text-ink-300' : 'text-ink-500'">{{ label }}</span>
    <span class="h-1.5 overflow-hidden rounded-full" :class="dark ? 'bg-ink-700' : 'bg-ink-200'" aria-hidden="true">
      <span v-if="percent !== null" class="block h-full rounded-full" :class="barClass" :style="{ width }"></span>
    </span>
    <span class="whitespace-nowrap" :class="textClass"><b class="font-semibold">{{ percent === null ? '–' : `${Math.round(percent)}%` }}</b><span v-if="percent !== null && note" class="ml-1.5 text-xs" :class="dark ? 'text-ink-300' : 'text-ink-500'">{{ note }}</span></span>
  </div>
</template>
