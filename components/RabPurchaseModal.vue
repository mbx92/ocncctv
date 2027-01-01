<script setup>
import { CheckIcon, ChevronDownIcon, ClipboardDocumentIcon } from '@heroicons/vue/24/outline'
import { copyText } from '~/composables/copyText.js'
import { buyNote, buyQuantityFor, shoppingListText } from '~/utils/rabStock.js'

// Kebutuhan proyek: stok dipakai dulu, yang dibeli hanya kekurangannya dengan harga di nota.
const props = defineProps({
  projectId: { type: [Number, String], required: true },
  projectName: { type: String, default: '' }
})
const emit = defineEmits(['close', 'saved'])

const { data: suppliers, refresh: refreshSuppliers } = await useFetch('/api/suppliers')
const draft = ref(null)
const rows = ref([])
const loading = ref(true)
const saving = ref(false)
const error = ref('')
const tried = ref(false)
const showSuppliers = ref(false)
// HP: daftar stok dilipat supaya barang yang dibeli langsung terlihat.
const stockOpen = ref(false)
const form = ref({ date: todayStr(), supplier: '', shippingFee: 0, platformFee: 0 })

const shortUnit = (line) => (line.metersPerRoll ? 'm' : line.stockUnit || line.unit)
const fromStockOf = (row) => Math.min(Math.max(Math.round(Number(row.fromStock) || 0), 0), row.line.fromStock)
const quantityOf = (row) => Math.max(Math.round(Number(row.quantity) || 0), 0)
const amountOf = (row) => quantityOf(row) * row.price
const noteOf = (row) => buyNote(row.line, fromStockOf(row), quantityOf(row))
const needsPrice = (row) => tried.value && row.checked && !row.price

const stockRows = computed(() => rows.value.filter((row) => row.line.fromStock > 0))
const buyRows = computed(() => rows.value.filter((row) => buyQuantityFor(row.line, fromStockOf(row)) > 0))
const chosen = computed(() => buyRows.value.filter((row) => row.checked))
const allChosen = computed(() => chosen.value.length === buyRows.value.length)
const fees = computed(() => form.value.shippingFee + form.value.platformFee)
const totals = computed(() => {
  const goods = chosen.value.reduce((sum, row) => sum + amountOf(row), 0)
  const rab = chosen.value.reduce((sum, row) => sum + quantityOf(row) * row.line.unitPrice, 0)
  return { rab, diff: chosen.value.length && chosen.value.every((row) => row.price) ? rab - goods : null, total: goods + fees.value }
})
const stockText = computed(() => `${stockRows.value.length} barang diambil dari stok`)

function applyDraft(data) {
  draft.value = data
  rows.value = data.lines.map((line) => ({ line, checked: true, fromStock: line.fromStock, quantity: line.quantity, price: 0 }))
  tried.value = false
}
async function load() {
  loading.value = true
  error.value = ''
  try {
    applyDraft(await $fetch(`/api/products/${props.projectId}/rab-purchase-draft`))
    const names = (suppliers.value || []).map((s) => s.name)
    form.value.supplier = names.includes(draft.value.suggestedSupplier) ? draft.value.suggestedSupplier : names[0] || ''
  } catch (e) {
    error.value = e.data?.statusMessage || 'Gagal memuat kebutuhan proyek'
  } finally {
    loading.value = false
  }
}
onMounted(load)

function setFromStock(row, value) {
  row.fromStock = Math.min(Math.max(Math.round(Number(value) || 0), 0), row.line.fromStock)
  row.quantity = buyQuantityFor(row.line, row.fromStock)
}
function chooseAll(on) {
  for (const row of buyRows.value) row.checked = on
}

// Untuk dikirim ke supplier sebelum ada nota, jadi harganya tidak ikut.
function copyShoppingList() {
  const items = chosen.value.map((row) => ({ name: row.line.name, quantity: quantityOf(row), unit: row.line.unit }))
  copyText(shoppingListText(items), `${items.filter((item) => item.quantity).length} barang disalin`)
}

