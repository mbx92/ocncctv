<script setup>
import { PlusIcon, TrashIcon } from '@heroicons/vue/24/outline'

// Daftar item langganan: nama, harga ke klien, biaya internal (opsional).
const items = defineModel({ type: Array, required: true })
defineProps({ cycleWord: { type: String, default: 'bulan' } })

function add() {
  items.value.push({ name: '', amount: 0, costAmount: 0 })
}
const total = computed(() => items.value.reduce((s, it) => s + (Number(it.amount) || 0), 0))
</script>

<template>
  <div class="space-y-2">
    <div class="hidden sm:grid grid-cols-[1fr_9rem_9rem_2rem] gap-2 text-xs text-ink-500">
      <span>Item</span><span>Harga / {{ cycleWord }}</span><span>Biaya internal</span><span />
    </div>
    <div v-for="(it, i) in items" :key="i" class="grid grid-cols-[1fr_2rem] sm:grid-cols-[1fr_9rem_9rem_2rem] gap-2 items-center">
      <input v-model="it.name" class="input" placeholder="mis. Hosting & pemeliharaan" required />
      <button type="button" class="btn-action-danger sm:order-last" title="Hapus" :disabled="items.length <= 1" @click="items.splice(i, 1)"><TrashIcon class="w-4 h-4" /></button>
      <IdrInput v-model="it.amount" input-class="input-num" />
      <IdrInput v-model="it.costAmount" input-class="input-num" />
    </div>
    <div class="flex items-center justify-between">
      <button type="button" class="btn-secondary" @click="add"><PlusIcon class="w-4 h-4" />Item</button>
      <div class="text-sm">Total <b class="num">{{ formatIDR(total) }}</b> / {{ cycleWord }}</div>
    </div>
  </div>
</template>
