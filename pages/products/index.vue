<script setup>
import { CheckIcon, ClipboardDocumentCheckIcon, ClipboardDocumentIcon, ClockIcon, CubeIcon, MagnifyingGlassIcon, PencilSquareIcon, PlusIcon, TrashIcon, WrenchScrewdriverIcon } from '@heroicons/vue/24/outline'
import { copyText } from '~/composables/copyText.js'
import { stockStatusBadge, stockStatusLabel } from '~/utils/materialType.js'
import { STOCK_STATUS_OPTIONS, countByStatus, packagingStatus, shortNames } from '~/utils/stockView.js'

const { data: items, refresh } = await useFetch('/api/packaging')
const { data: suppliers, refresh: refreshSuppliers } = await useFetch('/api/suppliers')
const isAdmin = computed(() => useState('authUser').value?.role === 'admin')

const { summary, stockTabs, refreshSummary } = useStockSummary()
const reload = () => Promise.all([refresh(), refreshSummary()])

const rows = computed(() =>
  (items.value || []).map((p) => ({ ...p, status: packagingStatus(p), value: Math.max(p.stockQuantity, 0) * p.pricePerUnit }))
)
const hasImages = computed(() => rows.value.some((p) => p.imageKey))
const search = ref('')
const status = ref('')
const filteredItems = computed(() => {
  const q = search.value.trim().toLowerCase()
  return rows.value.filter((p) =>
    (!status.value || p.status === status.value) &&
    (!q || p.name.toLowerCase().includes(q) || (p.supplier || '').toLowerCase().includes(q)))
})
const { page, pageSize, paged, total, totalPages, rangeStart, rangeEnd, reset } = usePagination(filteredItems, 10)
watch([search, status], reset)

const cards = computed(() => {
  const by = countByStatus(rows.value, (p) => p.status)
  return [
    { label: 'Nilai stok', value: formatIDR(rows.value.reduce((a, p) => a + p.value, 0)), note: `${rows.value.length} barang` },
    { label: 'Menipis', value: `${by.low.length} barang`, note: by.low.length ? 'stok di bawah 10' : 'tidak ada', tone: by.low.length ? 'text-amber-700' : '', onClick: by.low.length ? () => { status.value = 'low' } : null },
    { label: 'Habis', value: `${by.empty.length} barang`, note: shortNames(by.empty) || 'tidak ada', tone: by.empty.length ? 'text-red-600' : '', onClick: by.empty.length ? () => { status.value = 'empty' } : null },
    { label: 'Dipakai proyek', value: formatIDR(summary.value?.usedThisMonth || 0), note: 'bulan ini' }
  ]
})
const packText = (p) => (p.unitsPerPurchase > 1 ? `1 ${p.purchaseUnit || 'roll'} berisi ${formatNumber(p.unitsPerPurchase)} ${p.unit}` : '')
const reservedText = (p) => p.reservedBy.map((r) => `${r.name} ${formatNumber(r.quantity)}`).join(', ')
const subText = (p) => [p.supplier || 'Tanpa supplier', packText(p)].filter(Boolean).join(', ')
function rowActions(p, withEdit) {
  return [
    withEdit && isAdmin.value && { label: 'Ubah barang', icon: PencilSquareIcon, onClick: () => openEdit(p) },
    { label: 'Jejak barang', icon: ClockIcon, onClick: () => { traceItem.value = p } },
    { label: 'Salin nama', icon: ClipboardDocumentIcon, onClick: () => copyText(p.name, 'Nama barang disalin') },
    isAdmin.value && { label: 'Hapus barang', icon: TrashIcon, danger: true, onClick: () => remove(p) }
  ]
}
const showRepair = ref(false)
const pageActions = computed(() => [isAdmin.value && { label: 'Stok opname', icon: ClipboardDocumentCheckIcon, onClick: () => navigateTo('/stock-count') }, isAdmin.value && { label: 'Perbaiki stok', icon: WrenchScrewdriverIcon, onClick: () => { showRepair.value = true } }])