async function onSupplierCreated(created) {
  await refreshSuppliers()
  if (created?.name) form.value.supplier = created.name
}
async function onSupplierRemoved() {
  await refreshSuppliers()
  const names = (suppliers.value || []).map((s) => s.name)
  if (!names.includes(form.value.supplier)) form.value.supplier = names[0] || ''
}

async function submit() {
  tried.value = true
  error.value = ''
  if (chosen.value.some((row) => !row.price || !quantityOf(row))) {
    error.value = chosen.value.some((row) => !row.price) ? 'Isi harga di nota untuk semua barang yang dicentang.' : 'Isi jumlah beli untuk semua barang yang dicentang.'
    return
  }
  saving.value = true
  try {
    const { purchase } = await $fetch(`/api/products/${props.projectId}/purchases/from-rab`, {
      method: 'POST',
      body: {
        ...form.value,
        notes: `Kebutuhan proyek, ${draft.value.projectName || props.projectName}`,
        items: chosen.value.map((row) => ({ key: row.line.key, quantity: quantityOf(row), unitPrice: row.price, fromStock: fromStockOf(row) })),
        category: 'packaging'
      }
    })
    emit('saved')
    const rest = await $fetch(`/api/products/${props.projectId}/rab-purchase-draft`).catch(() => null)
    const left = rest?.lines.filter((line) => line.quantity > 0).length || 0
    useToast().success(`Pembelian tercatat, ${formatIDR(purchase.totalAmount)}.${left ? ` ${left} barang tersisa untuk nota berikutnya.` : ''}`)
    if (!left) return emit('close')
    applyDraft(rest)
    form.value = { ...form.value, shippingFee: 0, platformFee: 0 }
  } catch (e) {
    error.value = e.data?.statusMessage || 'Gagal mencatat pembelian'
  } finally {
    saving.value = false
  }
}
</script>

