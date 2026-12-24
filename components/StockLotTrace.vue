<script setup>
import { shortDate } from '~/utils/dateText.js'

// Riwayat lot: satu lot = satu kedatangan barang, nomornya tetap walau sisanya pindah proyek.
const props = defineProps({
  packagingId: { type: [Number, String], default: null },
  projectId: { type: [Number, String], default: null }
})

const { data: lots } = await useFetch(() =>
  props.packagingId ? `/api/packaging/${props.packagingId}/lots` : `/api/products/${props.projectId}/stock-lots`
)

const today = todayStr()
const left = (lot) => Math.max(Number(lot.remaining) || 0, 0)
function lotNote(lot) {
  const qty = (n) => `${formatNumber(n)} ${lot.unit}`
  return [
    !props.packagingId && lot.packagingName,
    `beli ${qty(lot.quantityIn)}${lot.originProjectName ? '' : ' untuk stok'}`,
    lot.originProjectName && `proyek pertama ${lot.originProjectName}`,
    `sisa ${qty(left(lot))}`
  ].filter(Boolean).join(', ').replace(/^b/, 'B')
}
</script>

<template>
  <div class="space-y-3">
    <section v-for="lot in lots" :key="lot.id" class="rounded-panel border border-ink-200 p-4">
      <div class="flex items-baseline justify-between gap-3">
        <h3 class="text-sm font-semibold">{{ lot.code }}</h3>
        <span class="shrink-0 text-sm text-ink-500">{{ shortDate(lot.receivedDate, today) }}</span>
      </div>
      <p class="text-xs text-ink-500">{{ lotNote(lot) }}</p>
      <ul v-if="lot.moves.length" class="mt-2 -mb-2 divide-y divide-ink-200">
        <li v-for="move in lot.moves" :key="move.id" class="flex items-center justify-between gap-3 py-2 text-sm">
          <div class="min-w-0">
            <p class="font-medium break-words">{{ move.projectName || 'Tanpa proyek' }}</p>
            <p class="text-xs text-ink-500">{{ shortDate(move.date, today) }}{{ move.affectsStock ? '' : ', dipakai saat beli' }}</p>
          </div>
          <span class="shrink-0 font-semibold">{{ formatNumber(move.quantity) }} {{ lot.unit }}</span>
        </li>
      </ul>
      <p v-else class="mt-2 text-xs text-ink-500">Belum dipakai proyek.</p>
    </section>
    <p v-if="!lots?.length" class="py-4 text-sm text-ink-500">Belum ada lot. Lot dibuat saat barang dibeli lewat Pembelian.</p>
  </div>
</template>
