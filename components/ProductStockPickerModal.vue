<script setup>
defineEmits(['close', 'add'])

const { data: allItems } = await useFetch('/api/packaging')
const search = ref('')
const onlyInStock = ref(false)
const page = ref(1)
const pageSize = ref(10)

const suppliers = computed(() => {
  const names = [...new Set((allItems.value || []).map((p) => String(p.supplier || '').trim()).filter(Boolean))]
  return names.sort((a, b) => a.localeCompare(b, 'id'))
})
const supplierFilter = ref('')

const filtered = computed(() => {
  const q = search.value.trim().toLowerCase()
  return (allItems.value || [])
    .filter((p) => !onlyInStock.value || Number(p.stockQuantity) > 0)
    .filter((p) => !supplierFilter.value || p.supplier === supplierFilter.value)
    .filter((p) => !q || p.name.toLowerCase().includes(q) || (p.supplier || '').toLowerCase().includes(q))
    .slice()
    .sort((a, b) => {
      const as = Number(a.stockQuantity) > 0 ? 0 : 1
      const bs = Number(b.stockQuantity) > 0 ? 0 : 1
      if (as !== bs) return as - bs
      return String(a.name || '').localeCompare(String(b.name || ''), 'id')
    })
})

const total = computed(() => filtered.value.length)
const paged = computed(() => {
  const start = (page.value - 1) * pageSize.value
  return filtered.value.slice(start, start + pageSize.value)
})
watch([search, onlyInStock, supplierFilter, pageSize], () => {
  page.value = 1
})

const columns = [
  { key: 'name', label: 'Barang' },
  { key: 'stock', label: 'Stok' },
  { key: 'supplier', label: 'Supplier' },
  { key: 'price', label: 'Harga', num: true }
]
const rows = computed(() => paged.value.map((p) => {
  const stock = `${formatNumber(Number(p.stockQuantity) || 0)} ${p.unit}`
  return {
    key: p.id,
    item: p,
    title: p.name,
    note: Number(p.unitsPerPurchase) > 1 ? `per ${p.unit}, 1 ${p.purchaseUnit || 'roll'} ${formatNumber(p.unitsPerPurchase)} ${p.unit}` : `per ${p.unit}`,
    meta: [`Stok ${stock}`, p.supplier].filter(Boolean).join(', '),
    value: formatIDR(p.pricePerUnit),
    cells: { stock, supplier: p.supplier }
  }
}))
</script>

<template>
  <PickerModal
    v-model:search="search"
    v-model:page="page"
    v-model:page-size="pageSize"
    title="Pilih barang dari stok"
    subtitle="RAB dan paket tidak memotong stok"
    :columns="columns"
    :rows="rows"
    :total="total"
    @close="$emit('close')"
    @add="(list) => $emit('add', list)"
  >
    <template #filters>
      <AppSelect v-model="supplierFilter" class="col-span-2 sm:w-56" :options="[{ value: '', label: 'Semua supplier' }, ...suppliers]" search-placeholder="Cari supplier…" aria-label="Supplier" />
    </template>
    <template #note>
      <label class="flex w-fit items-center gap-2.5 text-sm"><input v-model="onlyInStock" type="checkbox" class="check" />Hanya yang ada stok</label>
    </template>
    <template #empty>
      {{ allItems?.length ? 'Tidak ada barang yang cocok.' : 'Belum ada barang di stok.' }}
      <NuxtLink v-if="!allItems?.length" to="/products" class="link-action mt-1 block">Buka stok</NuxtLink>
    </template>
  </PickerModal>
</template>
