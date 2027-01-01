<script setup>
import { CheckIcon } from '@heroicons/vue/24/outline'

// pair: dua pelanggan yang mungkin sama. Dengan `pick`, pelanggan kedua dipilih dari `others`.
const props = defineProps({
  pair: { type: Array, required: true },
  others: { type: Array, default: () => [] },
  pick: { type: Boolean, default: false }
})
const emit = defineEmits(['close', 'merged', 'distinct'])

const otherId = ref(null)
const two = computed(() => (props.pick ? [props.pair[0], props.others.find((c) => c.id === otherId.value)].filter(Boolean) : props.pair))
const keepId = ref(props.pair[0].id)
watch(otherId, () => { keepId.value = props.pair[0].id })
const keep = computed(() => two.value.find((c) => c.id === keepId.value))
const from = computed(() => two.value.find((c) => c.id !== keepId.value))
const busy = ref(false)
const errorMsg = ref('')
async function run(call) {
  busy.value = true
  errorMsg.value = ''
  try {
    await call()
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal menyimpan'
  } finally {
    busy.value = false
  }
}
const merge = () => run(async () => {
  const { id, name } = keep.value
  await $fetch(`/api/customers/${id}/merge`, { method: 'POST', body: { fromId: from.value.id } })
  emit('merged', { id, name })
})
const distinct = () => run(async () => {
  await $fetch('/api/customers/distinct', { method: 'POST', body: { ids: props.pair.map((c) => c.id) } })
  emit('distinct')
})
</script>

<template>
  <AppModal title="Gabungkan pelanggan" :subtitle="two.length > 1 ? 'Nama mana yang dipakai?' : 'Pilih data lain dari pelanggan yang sama'" @close="emit('close')">
    <form class="space-y-4" @submit.prevent="merge">
      <AppSelect v-if="pick" v-model="otherId" :options="others.map((c) => ({ value: c.id, label: c.name, hint: c.work }))" searchable placeholder="Pilih pelanggan" search-placeholder="Cari pelanggan…" aria-label="Pelanggan yang digabung" />
      <div v-if="two.length > 1" class="space-y-2" role="radiogroup" aria-label="Nama yang dipakai">
        <label v-for="c in two" :key="c.id" class="flex cursor-pointer items-center gap-3 rounded-panel border p-3" :class="keepId === c.id ? 'border-accent-500 bg-accent-50' : 'border-ink-200 hover:border-ink-300'">
          <input v-model="keepId" type="radio" name="keep-customer" :value="c.id" class="h-5 w-5 shrink-0 accent-accent-500" />
          <span class="min-w-0"><span class="block text-sm font-semibold break-words">{{ c.name }}</span><span class="block text-xs text-ink-500">{{ c.work || 'Belum ada pekerjaan' }}</span></span>
        </label>
      </div>
      <p v-if="two.length > 1" class="text-sm text-ink-600">Semua RAB, proyek, tagihan, dan perangkat pindah ke {{ keep?.name }}. Nama di invoice dan kwitansi yang sudah terbit tidak berubah. Penggabungan tidak bisa dibatalkan.</p>
      <p v-if="errorMsg" class="note-box bg-red-100 text-red-600" role="alert">{{ errorMsg }}</p>
      <div class="flex flex-wrap justify-end gap-2">
        <button v-if="pick" type="button" class="btn-secondary" @click="emit('close')">Batal</button>
        <button v-else type="button" class="btn-secondary" :disabled="busy" @click="distinct">Bukan pelanggan yang sama</button>
        <button type="submit" class="btn-primary" :disabled="busy || two.length < 2"><CheckIcon />Gabungkan</button>
      </div>
    </form>
  </AppModal>
</template>
