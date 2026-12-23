<script setup>
// Jumlah per kategori dengan batang biru. items: [{ name, amount }], urut dari yang terbesar.
const props = defineProps({ items: { type: Array, required: true } })
const max = computed(() => Math.max(...props.items.map((c) => c.amount), 1))
</script>

<template>
  <ul class="space-y-3.5">
    <li v-for="c in items" :key="c.name">
      <div class="flex items-baseline justify-between gap-3 text-sm"><span class="min-w-0 break-words">{{ c.name }}</span><span class="shrink-0 font-medium">{{ formatIDR(c.amount) }}</span></div>
      <div class="mt-1.5 h-2 rounded-full bg-accent-500 dark:bg-accent-400" :style="{ width: `${Math.max((c.amount / max) * 100, 2)}%` }"></div>
    </li>
  </ul>
</template>