const showForm = ref(false)
const traceItem = ref(null)
const showSuppliers = ref(false)
const editing = ref(null)
const form = ref({})
const errorMsg = ref('')

const knownSupplierNames = computed(() => new Set((suppliers.value || []).map((s) => s.name)))
const orphanSupplier = computed(() => {
  const name = form.value.supplier
  if (!name) return ''
  return knownSupplierNames.value.has(name) ? '' : name
})

function openAdd() {
  editing.value = null
  form.value = { name: '', unit: 'pcs', purchaseUnit: '', unitsPerPurchase: 1, pricePerUnit: 0, stockQuantity: 0, supplier: '' }
  errorMsg.value = ''
  showForm.value = true
}
function openEdit(p) {
  editing.value = p
  form.value = { ...p }
  errorMsg.value = ''
  showForm.value = true
}
async function save() {
  errorMsg.value = ''
  try {
    if (editing.value) {
      await $fetch(`/api/packaging/${editing.value.id}`, { method: 'PUT', body: form.value })
      useToast().success('Barang diperbarui.')
    } else {
      await $fetch('/api/packaging', { method: 'POST', body: form.value })
      useToast().success('Barang tersimpan.')
    }
    showForm.value = false
    editing.value = null
    await reload()
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal menyimpan'
  }
}
function closeForm() {
  showForm.value = false
  refresh()
}
async function onSupplierCreated(created) {
  await refreshSuppliers()
  if (created?.name) form.value.supplier = created.name
}

