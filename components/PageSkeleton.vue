<script setup>
// Bentuk halaman selagi datanya diambil.
const WIDTHS = ['w-24', 'w-40', 'w-36', 'w-28', 'w-32', 'w-20']
</script>

<template>
  <div class="space-y-3 md:space-y-4" role="status" aria-label="Memuat halaman">
    <div class="space-y-2 pt-1"><span class="skeleton h-7 w-48" /><span class="skeleton h-3.5 w-64 max-w-full" /></div>
    <div class="grid grid-cols-2 gap-2 md:panel md:grid-cols-4 md:gap-0 md:p-6">
      <div v-for="i in 4" :key="i" class="max-md:panel space-y-2.5 max-md:p-4"><span class="skeleton h-3 w-20" /><span class="skeleton h-5 w-32 max-w-full" /><span class="skeleton h-3 w-24" /></div>
    </div>
    <div class="panel divide-y divide-ink-200 px-4 md:px-6">
      <div v-for="(w, i) in WIDTHS" :key="i" class="flex items-center justify-between gap-4 py-4">
        <div class="space-y-2"><span class="skeleton h-3.5" :class="w" /><span class="skeleton h-3 w-20" /></div>
        <span class="skeleton hidden h-3 w-16 md:block" /><span class="skeleton hidden h-5 w-14 md:block" /><span class="skeleton h-3.5 w-24" />
      </div>
    </div>
  </div>
</template>