<template>
  <AppModal title="Beli kebutuhan proyek" subtitle="Stok dipakai dulu, yang dibeli hanya kekurangannya." size="lg" @close="emit('close')">
    <p v-if="loading" class="py-10 text-center text-sm text-ink-500" role="status">Memuat kebutuhan proyek…</p>
    <div v-else-if="!draft" class="space-y-4">
      <p class="note-box bg-red-100 text-red-600" role="alert">{{ error }}</p>
      <div class="flex justify-end"><button type="button" class="btn-secondary" @click="emit('close')">Tutup</button></div>
    </div>
    <form v-else class="space-y-5" novalidate @submit.prevent="submit">
      <section v-if="stockRows.length">
        <h3 class="mb-2 text-sm font-semibold" :class="{ 'max-md:hidden': buyRows.length }">{{ buyRows.length ? 'Diambil dari stok' : stockText }}</h3>
        <button v-if="buyRows.length" type="button" class="note-box flex w-full items-center justify-between gap-3 bg-green-100 text-left font-medium text-green-700 touch-manipulation md:hidden" :aria-expanded="stockOpen" @click="stockOpen = !stockOpen">{{ stockText }}<ChevronDownIcon class="h-4 w-4 shrink-0 transition-transform" :class="{ 'rotate-180': stockOpen }" /></button>
        <div :class="{ 'max-md:hidden': buyRows.length && !stockOpen, 'max-md:mt-2': buyRows.length }">
        <ul class="divide-y divide-ink-200 rounded-panel border border-ink-200">
          <li v-for="row in stockRows" :key="row.line.key" class="flex items-center justify-between gap-3 px-3 py-2.5 md:px-4">
            <div class="min-w-0">
              <p class="break-words text-sm font-medium">{{ row.line.name }}</p>
              <p class="text-xs text-ink-500">butuh {{ formatNumber(row.line.remaining) }} {{ shortUnit(row.line) }}, tersedia {{ formatNumber(row.line.stockAvailable) }}</p>
            </div>
            <label class="unit-input w-28 shrink-0"><input :value="row.fromStock" type="number" min="0" :max="row.line.fromStock" step="1" inputmode="numeric" :aria-label="`Dari stok: ${row.line.name}`" @change="setFromStock(row, $event.target.value); $event.target.value = row.fromStock" />{{ shortUnit(row.line) }}</label>
          </li>
        </ul>
        <p class="mt-2 text-xs text-ink-500">Barangnya tidak ada atau rusak? Kurangi angkanya, jumlah beli ikut naik.</p>
        </div>
      </section>

      <p v-if="!buyRows.length" class="note-box bg-green-100 text-green-700">Semua cukup dari stok, tidak ada yang perlu dibeli. Stok berkurang saat proyek selesai.</p>
      <template v-else>
        <section>
          <div class="mb-2 flex items-center justify-between gap-3">
            <h3 class="text-sm font-semibold">Dibeli</h3>
            <button type="button" class="link-add disabled:cursor-not-allowed disabled:opacity-50" :disabled="!chosen.some(quantityOf)" @click="copyShoppingList"><ClipboardDocumentIcon />Salin daftar belanja</button>
          </div>
          <!-- HP -->
          <ul class="divide-y divide-ink-200 border-b border-ink-200 md:hidden">
            <li v-for="row in buyRows" :key="row.line.key" class="flex items-start gap-3 py-3">
              <input v-model="row.checked" type="checkbox" class="check mt-0.5" :aria-label="`Pilih ${row.line.name}`" />
              <div class="min-w-0 flex-1">
                <div class="flex items-start justify-between gap-3 text-sm"><span class="min-w-0 break-words font-medium">{{ row.line.name }}</span><span class="shrink-0 font-semibold">{{ row.checked && row.price ? formatIDR(amountOf(row)) : '–' }}</span></div>
                <p class="text-xs text-ink-500">{{ noteOf(row) }}</p>
                <div v-if="row.checked" class="mt-2 grid grid-cols-[6.5rem_minmax(0,1fr)] gap-2">
                  <label class="block"><span class="mb-1 block text-xs text-ink-500">Beli</span><span class="unit-input"><input v-model.number="row.quantity" type="number" min="1" step="1" inputmode="numeric" />{{ row.line.unit }}</span></label>
                  <label class="block"><span class="mb-1 block text-xs text-ink-500">Harga di nota</span><IdrInput v-model="row.price" blank-zero placeholder="isi" :input-class="needsPrice(row) ? 'w-full !border-red-500' : 'w-full'" /></label>
                </div>
                <p v-if="row.checked && !row.price" class="mt-1.5 text-xs"><span v-if="needsPrice(row)" class="text-red-600">Isi harga dari nota. </span><button type="button" class="link-action !text-xs" @click="row.price = row.line.unitPrice">Sama dengan RAB, {{ formatIDR(row.line.unitPrice) }}</button></p>
              </div>
            </li>
          </ul>
          <!-- Desktop -->
          <div class="hidden overflow-hidden rounded-panel border border-ink-200 md:block">
            <table class="table-std">
              <thead class="bg-ink-50">
                <tr>
                  <th class="w-10"><input type="checkbox" class="check align-middle" aria-label="Pilih semua" :checked="allChosen" :indeterminate="chosen.length > 0 && !allChosen" @change="chooseAll($event.target.checked)" /></th>
                  <th>Barang</th><th>Beli</th><th class="text-right">Harga di nota</th><th class="text-right">Jumlah</th>
                </tr>
              </thead>
              <tbody>
                <tr v-for="row in buyRows" :key="row.line.key">
                  <td><input v-model="row.checked" type="checkbox" class="check align-middle" :aria-label="`Pilih ${row.line.name}`" /></td>
                  <td><span class="block font-medium">{{ row.line.name }}</span><span class="block text-xs text-ink-500">{{ noteOf(row) }}</span></td>
                  <td><label class="unit-input w-24"><input v-model.number="row.quantity" type="number" min="1" step="1" inputmode="numeric" :disabled="!row.checked" :aria-label="`Jumlah beli ${row.line.name}`" />{{ row.line.unit }}</label></td>
                  <td class="text-right">
                    <IdrInput v-model="row.price" blank-zero placeholder="isi" class="ml-auto w-36" :disabled="!row.checked" :aria-label="`Harga di nota ${row.line.name}`" :input-class="needsPrice(row) ? 'w-full !border-red-500' : 'w-full'" />
                    <button v-if="row.checked && !row.price" type="button" class="link-action mt-1 !text-xs" @click="row.price = row.line.unitPrice">Sama dengan RAB {{ formatNumber(row.line.unitPrice) }}</button>
                    <span v-else class="mt-1 block text-xs leading-5 text-ink-500">RAB {{ formatNumber(row.line.unitPrice) }}</span>
                  </td>
                  <td class="num font-medium">{{ row.checked && row.price ? formatIDR(amountOf(row)) : '–' }}</td>
                </tr>
              </tbody>
            </table>
          </div>
        </section>

        <div class="grid grid-cols-2 gap-3 md:grid-cols-4">
          <div class="date-field col-span-2 md:col-span-1"><span class="label">Tanggal nota</span><DateInput v-model="form.date" required /></div>
          <div class="col-span-2 min-w-0 md:col-span-1">
            <div class="flex items-baseline justify-between"><span class="label">Supplier</span><button type="button" class="link-action" @click="showSuppliers = true">Kelola</button></div>
            <AppSelect v-model="form.supplier" :options="(suppliers || []).map((s) => ({ value: s.name, label: s.name }))" placeholder="Pilih supplier" search-placeholder="Cari supplier…" required aria-label="Supplier" />
          </div>
          <label class="block"><span class="label">Ongkir</span><IdrInput v-model="form.shippingFee" input-class="w-full" /></label>
          <label class="block"><span class="label">Biaya platform</span><IdrInput v-model="form.platformFee" input-class="w-full" /></label>
        </div>

        <div>
          <dl class="sum-box">
            <div><dt>Perkiraan di RAB</dt><dd>{{ formatIDR(totals.rab) }}</dd></div>
            <div v-if="totals.diff"><dt>{{ totals.diff > 0 ? 'Lebih murah dari RAB' : 'Lebih mahal dari RAB' }}</dt><dd :class="totals.diff > 0 ? 'text-green-600' : 'text-red-600'">{{ formatIDR(Math.abs(totals.diff)) }}</dd></div>
            <div v-if="fees"><dt>Ongkir dan biaya platform</dt><dd>{{ formatIDR(fees) }}</dd></div>
            <div class="sum-box__total"><dt>Total dibayar</dt><dd>{{ formatIDR(totals.total) }}</dd></div>
          </dl>
          <p class="mt-2 text-xs text-ink-500">Cocokkan total ini dengan nota atau mutasi bank.</p>
        </div>
      </template>

      <p v-if="error" class="note-box bg-red-100 text-red-600" role="alert">{{ error }}</p>
      <div class="flex flex-wrap items-center justify-end gap-2">
        <p v-if="buyRows.length" class="w-full text-center text-sm text-ink-500 sm:mr-auto sm:w-auto">{{ chosen.length }} dari {{ buyRows.length }} barang dipilih</p>
        <button type="button" class="btn-secondary max-sm:flex-1" @click="emit('close')">{{ buyRows.length ? 'Batal' : 'Tutup' }}</button>
        <button v-if="buyRows.length" type="submit" class="btn-primary max-sm:flex-1" :disabled="saving || !chosen.length"><CheckIcon />{{ saving ? 'Mencatat…' : chosen.length ? `Catat ${chosen.length} barang` : 'Pilih barang' }}</button>
      </div>
    </form>
    <SupplierManageModal v-if="showSuppliers" nested @close="showSuppliers = false" @created="onSupplierCreated" @changed="refreshSuppliers" @removed="onSupplierRemoved" />
  </AppModal>
</template>
