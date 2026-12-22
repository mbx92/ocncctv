<script setup>
// Bilah pemakaian: label, isi, dan angkanya. Peringatan ditandai warna dan teks tebal.
const props = defineProps({
  label: { type: String, required: true },
  percent: { type: Number, default: null },
  note: { type: String, default: '' },
  warnAt: { type: Number, default: 101 }
})
const warn = computed(() => props.percent !== null && props.percent >= props.warnAt)
const width = computed(() => `${Math.min(Math.max(props.percent || 0, 1), 100)}%`)
</script>

<template>
  <div class="grid grid-cols-[2.25rem_1fr_7.5rem] items-center gap-2 text-xs">
    <span class="text-ink-500">{{ label }}</span>
    <span class="h-1.5 rounded-full bg-ink-200 overflow-hidden" aria-hidden="true">
      <span v-if="percent !== null" class="block h-full rounded-full" :class="warn ? 'bg-amber-700' : 'bg-accent-600'" :style="{ width }"></span>
    </span>
    <span class="tabular-nums" :class="warn ? 'text-amber-800 font-semibold' : 'text-ink-900'">{{ percent === null ? '—' : `${Math.round(percent)}%${note ? ` · ${note}` : ''}` }}</span>
  </div>
</template>
