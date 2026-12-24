<script setup>
// Saat data gagal dimuat, angka nol akan menyesatkan.
const { failed } = useLoadFailed()
// Ringkasan angka: satu kartu putih di desktop, kartu dua kolom di HP.
// cards: [{ label, value, note, tone?, onClick? }]
defineProps({ cards: { type: Array, required: true } })
</script>

<template>
  <dl v-if="!failed" class="grid grid-cols-2 gap-2 sm:gap-3 lg:gap-0 lg:rounded-card lg:bg-white lg:p-2" :class="cards.length === 3 ? 'max-lg:[&>:last-child]:col-span-2 lg:grid-cols-3' : 'lg:grid-cols-4'">
    <div v-for="c in cards" :key="c.label" class="relative rounded-card bg-white p-4 min-w-0">
      <dt class="text-xs sm:text-sm text-ink-500">{{ c.label }}</dt>
      <dd class="mt-1">
        <span class="block text-base sm:text-xl font-semibold tracking-[-0.015em]">{{ c.value }}</span>
        <button v-if="c.onClick" type="button" class="block mt-0.5 text-left text-xs underline-offset-2 hover:underline after:absolute after:inset-0" :class="c.tone || 'text-ink-500'" @click="c.onClick">{{ c.note }}</button>
        <span v-else class="block mt-0.5 text-xs" :class="c.tone || 'text-ink-500'">{{ c.note }}</span>
      </dd>
    </div>
  </dl>
</template>
