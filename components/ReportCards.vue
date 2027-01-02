<script setup>
// Kartu angka laporan. cards: [{ label, value, note, tone?, onClick? }]
defineProps({ cards: { type: Array, required: true } })
</script>

<template>
  <dl class="grid grid-cols-1 gap-3 md:gap-4" :class="cards.length === 3 ? 'sm:grid-cols-3' : 'sm:grid-cols-2 xl:grid-cols-4'">
    <div v-for="c in cards" :key="c.label" class="panel relative min-w-0 px-5 py-4">
      <dt class="text-xs text-ink-500">{{ c.label }}</dt>
      <dd class="mt-1">
        <span class="block text-xl font-semibold tracking-[-0.015em]" :class="c.tone">{{ c.value }}</span>
        <button v-if="c.onClick" type="button" class="mt-0.5 block text-left text-xs text-ink-500 underline-offset-2 hover:underline after:absolute after:inset-0" @click="c.onClick">{{ c.note }}</button>
        <span v-else class="mt-0.5 block text-xs text-ink-500">{{ c.note }}</span>
      </dd>
    </div>
  </dl>
</template>
