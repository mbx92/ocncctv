<script setup>
import { CONSUMABLE_LOT_NAME, CONSUMABLE_LOT_UNIT, CONSUMABLE_LOT_SALE_PRESETS } from '~/utils/consumableLot.js'

const props = defineProps({
  lotKind: { type: String, default: '50000' },
  customLotSale: { type: Number, default: 50000 },
  lotSale: { type: Number, default: 50000 },
  canEdit: { type: Boolean, default: false }
})
const emit = defineEmits(['set-lot-kind', 'update:customLotSale'])
const options = computed(() => [
  ...CONSUMABLE_LOT_SALE_PRESETS.map((p) => ({ id: String(p.id), name: p.name, price: formatIDR(p.id) })),
  { id: 'custom', name: 'Isi sendiri', price: props.lotKind === 'custom' ? formatIDR(props.lotSale) : 'Harga bebas' }
])
</script>

<template>
  <div class="space-y-3">
    <div>
      <div class="flex justify-between gap-3 text-sm font-semibold"><span>Perlengkapan pasang</span><span>{{ formatIDR(lotSale) }}</span></div>
      <p class="mt-0.5 text-xs text-ink-500">Pelanggan melihat "{{ CONSUMABLE_LOT_NAME }}, 1 {{ CONSUMABLE_LOT_UNIT }}", bukan rinciannya.</p>
    </div>
    <div v-if="canEdit" class="grid grid-cols-2 sm:grid-cols-4 gap-2" role="radiogroup" aria-label="Harga perlengkapan pasang">
      <button
        v-for="o in options"
        :key="o.id"
        type="button"
        role="radio"
        :aria-checked="lotKind === o.id"
        class="rounded-panel border px-3 py-2.5 text-left transition-colors touch-manipulation"
        :class="lotKind === o.id ? 'border-accent-500 bg-accent-50 ring-1 ring-accent-500' : 'border-ink-200 bg-white hover:border-ink-300'"
        @click="emit('set-lot-kind', o.id)"
      >
        <span class="block text-sm font-semibold">{{ o.name }}</span>
        <span class="block text-xs text-ink-500">{{ o.price }}</span>
      </button>
    </div>
    <div v-if="canEdit && lotKind === 'custom'" class="max-w-[14rem]">
      <label class="label">Harga perlengkapan</label>
      <IdrInput :model-value="customLotSale" @update:model-value="emit('update:customLotSale', $event)" />
    </div>
  </div>
</template>
