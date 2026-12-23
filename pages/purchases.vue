<script setup>
import { AdjustmentsHorizontalIcon, CheckIcon, ClipboardDocumentIcon, MagnifyingGlassIcon, PencilSquareIcon, PlusIcon, TrashIcon, TruckIcon } from '@heroicons/vue/24/outline'
import { PERIOD_OPTIONS, inPeriod } from '~/utils/period.js'
import { shortDate } from '~/utils/dateText.js'
import { sanitizeText } from '~/utils/sanitizeText.js'
import { purchasePriceOf, purchaseUnitOf, purchaseStockMultiplier } from '~/utils/cableRoll.js'

const { data: purchases, refresh } = await useFetch('/api/purchases')
const { data: materials } = await useFetch('/api/materials')
const { data: packagingItems } = await useFetch('/api/packaging')
const { data: projects } = await useFetch('/api/products')
const { data: suppliers, refresh: refreshSuppliers } = await useFetch('/api/suppliers')
const { data: categories, refresh: refreshCategories } = await useFetch('/api/expense-categories')

const cleanPurchases = computed(() =>
  (purchases.value || []).map((p) => ({
    ...p,
    supplier: sanitizeText(p.supplier) || p.supplier || '',
    notes: p.notes ? sanitizeText(p.notes) : p.notes,
    lines: (p.lines || []).map((l) => ({
      ...l,
      itemName: sanitizeText(l.itemName) || l.itemName || '(barang dihapus)',
      unit: sanitizeText(l.unit) || l.unit || ''
    }))
  }))
)

const today = todayStr()
const search = ref('')
const supplierFilter = ref('')
const period = ref('')
const dateFrom = ref('')
const dateTo = ref('')
const showFilters = ref(false)
const supplierOptions = computed(() => [
  { value: '', label: 'Semua supplier' },
  ...[...new Set(cleanPurchases.value.map((p) => p.supplier).filter(Boolean))].sort((a, b) => a.localeCompare(b, 'id'))
])
const filtered = computed(() => {
  const q = search.value.trim().toLowerCase()
  return cleanPurchases.value.filter((p) =>
    (!supplierFilter.value || p.supplier === supplierFilter.value) &&
    inPeriod(p.date, period.value, { today, from: dateFrom.value, to: dateTo.value }) &&
    (!q || [p.supplier, p.projectName, p.notes, ...p.lines.map((l) => l.itemName)].some((v) => String(v || '').toLowerCase().includes(q))))
})
const { page, pageSize, paged, total, totalPages, rangeStart, rangeEnd, reset } = usePagination(filtered, 10)
watch([search, supplierFilter, period, dateFrom, dateTo], reset)
const { purchaseTabs, refreshSummary } = useStockSummary()
const tabs = computed(() => purchaseTabs.value.map((t) => (t.countKey ? { ...t, count: cleanPurchases.value.length } : t)))
watch(cleanPurchases, () => refreshSummary())

const fees = (p) => (p.shippingFee || 0) + (p.platformFee || 0)
const feeText = (p) => [p.shippingFee && `ongkir ${formatIDR(p.shippingFee)}`, p.platformFee && `biaya platform ${formatIDR(p.platformFee)}`].filter(Boolean).join(', ')
const lineTitle = (l) => `${l.itemName}, ${formatNumber(l.quantity)} ${l.unit}`.trim()
function lineNote(p, l) {
  return [
    `${formatIDR(l.unitPrice)}${l.unit ? ` per ${l.unit}` : ''}`,
    p.projectName && Number(l.stockQuantity) > 0 && `${formatNumber(l.stockQuantity)} masuk stok`,
    l.lotCode
  ].filter(Boolean).join(', ')
}
function rowActions(p) {
  return [
    { label: 'Ubah pembelian', icon: PencilSquareIcon, onClick: () => openEdit(p) },
    { label: 'Salin nama barang', icon: ClipboardDocumentIcon, disabled: !p.lines?.length, onClick: () => copyPurchaseItems(p) },
    { label: 'Hapus pembelian', icon: TrashIcon, danger: true, onClick: () => remove(p) }
  ]
}

