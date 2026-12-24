<script setup>
import { PlusIcon, TrashIcon } from '@heroicons/vue/24/outline'

// Daftar item langganan: nama, harga ke klien, biaya internal (opsional).
// current: tarif sekarang, untuk menampilkan selisih saat mengubah tarif.
const items = defineModel({ type: Array, required: true })
const props = defineProps({
  cycleWord: { type: String, default: 'bulan' },
  current: { type: Number, default: null }
})

function add() {
  items.value.push({ name: '', amount: 0, costAmount: 0 })
}
const total = computed(() => items.value.reduce((s, it) => s + (Number(it.amount) || 0), 0))
const diff = computed(() => (props.current == null ? 0 : total.value - props.current))
</script>

<template>
  <div class="space-y-3">
    <div class="flex items-center justify-between">
      <h3 class="font-semibold">Yang ditagih</h3>
      <button type="button" class="btn-secondary" @click="add"><PlusIcon />Item</button>
    </div>
    <div class="space-y-4 sm:space-y-2">
      <div class="hidden sm:grid grid-cols-[1fr_8.5rem_8.5rem_2.25rem] gap-2 text-sm font-medium" aria-hidden="true">
        <span>Item</span><span>Harga per {{ cycleWord }}</span><span>Biaya internal</span>
      </div>
      <div v-for="(it, i) in items" :key="i" class="grid grid-cols-2 sm:grid-cols-[1fr_8.5rem_8.5rem_2.25rem] gap-2 items-end">
        <div class="col-span-2 sm:col-span-1 flex gap-1">
          <input v-model="it.name" class="input" :aria-label="`Item ${i + 1}`" placeholder="Hosting dan pemeliharaan" required />
          <button v-if="items.length > 1" type="button" class="sm:hidden grid h-10 w-9 shrink-0 place-items-center rounded-lg text-ink-500" :aria-label="`Hapus item ${i + 1}`" @click="items.splice(i, 1)"><TrashIcon class="w-5 h-5" /></button>
        </div>
        <div><span class="label sm:hidden">Harga per {{ cycleWord }}</span><IdrInput v-model="it.amount" input-class="input-num" :aria-label="`Harga item ${i + 1}`" /></div>
        <div><span class="label sm:hidden">Biaya internal</span><IdrInput v-model="it.costAmount" input-class="input-num" :aria-label="`Biaya internal item ${i + 1}`" /></div>
        <button type="button" class="hidden sm:grid h-10 w-9 place-items-center rounded-lg text-ink-500 hover:bg-red-50 hover:text-red-600 disabled:opacity-40" :aria-label="`Hapus item ${i + 1}`" :disabled="items.length <= 1" @click="items.splice(i, 1)"><TrashIcon class="w-5 h-5" /></button>
      </div>
    </div>
    <dl class="sum-box">
      <template v-if="current != null">
        <div><dt>Tarif sekarang</dt><dd>{{ formatIDR(current) }}</dd></div>
        <div v-if="diff"><dt>{{ diff > 0 ? 'Kenaikan' : 'Penurunan' }}</dt><dd>{{ formatIDR(Math.abs(diff)) }}</dd></div>
      </template>
      <div class="sum-box__total"><dt>{{ current == null ? `Total per ${cycleWord}` : 'Tarif baru' }}</dt><dd>{{ formatIDR(total) }}</dd></div>
    </dl>
  </div>
</template>
