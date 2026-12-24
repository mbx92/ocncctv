<script setup>
import { formatWhen } from '~/utils/coolifyMonitor.js'
// Isi kartu "Perlu perhatian" di halaman Server Coolify.
defineProps({ items: { type: Array, required: true } })
defineEmits(['act'])
const TONES = { red: 'bg-red-600', amber: 'bg-amber-600', blue: 'bg-accent-500' }
</script>

<template>
  <div>
    <h2 class="panel-title flex items-center gap-2">Perlu perhatian<span v-if="items.length" class="badge bg-amber-100 text-amber-700">{{ items.length }}</span></h2>
    <p v-if="!items.length" class="mt-2 text-sm text-ink-500">Tidak ada masalah.</p>
    <ul v-else class="mt-1 divide-y divide-ink-200">
      <li v-for="i in items" :key="i.key" class="flex gap-3 py-3.5 text-sm">
        <span class="mt-1.5 h-2 w-2 shrink-0 rounded-full" :class="TONES[i.tone]" aria-hidden="true" />
        <div class="min-w-0"><p class="font-semibold break-words">{{ i.title }}</p><p class="text-xs text-ink-500 break-words">{{ i.at ? `Terakhir berhasil ${formatWhen(i.at)}.` : i.text }}</p><button type="button" class="link-action mt-0.5 py-0.5" @click="$emit('act', i.action)">{{ i.action.label }}</button></div>
      </li>
    </ul>
  </div>
</template>