const showForm = ref(false)
const showSuppliers = ref(false)
const showCategories = ref(false)
const editing = ref(null)
const form = ref({})
const errorMsg = ref('')
const saving = ref(false)

const knownSupplierNames = computed(() => new Set((suppliers.value || []).map((s) => s.name)))
const orphanSupplier = computed(() => {
  const name = form.value.supplier
  if (!name) return ''
  return knownSupplierNames.value.has(name) ? '' : name
})

function emptyLine() {
  return {
    itemType: 'packaging',
    materialId: '',
    packagingId: '',
    quantity: 0,
    stockQuantity: 0,
    unitPrice: 0
  }
}
function openAdd() {
  editing.value = null
  form.value = {
    date: todayStr(),
    supplier: suppliers.value?.[0]?.name || '',
    category: 'packaging',
    projectId: '',
    notes: '',
    shippingFee: 0,
    platformFee: 0,
    lines: [emptyLine()]
  }
  errorMsg.value = ''
  showForm.value = true
}

function dateInputValue(value) {
  const m = String(value || '').match(/^(\d{4}-\d{2}-\d{2})/)
  return m ? m[1] : todayStr()
}

function fallbackCategory(p) {
  if (p.expenseCategory) return p.expenseCategory
  const hasPackaging = (p.lines || []).some((l) => l.itemType === 'packaging')
  const hasMaterial = (p.lines || []).some((l) => l.itemType === 'material')
  if (hasMaterial && !hasPackaging) return 'material'
  return 'packaging'
}

function openEdit(p) {
  editing.value = p
  form.value = {
    date: dateInputValue(p.date),
    supplier: p.supplier || '',
    category: fallbackCategory(p),
    projectId: p.projectId || '',
    notes: p.notes || '',
    shippingFee: p.shippingFee || 0,
    platformFee: p.platformFee || 0,
    lines: (p.lines || []).length
      ? p.lines.map((l) => ({
          itemType: l.itemType === 'material' ? 'material' : 'packaging',
          materialId: l.materialId || '',
          packagingId: l.packagingId || '',
          quantity: purchaseQty(l.quantity),
          stockQuantity: purchaseQty(l.stockQuantity),
          unitPrice: Math.round(Number(l.unitPrice) || 0)
        }))
      : [emptyLine()]
  }
  errorMsg.value = ''
  showForm.value = true
}

function closeForm() {
  showForm.value = false
  editing.value = null
}

function purchaseItemsText(p) {
  return (p.lines || [])
    .map((l) => {
      const name = String(l.itemName || '').trim()
      if (!name) return ''
      const qty = formatNumber(l.quantity)
      const unit = String(l.unit || '').trim()
      return `${name}, ${qty}${unit ? ` ${unit}` : ''}`
    })
    .filter(Boolean)
    .join('\n')
}

function copyPurchaseItems(p) {
  const n = (p.lines || []).filter((l) => String(l.itemName || '').trim()).length
  copyText(purchaseItemsText(p), n > 1 ? `${n} barang disalin` : 'Nama barang disalin')
}

function onProjectChange() {
  for (const line of form.value.lines || []) {
    line.stockQuantity = form.value.projectId ? 0 : purchaseQty(line.quantity)
  }
}

function purchaseQty(value) {
  const n = Math.round(Number(value) || 0)
  return n > 0 ? n : 0
}

function onQtyInput(line) {
  line.quantity = purchaseQty(line.quantity)
  if (!form.value.projectId) line.stockQuantity = line.quantity
}

function usedQty(line) {
  return Math.max(purchaseQty(line.quantity) - purchaseQty(line.stockQuantity), 0)
}
async function onSupplierCreated(created) {
  await refreshSuppliers()
  form.value.supplier = created.name
}
async function onSupplierRemoved(row) {
  await refreshSuppliers()
  if (form.value.supplier === row.name) form.value.supplier = suppliers.value?.[0]?.name || ''
}
async function onCategoryCreated(created) {
  await refreshCategories()
  form.value.category = created.key
}
async function onCategoryRemoved(row) {
  await refreshCategories()
  if (form.value.category === row.key) form.value.category = 'other'
}

