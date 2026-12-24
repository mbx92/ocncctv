<script setup>
defineEmits(['close', 'add'])

const { data: meta } = await useFetch('/api/catalog')
const sheets = computed(() => meta.value?.sheets || [])

const filters = ref({ q: '', sheetKey: '', category: '' })
const page = ref(1)
const pageSize = ref(10)
const items = ref([])
const total = ref(0)
const categories = ref([])
const loading = ref(false)
const errorMsg = ref('')
let timer

const source = ref('database')
const canQuery = computed(
  () => !!filters.value.sheetKey || !!filters.value.category || filters.value.q.trim().length >= 2
)

const query = computed(() => ({
  q: filters.value.q.trim(),
  sheetKey: filters.value.sheetKey,
  category: filters.value.category,
  page: page.value,
  pageSize: pageSize.value
}))

function scheduleFetch() {
  clearTimeout(timer)
  timer = setTimeout(fetchItems, 250)
}

async function fetchItems() {
  if (!canQuery.value) {
    items.value = []
    total.value = 0
    if (!filters.value.sheetKey) categories.value = []
    errorMsg.value = ''
    return
  }
  loading.value = true
  errorMsg.value = ''
  try {
    const data = await $fetch('/api/catalog/search', { query: query.value })
    items.value = data.items || []
    total.value = data.total || 0
    source.value = data.source || 'database'
    if (Array.isArray(data.categories)) categories.value = data.categories
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal memuat katalog'
    items.value = []
    total.value = 0
  } finally {
    loading.value = false
  }
}

watch(
  () => filters.value.sheetKey,
  () => {
    filters.value.category = ''
    page.value = 1
    scheduleFetch()
  }
)
watch(
  () => [filters.value.q, filters.value.category],
  () => {
    page.value = 1
    scheduleFetch()
  }
)
watch(page, scheduleFetch)
watch(pageSize, () => {
  page.value = 1
  scheduleFetch()
})
onUnmounted(() => clearTimeout(timer))

const columns = [
  { key: 'name', label: 'Barang' },
  { key: 'code', label: 'Kode' },
  { key: 'brand', label: 'Brand' },
  { key: 'category', label: 'Jenis' },
  { key: 'price', label: 'Modal', num: true }
]
const rows = computed(() => items.value.map((item) => ({
  key: catalogItemKey(item),
  item,
  title: item.name,
  note: item.metersPerRoll ? `1 roll ${item.metersPerRoll} meter` : '',
  meta: [item.code, item.sheetLabel, item.category].filter(Boolean).join(', '),
  value: formatIDR(item.supplierPrice),
  valueNote: item.metersPerRoll ? 'per roll' : '',
  cells: { code: item.code, brand: item.sheetLabel, category: item.category }
})))
</script>

<template>
  <PickerModal
    v-model:search="filters.q"
    v-model:page="page"
    v-model:page-size="pageSize"
    title="Katalog supplier"
    subtitle="Centang beberapa barang lalu tambahkan sekaligus"
    search-placeholder="Kode atau nama barang"
    :columns="columns"
    :rows="rows"
    :total="total"
    :loading="loading"
    @close="$emit('close')"
    @add="(list) => $emit('add', list)"
  >
    <template #filters>
      <AppSelect v-model="filters.sheetKey" class="sm:w-44" :options="[{ value: '', label: 'Semua brand' }, ...sheets.map((s) => ({ value: s.key, label: s.label }))]" search-placeholder="Cari brand…" aria-label="Brand" />
      <AppSelect v-model="filters.category" class="sm:w-44" :options="[{ value: '', label: 'Semua jenis' }, ...categories]" :disabled="!categories.length" search-placeholder="Cari jenis…" aria-label="Jenis" />
    </template>
    <template v-if="source === 'remote' && total" #note>
      <p class="note-box bg-amber-100 text-amber-700">Harga ini langsung dari Google Sheets dan belum tersimpan di OCN.</p>
    </template>
    <template #empty>
      <span v-if="errorMsg" class="text-red-600">{{ errorMsg }} <button type="button" class="link-action" @click="fetchItems">Coba lagi</button></span>
      <template v-else>{{ canQuery ? 'Tidak ada barang yang cocok.' : 'Pilih brand, atau ketik minimal 2 huruf.' }}</template>
    </template>
  </PickerModal>
</template>
