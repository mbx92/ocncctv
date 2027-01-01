<script setup>
import { CheckIcon } from '@heroicons/vue/24/outline'

// Rincian stok satu barang RAB, dan pencocokan bila namanya beda dengan barang di stok.
const props = defineProps({
  line: { type: Object, required: true },
  stock: { type: Object, required: true }
})
const emit = defineEmits(['close', 'linked'])

const NONE = 'none'
// Baris yang dipilih langsung dari stok tidak perlu dicocokkan.
const fixed = computed(() => Boolean(props.line.packagingId))
const matching = ref(!props.stock.packagingId && !props.stock.skipped && props.stock.suggestions.length > 0)
const options = ref(props.stock.suggestions)
const search = ref('')
const allItems = ref(null)
const choice = ref(props.stock.suggestions[0]?.id ?? NONE)
const saving = ref(false)
const error = ref('')

const unit = computed(() => props.stock.unit)
const amount = (value, u = unit.value) => `${formatNumber(value)} ${u}`
const boxes = computed(() => [
  { label: 'Butuh', value: amount(props.stock.required), class: 'bg-ink-50' },
  { label: 'Dari stok', value: amount(props.stock.fromStock), class: 'bg-green-100 text-green-700' },
  { label: 'Beli', value: amount(props.stock.buy, props.stock.buyUnit), class: 'bg-accent-100 text-accent-700' }
])
const shown = computed(() => {
  const q = search.value.trim().toLowerCase()
  if (!q || !allItems.value) return options.value
  return allItems.value.filter((p) => p.name.toLowerCase().includes(q)).slice(0, 8)
})

async function startMatching() {
  error.value = ''
  choice.value = props.stock.packagingId || props.stock.suggestions[0]?.id || NONE
  matching.value = true
  await loadItems()
}
async function loadItems() {
  if (allItems.value) return
  try {
    allItems.value = (await $fetch('/api/packaging')).map((p) => ({ id: p.id, name: p.name, unit: p.unit, free: p.freeQuantity }))
    const current = allItems.value.find((p) => p.id === props.stock.packagingId)
    if (current && !options.value.some((p) => p.id === current.id)) options.value = [current, ...options.value]
  } catch {
    error.value = 'Daftar stok gagal dimuat'
  }
}
onMounted(() => { if (matching.value) loadItems() })

async function save() {
  saving.value = true
  error.value = ''
  try {
    await $fetch('/api/stock-links', {
      method: 'PUT',
      body: { name: props.line.name, code: props.line.code, packagingId: choice.value === NONE ? null : choice.value }
    })
    emit('linked')
    emit('close')
  } catch (e) {
    error.value = e.data?.statusMessage || 'Gagal menyimpan pilihan'
  } finally {
    saving.value = false
  }
}
</script>

<template>
  <AppModal :title="line.name" :subtitle="matching ? 'Pilih barang yang sama di stok' : 'Stok untuk RAB ini'" @close="emit('close')">
    <form v-if="matching" class="space-y-4" @submit.prevent="save">
      <p class="text-sm text-ink-600">Nama di katalog supplier kadang beda dengan nama di stok. Pilih barang yang sama supaya jumlahnya bisa dicek.</p>
      <input v-model="search" type="search" class="input" autocomplete="off" placeholder="Cari barang stok" aria-label="Cari barang stok" />
      <div class="space-y-2" role="radiogroup" aria-label="Barang stok">
        <label v-for="p in shown" :key="p.id" class="flex cursor-pointer items-center gap-3 rounded-panel border p-3" :class="choice === p.id ? 'border-accent-500 bg-accent-50' : 'border-ink-200'">
          <input v-model="choice" type="radio" name="stock-match" :value="p.id" class="h-4 w-4 shrink-0 accent-accent-500" />
          <span class="min-w-0 flex-1 break-words text-sm font-semibold">{{ p.name }}</span>
          <span class="badge whitespace-nowrap" :class="p.free > 0 ? 'bg-green-100 text-green-700' : 'bg-ink-200 text-ink-700'">{{ p.free > 0 ? `${formatNumber(p.free)} ${p.unit} tersedia` : 'kosong' }}</span>
        </label>
        <p v-if="search.trim() && !shown.length" class="py-2 text-sm text-ink-500">Tidak ada barang yang cocok.</p>
        <label class="flex cursor-pointer items-center gap-3 rounded-panel border p-3" :class="choice === NONE ? 'border-accent-500 bg-accent-50' : 'border-ink-200'">
          <input v-model="choice" type="radio" name="stock-match" :value="NONE" class="h-4 w-4 shrink-0 accent-accent-500" />
          <span class="text-sm font-semibold">Tidak ada yang sama, beli baru</span>
        </label>
      </div>
      <p class="text-xs text-ink-500">Pilihan ini diingat untuk RAB berikutnya.</p>
      <p v-if="error" class="text-sm text-red-600" role="alert">{{ error }}</p>
      <div class="flex justify-end gap-2">
        <button type="button" class="btn-secondary" @click="emit('close')">Batal</button>
        <button type="submit" class="btn-primary" :disabled="saving"><CheckIcon />{{ saving ? 'Menyimpan…' : 'Pakai pilihan ini' }}</button>
      </div>
    </form>

    <div v-else class="space-y-4">
      <div class="grid grid-cols-3 gap-2">
        <div v-for="b in boxes" :key="b.label" class="rounded-panel p-3" :class="b.class">
          <span class="block text-xs">{{ b.label }}</span>
          <span class="block text-lg font-semibold sm:text-xl">{{ b.value }}</span>
        </div>
      </div>
      <dl v-if="stock.packagingId" class="divide-y divide-ink-200 text-sm">
        <div class="flex justify-between gap-3 py-2.5"><dt>Ada di gudang</dt><dd class="font-medium">{{ amount(stock.stock) }}</dd></div>
        <div class="flex justify-between gap-3 py-2.5">
          <dt>Dipesan proyek lain<span v-for="p in stock.reservedBy" :key="p.projectId" class="block text-xs text-ink-500">{{ p.name }}, {{ amount(p.quantity) }}</span></dt>
          <dd class="font-medium whitespace-nowrap">{{ amount(stock.reserved) }}</dd>
        </div>
        <div class="flex justify-between gap-3 py-2.5 font-semibold"><dt>Bebas dipakai</dt><dd>{{ amount(stock.free) }}</dd></div>
      </dl>
      <p v-if="stock.leftover" class="text-sm text-ink-600">1 {{ stock.buyUnit }} berisi {{ formatNumber(stock.perRoll) }} m. Sisa {{ formatNumber(stock.leftover) }} m masuk stok.</p>
      <p v-if="stock.drafts.length && stock.stock > 0" class="note-box bg-amber-100 text-amber-800">RAB {{ stock.drafts.join(', ') }} juga memakai barang ini, tetapi belum deal. Stok dipesan oleh yang deal lebih dulu.</p>
      <div v-if="!fixed" class="flex items-center justify-between gap-3 rounded-panel border border-ink-200 p-3">
        <div class="min-w-0">
          <span class="block text-xs text-ink-500">Dicocokkan dengan barang stok</span>
          <span class="block break-words text-sm font-semibold">{{ stock.packagingName || 'Belum ada di stok' }}</span>
        </div>
        <button type="button" class="link-action" @click="startMatching">{{ stock.packagingId ? 'Ganti' : 'Pilih' }}</button>
      </div>
    </div>
  </AppModal>
</template>