// "2 roll dipakai di proyek, 600 m masuk stok"
function stockNote(line) {
  const item = selectedItem(line)
  const used = usedQty(line)
  const stock = purchaseQty(line.stockQuantity) * purchaseStockMultiplier(item)
  return [
    used && `${formatNumber(used)} ${itemPurchaseUnit(item)} ${form.value.projectId ? 'dipakai di proyek' : 'tidak masuk stok'}`,
    stock && `${formatNumber(stock)} ${item?.unit || itemPurchaseUnit(item)} masuk stok ${line.itemType === 'packaging' ? 'Produk' : 'Perlengkapan'}`
  ].filter(Boolean).join(', ')
}
function setType(line, type) {
  if (line.itemType === type) return
  line.itemType = type
  onTypeChange(line)
}

function itemsFor(line) {
  return line.itemType === 'packaging' ? packagingItems.value || [] : materials.value || []
}
function selectedItem(line) {
  const list = itemsFor(line)
  const id = line.itemType === 'packaging' ? Number(line.packagingId) : Number(line.materialId)
  return list.find((i) => i.id === id) || null
}
function onTypeChange(line) {
  line.materialId = ''
  line.packagingId = ''
  line.unitPrice = 0
  if (form.value.lines?.length === 1) {
    form.value.category = line.itemType === 'packaging' ? 'packaging' : 'material'
  }
}
function onItemChange(line) {
  const item = selectedItem(line)
  if (item) {
    line.unitPrice = itemPurchasePrice(item)
    const known = (suppliers.value || []).some((s) => s.name === item.supplier)
    if (known && !form.value.supplier) form.value.supplier = item.supplier
  }
}
function itemPurchasePrice(item) {
  return purchasePriceOf(item)
}
function itemPurchaseUnit(item) {
  return purchaseUnitOf(item)
}
function lineTotal(line) {
  return Math.round(purchaseQty(line.quantity) * (Number(line.unitPrice) || 0))
}
const goodsTotal = computed(() => (form.value.lines || []).reduce((a, l) => a + lineTotal(l), 0))
const shippingFee = computed(() => Math.max(Math.round(Number(form.value.shippingFee) || 0), 0))
const platformFee = computed(() => Math.max(Math.round(Number(form.value.platformFee) || 0), 0))
const grandTotal = computed(() => goodsTotal.value + shippingFee.value + platformFee.value)

async function save() {
  errorMsg.value = ''
  saving.value = true
  try {
    if (editing.value) {
      await $fetch(`/api/purchases/${editing.value.id}`, { method: 'PUT', body: form.value })
      useToast().success('Pembelian diperbarui. Stok dan pengeluaran disesuaikan.')
    } else {
      await $fetch('/api/purchases', { method: 'POST', body: form.value })
      useToast().success('Pembelian tersimpan. Pengeluaran tercatat; sisa masuk stok sesuai isian.')
    }
    closeForm()
    await refresh()
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal menyimpan'
  } finally {
    saving.value = false
  }
}
async function remove(p) {
  if (!(await useConfirm().confirm('Hapus pembelian ini? Stok akan dikurangi lagi dan pengeluaran otomatis ikut dihapus.'))) return
  try {
    await $fetch(`/api/purchases/${p.id}`, { method: 'DELETE' })
    await refresh()
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus')
  }
}