async function remove(p) {
  if (!(await useConfirm().confirm(`Hapus barang "${p.name}"?`))) return
  try {
    await $fetch(`/api/packaging/${p.id}`, { method: 'DELETE' })
    await reload()
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus')
  }
}
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <div class="flex items-start justify-between gap-3">
      <div class="min-w-0">
        <h1 class="page-title">Stok</h1>
        <p class="mt-0.5 text-sm text-ink-500">Barang gudang, perlengkapan, dan alat kerja</p>
      </div>
      <div v-if="isAdmin" class="flex shrink-0 items-center gap-1">
        <RowMenu :items="pageActions" label="Aksi stok" />
        <button class="btn-primary" @click="openAdd"><PlusIcon />Tambah<span class="hidden sm:inline -ml-1">barang</span></button>
      </div>
    </div>

    <StatStrip :cards="cards" />

    <div class="flex flex-col gap-2 lg:flex-row lg:items-center lg:justify-between">
      <SectionTabs :tabs="stockTabs" class="order-last lg:order-first" />
      <div class="flex gap-2">
        <div class="relative flex-1 min-w-0 md:order-last lg:w-56 lg:flex-none">
          <MagnifyingGlassIcon class="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-ink-400 pointer-events-none" />
          <input v-model="search" class="input pl-9" type="search" enterkeyhint="search" autocomplete="off" placeholder="Nama barang" aria-label="Cari barang" />
        </div>
        <AppSelect v-model="status" class="w-40 shrink-0" :options="STOCK_STATUS_OPTIONS" :searchable="false" aria-label="Filter status" />
      </div>
    </div>

    <EmptyState v-if="!total" :icon="CubeIcon" :filtered="rows.length > 0" title="Belum ada barang" none="Tidak ada barang yang cocok" text="Tambah barang yang sering dijual supaya stok dan modalnya tercatat." action="Tambah barang" @action="openAdd" @reset="search = ''; status = ''" />
    <div v-else class="panel overflow-hidden">
      <!-- Tabel (desktop) -->
      <div class="hidden md:block overflow-x-auto">
        <table class="table-std table-roomy">
          <thead>
            <tr>
              <th>Barang</th>
              <th>Status</th>
              <th class="text-right">Di gudang</th>
              <th class="text-right">Dipesan proyek</th>
              <th class="text-right">Bebas dipakai</th>
              <th class="text-right">Harga beli</th>
              <th class="text-right">Nilai</th>
              <th><span class="sr-only">Aksi</span></th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="p in paged" :key="p.id" class="hover:bg-ink-50/60">
              <td class="min-w-[14rem]">
                <div class="flex items-center gap-3">
                  <div v-if="hasImages" class="grid h-10 w-10 shrink-0 place-items-center overflow-hidden rounded-lg bg-ink-100">
                    <img v-if="p.imageKey" :src="`/api/packaging/${p.id}/image`" alt="" loading="lazy" class="h-full w-full object-cover" />
                    <CubeIcon v-else class="h-5 w-5 text-ink-400" />
                  </div>
                  <div class="min-w-0">
                    <p class="font-medium break-words">{{ p.name }}</p>
                    <p class="text-xs text-ink-500">{{ subText(p) }}</p>
                  </div>
                </div>
              </td>
              <td><span class="badge" :class="stockStatusBadge(p.status)">{{ stockStatusLabel(p.status) }}</span></td>
              <td class="num">{{ formatNumber(p.stockQuantity) }} {{ p.unit }}</td>
              <td class="text-right"><template v-if="p.reservedQuantity"><span class="whitespace-nowrap">{{ formatNumber(p.reservedQuantity) }} {{ p.unit }}</span><span class="block text-xs text-ink-500">{{ reservedText(p) }}</span></template><template v-else>–</template></td>
              <td class="text-right"><span class="badge whitespace-nowrap" :class="p.freeQuantity ? 'bg-green-100 text-green-700' : 'bg-ink-100 text-ink-700'">{{ formatNumber(p.freeQuantity) }} {{ p.unit }}</span></td>
              <td class="num">{{ formatIDR(p.pricePerUnit) }}</td>
              <td class="num font-medium">{{ formatIDR(p.value) }}</td>
              <td class="!py-1.5">
                <div class="flex items-center justify-end gap-1">
                  <button v-if="isAdmin" class="btn-secondary" :aria-label="`Ubah ${p.name}`" @click="openEdit(p)">Ubah</button>
                  <RowMenu :items="rowActions(p)" :label="`Aksi untuk ${p.name}`" />
                </div>
              </td>
            </tr>
          </tbody>
        </table>
      </div>

      <!-- Daftar (HP) -->
      <ul class="md:hidden divide-y divide-ink-200 px-4">
        <li v-for="p in paged" :key="p.id" class="py-3.5">
          <div class="flex items-start gap-3">
            <div v-if="hasImages" class="grid h-10 w-10 shrink-0 place-items-center overflow-hidden rounded-lg bg-ink-100">
                    <img v-if="p.imageKey" :src="`/api/packaging/${p.id}/image`" alt="" loading="lazy" class="h-full w-full object-cover" />
                    <CubeIcon v-else class="h-5 w-5 text-ink-400" />
                  </div>
            <div class="min-w-0 flex-1">
              <p class="text-sm font-semibold break-words">{{ p.name }}</p>
              <p class="text-xs text-ink-500">{{ subText(p) }}</p>
            </div>
            <div class="shrink-0 text-right">
              <p class="text-sm font-semibold">{{ formatIDR(p.value) }}</p>
              <span class="badge mt-1" :class="stockStatusBadge(p.status)">{{ stockStatusLabel(p.status) }}</span>
            </div>
          </div>
          <div class="mt-1 flex items-center justify-between gap-2">
            <p class="min-w-0 text-xs text-ink-600">Stok {{ formatNumber(p.stockQuantity) }} {{ p.unit }}<template v-if="p.reservedQuantity">, bebas {{ formatNumber(p.freeQuantity) }}, dipesan {{ reservedText(p) }}</template> / Beli {{ formatIDR(p.pricePerUnit) }}</p>
            <RowMenu class="-my-2 -mr-2" :items="rowActions(p, true)" :label="`Aksi untuk ${p.name}`" />
          </div>
        </li>
      </ul>
      <AppPagination v-model:page="page" v-model:page-size="pageSize" :total-pages="totalPages" :total="total" :range-start="rangeStart" :range-end="rangeEnd" />
    </div>

    <AppModal v-if="showForm" :title="editing ? 'Ubah barang' : 'Tambah barang'" :subtitle="editing ? '' : 'Barang yang dijual ke pelanggan'" @close="closeForm">
      <form class="space-y-4" @submit.prevent="save">
        <ImageUploader v-if="editing" :src="`/api/packaging/${editing.id}/image`" :has-image="!!editing.imageKey" :upload-url="`/api/packaging/${editing.id}/image`" @changed="refresh()">
          Gambar membantu membedakan barang saat memilih di proyek atau RAB.
        </ImageUploader>
        <label class="block">
          <span class="label">Nama</span>
          <input v-model="form.name" class="input" required placeholder="Kamera 4MP, kabel UTP" />
        </label>
        <div class="grid grid-cols-2 gap-4">
          <label class="block">
            <span class="label">Satuan stok</span>
            <input v-model="form.unit" class="input" placeholder="pcs atau meter" required />
          </label>
          <div>
            <span class="label">Harga per {{ form.unit || 'satuan' }}</span>
            <IdrInput v-model="form.pricePerUnit" required input-class="w-full" />
          </div>
        </div>
        <label class="block">
          <span class="label">Stok</span>
          <input v-model.number="form.stockQuantity" type="number" min="0" step="1" inputmode="numeric" class="input-num" />
        </label>
        <div>
          <div class="grid grid-cols-2 gap-4">
            <label class="block">
              <span class="label">Satuan beli</span>
              <input v-model="form.purchaseUnit" class="input" placeholder="Jika berbeda" />
            </label>
            <label class="block">
              <span class="label">Isi per {{ form.purchaseUnit || 'satuan beli' }}</span>
              <input v-model.number="form.unitsPerPurchase" type="number" min="1" step="1" inputmode="numeric" class="input-num" />
            </label>
          </div>
          <p class="mt-1 text-xs text-ink-500">Contoh kabel: satuan beli roll, isi 305 meter.</p>
        </div>
        <div>
          <div class="flex items-baseline justify-between gap-2">
            <span class="label">Supplier</span>
            <button type="button" class="link-action" aria-label="Kelola supplier" @click="showSuppliers = true">Kelola</button>
          </div>
          <AppSelect v-model="form.supplier" :options="[{ value: '', label: 'Tanpa supplier' }, ...(orphanSupplier ? [{ value: orphanSupplier, label: orphanSupplier }] : []), ...(suppliers || []).map((s) => ({ value: s.name, label: s.name }))]" search-placeholder="Cari supplier…" aria-label="Supplier" />
        </div>
        <p v-if="errorMsg" class="text-sm text-red-600">{{ errorMsg }}</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="closeForm">{{ editing ? 'Tutup' : 'Batal' }}</button>
          <button type="submit" class="btn-primary"><CheckIcon />Simpan</button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="traceItem" :title="`Jejak ${traceItem.name}`" subtitle="Sisa yang kembali ke stok tetap memakai nomor lot yang sama" size="lg" @close="traceItem = null">
      <StockLotTrace :packaging-id="traceItem.id" @changed="reload" />
      <div class="mt-4 flex justify-end"><button type="button" class="btn-secondary" @click="traceItem = null">Tutup</button></div>
    </AppModal>

    <StockRepairModal v-if="showRepair" kind="packaging" @close="showRepair = false" @done="reload" />
    <SupplierManageModal v-if="showSuppliers" nested @close="showSuppliers = false" @created="onSupplierCreated" @changed="refreshSuppliers" />
  </div>
</template>