function clearFilters() {
  search.value = supplierFilter.value = period.value = ''
}
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <div class="flex items-start justify-between gap-3">
      <div class="min-w-0">
        <h1 class="page-title">Pembelian</h1>
        <p class="mt-0.5 text-sm text-ink-500">Barang masuk menambah stok dan mengurangi kas</p>
      </div>
      <button class="btn-primary shrink-0" @click="openAdd"><PlusIcon />Catat<span class="hidden sm:inline -ml-1">pembelian</span></button>
    </div>

    <div class="flex flex-col gap-2 lg:flex-row lg:items-center lg:justify-between">
      <SectionTabs :tabs="tabs" class="order-last lg:order-first" />
      <div class="flex flex-wrap gap-2 md:flex-nowrap">
        <div class="relative flex-1 min-w-0 md:order-last lg:w-56 lg:flex-none">
          <MagnifyingGlassIcon class="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-ink-400 pointer-events-none" />
          <input v-model="search" class="input pl-9" type="search" enterkeyhint="search" autocomplete="off" placeholder="Barang" aria-label="Cari pembelian" />
        </div>
        <button type="button" class="btn-secondary !px-2.5 md:hidden" aria-label="Filter" :aria-expanded="showFilters" :class="supplierFilter || period ? '!border-accent-500 !text-accent-500' : ''" @click="showFilters = !showFilters"><AdjustmentsHorizontalIcon /></button>
        <AppSelect v-model="supplierFilter" class="w-full md:!block md:w-44" :class="showFilters ? '' : 'hidden'" :options="supplierOptions" search-placeholder="Cari supplier…" aria-label="Filter supplier" />
        <AppSelect v-model="period" class="w-full md:!block md:w-44" :class="showFilters ? '' : 'hidden'" :options="PERIOD_OPTIONS" aria-label="Filter tanggal" />
      </div>
    </div>
    <div v-if="period === 'range'" class="grid grid-cols-2 gap-2 max-w-sm lg:ml-auto">
      <div class="date-field"><label class="label">Dari</label><DateInput v-model="dateFrom" /></div>
      <div class="date-field"><label class="label">Sampai</label><DateInput v-model="dateTo" /></div>
    </div>

    <EmptyState v-if="!total" :icon="TruckIcon" :filtered="cleanPurchases.length > 0" title="Belum ada pembelian" none="Tidak ada pembelian yang cocok" text="Pembelian menambah stok dan tercatat di pengeluaran." action="Catat pembelian" @action="openAdd" @reset="clearFilters" />

    <div v-else class="panel overflow-hidden">
      <!-- Tabel (desktop) -->
      <div class="hidden md:block overflow-x-auto">
        <table class="table-std table-roomy">
          <thead>
            <tr>
              <th>Barang</th>
              <th>Tanggal</th>
              <th>Supplier</th>
              <th>Proyek</th>
              <th class="text-right">Ongkir dan biaya</th>
              <th class="text-right">Total</th>
              <th><span class="sr-only">Aksi</span></th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="p in paged" :key="p.id" class="hover:bg-ink-50/60">
              <td class="min-w-[14rem]">
                <div v-for="l in p.lines" :key="l.id" class="[&+div]:mt-2">
                  <p class="font-medium">{{ lineTitle(l) }}</p>
                  <p class="text-xs text-ink-500">{{ lineNote(p, l) }}</p>
                </div>
                <span v-if="!p.lines.length" class="text-ink-500">Tanpa barang</span>
              </td>
              <td class="whitespace-nowrap">{{ shortDate(p.date, today) }}</td>
              <td>{{ p.supplier || '–' }}<div v-if="p.notes" class="text-xs text-ink-500 break-words">{{ p.notes }}</div></td>
              <td>{{ p.projectName || 'Untuk stok' }}</td>
              <td class="num" :title="feeText(p) || undefined">{{ formatIDR(fees(p)) }}</td>
              <td class="num font-medium">{{ formatIDR(p.totalAmount) }}</td>
              <td class="!py-1 text-right"><RowMenu :items="rowActions(p)" :label="`Aksi pembelian ${p.supplier} ${shortDate(p.date, today)}`" /></td>
            </tr>
          </tbody>
        </table>
      </div>

      <!-- Daftar (HP) -->
      <ul class="md:hidden divide-y divide-ink-200 px-4">
        <li v-for="p in paged" :key="p.id" class="py-3.5">
          <div class="flex items-start gap-3">
            <div class="min-w-0 flex-1 space-y-1.5">
              <div v-for="l in p.lines" :key="l.id">
                <p class="text-sm font-semibold break-words">{{ lineTitle(l) }}</p>
                <p class="text-xs text-ink-500">{{ lineNote(p, l) }}</p>
              </div>
            </div>
            <p class="shrink-0 text-sm font-semibold">{{ formatIDR(p.totalAmount) }}</p>
          </div>
          <div class="mt-1 flex items-center justify-between gap-2">
            <p class="min-w-0 text-xs text-ink-600">
              {{ [shortDate(p.date, today), p.supplier, p.projectName || 'untuk stok', feeText(p)].filter(Boolean).join(' / ') }}
              <span v-if="p.notes" class="block text-ink-500">{{ p.notes }}</span>
            </p>
            <RowMenu class="-my-2 -mr-2" :items="rowActions(p)" :label="`Aksi pembelian ${p.supplier} ${shortDate(p.date, today)}`" />
          </div>
        </li>
      </ul>
      <AppPagination v-model:page="page" v-model:page-size="pageSize" :total-pages="totalPages" :total="total" :range-start="rangeStart" :range-end="rangeEnd" />
    </div>

    <AppModal v-if="showForm" :title="editing ? 'Ubah pembelian' : 'Catat pembelian'" size="lg" @close="closeForm">
      <form class="space-y-4" @submit.prevent="save">
        <div class="grid grid-cols-1 sm:grid-cols-2 gap-4">
          <div class="date-field">
            <label class="label">Tanggal</label>
            <DateInput v-model="form.date" required />
          </div>
          <div class="min-w-0">
            <div class="flex items-baseline justify-between gap-2">
              <label class="label">Supplier</label>
              <button type="button" class="link-action" aria-label="Kelola supplier" @click="showSuppliers = true">Kelola</button>
            </div>
            <AppSelect v-model="form.supplier" :options="[...(orphanSupplier ? [orphanSupplier] : []), ...(suppliers || []).map((s) => s.name)]" placeholder="Pilih supplier" search-placeholder="Cari supplier…" required aria-label="Supplier" />
          </div>
          <div class="min-w-0">
            <label class="label">Proyek</label>
            <AppSelect v-model="form.projectId" :options="[{ value: '', label: 'Tanpa proyek, semua untuk stok' }, ...(projects || []).map((proj) => ({ value: proj.id, label: proj.name, hint: proj.customerName }))]" search-placeholder="Cari proyek…" aria-label="Proyek" @change="onProjectChange" />
            <p class="mt-1 text-xs text-ink-500">Kosongkan bila semua untuk stok</p>
          </div>
          <div class="min-w-0">
            <div class="flex items-baseline justify-between gap-2">
              <label class="label">Kategori</label>
              <button type="button" class="link-action" aria-label="Kelola kategori" @click="showCategories = true">Kelola</button>
            </div>
            <AppSelect v-model="form.category" :options="(categories || []).map((c) => ({ value: c.key, label: c.name }))" placeholder="Pilih kategori" search-placeholder="Cari kategori…" required aria-label="Kategori" />
          </div>
        </div>
        <label class="block">
          <span class="label">Catatan</span>
          <input v-model="form.notes" class="input" placeholder="Nomor nota atau ekspedisi" />
        </label>

        <div class="flex items-center justify-between">
          <h3 class="font-semibold">Barang</h3>
          <button type="button" class="btn-secondary" @click="form.lines.push(emptyLine())"><PlusIcon />Baris</button>
        </div>
        <div v-for="(line, i) in form.lines" :key="i" class="rounded-panel border border-ink-200 p-4 space-y-3">
          <div class="grid grid-cols-1 sm:grid-cols-2 gap-3 sm:gap-4">
            <div>
              <span class="label">Jenis</span>
              <div class="tab-bar !w-full" role="group" aria-label="Jenis barang">
                <button v-for="t in [{ id: 'packaging', label: 'Produk' }, { id: 'material', label: 'Perlengkapan' }]" :key="t.id" type="button" class="tab flex-1 justify-center" :class="line.itemType === t.id ? 'tab--active' : ''" :aria-pressed="line.itemType === t.id" @click="setType(line, t.id)">{{ t.label }}</button>
              </div>
            </div>
            <div class="min-w-0">
              <span class="label">Barang</span>
              <AppSelect
                v-if="line.itemType === 'material'"
                v-model="line.materialId"
                :options="(materials || []).map((m) => ({ value: m.id, label: m.name, hint: m.unit }))"
                placeholder="Pilih perlengkapan"
                searchable
                search-placeholder="Cari perlengkapan…"
                required
                aria-label="Barang"
                @change="onItemChange(line)"
              />
              <AppSelect
                v-else
                v-model="line.packagingId"
                :options="(packagingItems || []).map((pk) => ({ value: pk.id, label: pk.name, hint: pk.unit }))"
                placeholder="Pilih produk"
                searchable
                search-placeholder="Cari produk…"
                required
                aria-label="Barang"
                @change="onItemChange(line)"
              />
            </div>
          </div>
          <div class="grid grid-cols-2 sm:grid-cols-3 gap-3">
            <label class="block min-w-0">
              <span class="label">Beli, {{ itemPurchaseUnit(selectedItem(line)) }}</span>
              <input v-model.number="line.quantity" type="number" min="1" step="1" inputmode="numeric" class="input-num w-full" required @input="onQtyInput(line)" />
            </label>
            <label class="block min-w-0">
              <span class="label">Masuk stok</span>
              <input v-model.number="line.stockQuantity" type="number" min="0" step="1" inputmode="numeric" class="input-num w-full" @input="line.stockQuantity = purchaseQty(line.stockQuantity)" />
            </label>
            <div class="min-w-0 col-span-2 sm:col-span-1">
              <span class="label">Harga per {{ itemPurchaseUnit(selectedItem(line)) }}</span>
              <IdrInput v-model="line.unitPrice" required input-class="w-full" />
            </div>
          </div>
          <div class="flex items-baseline justify-between gap-3 text-sm">
            <p class="min-w-0 text-ink-500">{{ stockNote(line) }}</p>
            <p class="shrink-0 font-semibold">{{ formatIDR(lineTotal(line)) }}</p>
          </div>
          <button v-if="form.lines.length > 1" type="button" class="text-sm font-medium text-red-600 hover:text-red-700" @click="form.lines.splice(i, 1)">Hapus baris</button>
        </div>

        <div class="grid grid-cols-2 gap-3 sm:gap-4">
          <div>
            <span class="label">Ongkir</span>
            <IdrInput v-model="form.shippingFee" input-class="w-full" />
          </div>
          <div>
            <span class="label">Biaya platform</span>
            <IdrInput v-model="form.platformFee" input-class="w-full" />
          </div>
        </div>
        <dl class="sum-box">
          <div><dt>Subtotal barang</dt><dd>{{ formatIDR(goodsTotal) }}</dd></div>
          <div><dt>Ongkir dan biaya platform</dt><dd>{{ formatIDR(shippingFee + platformFee) }}</dd></div>
          <div class="sum-box__total"><dt>Total pengeluaran</dt><dd>{{ formatIDR(grandTotal) }}</dd></div>
        </dl>
        <p class="text-xs text-ink-500">Ongkir dan biaya platform dibagi ke harga satuan barang.</p>
        <p v-if="errorMsg" class="text-sm text-red-600">{{ errorMsg }}</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="closeForm">Batal</button>
          <button type="submit" class="btn-primary flex-1 sm:flex-none" :disabled="saving"><CheckIcon />{{ saving ? 'Menyimpan…' : editing ? 'Simpan perubahan' : 'Simpan pembelian' }}</button>
        </div>
      </form>
    </AppModal>

    <SupplierManageModal v-if="showSuppliers" nested @close="showSuppliers = false" @created="onSupplierCreated" @removed="onSupplierRemoved" />
    <ExpenseCategoryModal v-if="showCategories" nested @close="showCategories = false" @created="onCategoryCreated" @removed="onCategoryRemoved" />
  </div>
</template>
