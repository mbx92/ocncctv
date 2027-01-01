<script setup>
import { CheckIcon, ClipboardDocumentCheckIcon, ClipboardDocumentIcon, CubeIcon, MagnifyingGlassIcon, PencilSquareIcon, PlusIcon, ShoppingCartIcon, TrashIcon, WrenchScrewdriverIcon } from '@heroicons/vue/24/outline'
import { copyText } from '~/composables/copyText.js'
import { shortDate } from '~/utils/dateText.js'
import { STOCK_STATUS_OPTIONS, countByStatus, shortNames } from '~/utils/stockView.js'
import {
  MATERIAL_UNITS,
  MATERIAL_BUY_UNITS,
  materialTypeLabel,
  materialTypeOptions,
  stockStatusLabel,
  stockStatusBadge
} from '~/utils/materialType.js'
import {
  purchasePriceOf,
  purchaseStockMultiplier,
  purchaseUnitOf,
  stockQtyFromPurchase
} from '~/utils/cableRoll.js'

const { data: materials, refresh } = await useFetch('/api/materials')
const { data: suppliers } = await useFetch('/api/suppliers')
const { data: projects } = await useFetch('/api/products')
const isAdmin = computed(() => useState('authUser').value?.role === 'admin')

const search = ref('')
const status = ref('')
const filteredMaterials = computed(() => {
  let rows = materials.value || []
  if (status.value) rows = rows.filter((m) => m.stockStatus === status.value)
  const q = search.value.trim().toLowerCase()
  if (q) {
    rows = rows.filter(
      (m) => m.name.toLowerCase().includes(q) || (m.supplier || '').toLowerCase().includes(q)
    )
  }
  return [...rows].sort((a, b) => {
    const rank = { empty: 0, low: 1, ok: 2 }
    const d = (rank[a.stockStatus] ?? 2) - (rank[b.stockStatus] ?? 2)
    if (d) return d
    return a.name.localeCompare(b.name, 'id')
  })
})
const { page, pageSize, paged, total, totalPages, rangeStart, rangeEnd, reset } = usePagination(
  filteredMaterials,
  10
)
watch([search, status], reset)

const today = todayStr()
const { summary, stockTabs, refreshSummary } = useStockSummary()
const reload = () => Promise.all([refresh(), refreshSummary()])
const cards = computed(() => {
  const by = countByStatus(materials.value, (m) => m.stockStatus)
  return [
    { label: 'Ada', value: `${by.ok.length} jenis`, note: 'cukup di gudang', tone: by.ok.length ? 'text-emerald-700' : '' },
    { label: 'Menipis', value: `${by.low.length} jenis`, note: by.low.length ? 'beli sebelum proyek berikutnya' : 'tidak ada', tone: by.low.length ? 'text-amber-700' : '', onClick: by.low.length ? () => { status.value = 'low' } : null },
    { label: 'Habis', value: `${by.empty.length} jenis`, note: shortNames(by.empty) || 'tidak ada', tone: by.empty.length ? 'text-red-600' : '', onClick: by.empty.length ? () => { status.value = 'empty' } : null }
  ]
})
function subText(m) {
  const at = summary.value?.lastBought?.[m.id]
  return `${formatIDR(m.pricePerUnit)} per ${m.unit}${at ? `, terakhir dibeli ${shortDate(at, today)}` : ''}`
}
function rowActions(m, all) {
  const ok = m.stockStatus === 'ok'
  return [
    (all || ok) && { label: 'Beli', icon: ShoppingCartIcon, onClick: () => openBuy(m) },
    (all || !ok) && { label: 'Pakai di proyek', icon: CheckIcon, disabled: m.stockStatus === 'empty', onClick: () => openUse(m) },
    { label: 'Salin nama', icon: ClipboardDocumentIcon, onClick: () => copyText(m.name, 'Nama barang disalin') },
    isAdmin.value && { label: 'Ubah perlengkapan', icon: PencilSquareIcon, onClick: () => openEdit(m) },
    isAdmin.value && { label: 'Hapus perlengkapan', icon: TrashIcon, danger: true, onClick: () => remove(m) }
  ]
}
const showRepair = ref(false)
const pageActions = computed(() => isAdmin.value ? [
  { label: 'Tambah perlengkapan', icon: PlusIcon, onClick: openAdd },
  { label: 'Stok opname', icon: ClipboardDocumentCheckIcon, onClick: () => navigateTo('/stock-count') },
  { label: 'Perbaiki stok', icon: WrenchScrewdriverIcon, onClick: () => { showRepair.value = true } }
] : [])

const showForm = ref(false)
const editing = ref(null)
const form = ref({})
const errorMsg = ref('')

const showBuy = ref(false)
const buyPick = ref(false) // dibuka dari tombol atas: barang dipilih di dialog
const buyId = ref('')
const buyTarget = computed(() => (materials.value || []).find((m) => m.id === buyId.value) || null)
const buyForm = ref({})
const buyError = ref('')
const buySaving = ref(false)
const buyTotal = computed(() =>
  Math.round((Number(buyForm.value.quantity) || 0) * (Number(buyForm.value.unitPrice) || 0)) +
  Math.max(Math.round(Number(buyForm.value.shippingFee) || 0), 0)
)
const buyStockIn = computed(() => stockQtyFromPurchase(buyTarget.value, buyForm.value.quantity))
const buyUnit = computed(() => purchaseUnitOf(buyTarget.value))

const showUse = ref(false)
const usePick = ref(false)
const useId = ref('')
const useTarget = computed(() => (materials.value || []).find((m) => m.id === useId.value) || null)
const useOver = computed(() => useTarget.value && (Number(useQty.value) || 0) > useTarget.value.stockQuantity)
const useQty = ref(1)
const useProjectId = ref('')
const useDate = ref('')
const useError = ref('')
const useSaving = ref(false)

const materialOptions = computed(() => (materials.value || []).map((m) => ({ value: m.id, label: m.name, hint: `${formatNumber(m.stockQuantity)} ${m.unit}` })))
const formConversion = computed(() =>
  Number(form.value.unitsPerPurchase) > 1 ? `1 ${purchaseUnitOf(form.value)} berisi ${formatNumber(form.value.unitsPerPurchase)} ${form.value.unit}` : ''
)
const formBuyPrice = computed(() =>
  purchasePriceOf({
    pricePerUnit: form.value.pricePerUnit,
    unitsPerPurchase: form.value.unitsPerPurchase,
    purchaseUnit: form.value.purchaseUnit
  })
)

function openAdd() {
  editing.value = null
  form.value = {
    name: '',
    type: 'consumable',
    unit: 'pcs',
    purchaseUnit: '',
    unitsPerPurchase: 1,
    stockQuantity: 0,
    lowStockQuantity: 2,
    pricePerUnit: 0,
    supplier: ''
  }
  errorMsg.value = ''
  showForm.value = true
}
function openEdit(m) {
  editing.value = m
  form.value = {
    ...m,
    purchaseUnit: m.purchaseUnit || '',
    unitsPerPurchase: Number(m.unitsPerPurchase) > 1 ? Number(m.unitsPerPurchase) : 1,
    pricePerUnit: Number(m.pricePerUnit) || 0
  }
  errorMsg.value = ''
  showForm.value = true
}
async function save() {
  errorMsg.value = ''
  try {
    const body = {
      ...form.value,
      unit: form.value.unit || 'pcs',
      purchaseUnit: form.value.purchaseUnit || '',
      unitsPerPurchase: Number(form.value.unitsPerPurchase) || 1,
      pricePerUnit: Number(form.value.pricePerUnit) || 0,
      stockQuantity: Number(form.value.stockQuantity) || 0,
      lowStockQuantity: Number(form.value.lowStockQuantity) || 2
    }
    if (editing.value) {
      await $fetch(`/api/materials/${editing.value.id}`, { method: 'PUT', body })
      useToast().success('Perlengkapan diperbarui.')
    } else {
      await $fetch('/api/materials', { method: 'POST', body })
      useToast().success('Perlengkapan tersimpan.')
    }
    showForm.value = false
    editing.value = null
    await reload()
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal menyimpan'
  }
}
async function remove(m) {
  if (!(await useConfirm().confirm(`Hapus "${m.name}" dari daftar?`))) return
  try {
    await $fetch(`/api/materials/${m.id}`, { method: 'DELETE' })
    await reload()
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus')
  }
}

function openBuy(m = null) {
  buyForm.value = { date: todayStr(), supplier: '', quantity: 1, unitPrice: 0, shippingFee: 0, notes: '' }
  buyError.value = ''
  buyPick.value = !m
  buyId.value = m?.id || ''
  fillBuy()
  showBuy.value = true
}
function fillBuy() {
  const m = buyTarget.value
  buyForm.value.supplier = m?.supplier || suppliers.value?.[0]?.name || ''
  buyForm.value.unitPrice = m ? purchasePriceOf(m) : 0
}
async function saveBuy() {
  buyError.value = ''
  if (!buyTarget.value) {
    buyError.value = 'Pilih perlengkapan'
    return
  }
  if (!buyForm.value.supplier) {
    buyError.value = 'Toko wajib diisi'
    return
  }
  if (!(Number(buyForm.value.quantity) > 0)) {
    buyError.value = 'Jumlah wajib lebih dari 0'
    return
  }
  buySaving.value = true
  try {
    await $fetch('/api/purchases', {
      method: 'POST',
      body: {
        date: buyForm.value.date,
        supplier: buyForm.value.supplier,
        category: 'material',
        notes: buyForm.value.notes || null,
        shippingFee: buyForm.value.shippingFee || 0,
        platformFee: 0,
        lines: [
          {
            itemType: 'material',
            materialId: buyTarget.value.id,
            quantity: buyForm.value.quantity,
            unitPrice: buyForm.value.unitPrice
          }
        ]
      }
    })
    useToast().success('Pembelian tercatat. Kas terpotong, stok bertambah.')
    showBuy.value = false
    await reload()
  } catch (e) {
    buyError.value = e.data?.statusMessage || 'Gagal mencatat pembelian'
  } finally {
    buySaving.value = false
  }
}

function openUse(m = null) {
  usePick.value = !m
  useId.value = m?.id || ''
  useQty.value = 1
  useProjectId.value = ''
  useDate.value = todayStr()
  useError.value = ''
  showUse.value = true
}
async function saveUse() {
  const qty = Math.round(Number(useQty.value) || 0)
  useError.value = ''
  if (!useTarget.value) {
    useError.value = 'Pilih perlengkapan'
    return
  }
  if (!useProjectId.value) {
    useError.value = 'Pilih proyek'
    return
  }
  if (qty <= 0) {
    useError.value = 'Jumlah dipakai wajib diisi'
    return
  }
  useSaving.value = true
  try {
    await $fetch(`/api/materials/${useTarget.value.id}/usages`, {
      method: 'POST',
      body: { productId: Number(useProjectId.value), quantity: qty, date: useDate.value }
    })
    useToast().success('Pemakaian tercatat. Stok berkurang dan masuk biaya proyek.')
    showUse.value = false
    await reload()
  } catch (e) {
    useError.value = e.data?.statusMessage || 'Gagal mencatat pemakaian'
  } finally {
    useSaving.value = false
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
      <div class="flex shrink-0 items-center gap-1 sm:gap-2">
        <RowMenu :items="pageActions" label="Aksi perlengkapan" />
        <button class="btn-secondary" :disabled="!materials?.length" @click="openBuy()"><ShoppingCartIcon class="hidden sm:block" />Beli</button>
        <button class="btn-primary" :disabled="!materials?.length" @click="openUse()"><CheckIcon class="hidden sm:block" />Pakai</button>
      </div>
    </div>

    <StatStrip :cards="cards" />

    <div class="flex flex-col gap-2 lg:flex-row lg:items-center lg:justify-between">
      <SectionTabs :tabs="stockTabs" class="order-last lg:order-first" />
      <div class="flex gap-2">
        <div class="relative flex-1 min-w-0 md:order-last lg:w-56 lg:flex-none">
          <MagnifyingGlassIcon class="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-ink-400 pointer-events-none" />
          <input v-model="search" class="input pl-9" type="search" enterkeyhint="search" autocomplete="off" placeholder="Nama barang" aria-label="Cari perlengkapan" />
        </div>
        <AppSelect v-model="status" class="w-40 shrink-0" :options="STOCK_STATUS_OPTIONS" :searchable="false" aria-label="Filter status" />
      </div>
    </div>

    <EmptyState v-if="!total" :icon="CubeIcon" :filtered="Boolean(materials?.length)" title="Belum ada perlengkapan" none="Tidak ada perlengkapan yang cocok" text="Tambah dulu, lalu catat pembeliannya." :action="isAdmin ? 'Tambah perlengkapan' : ''" @action="openAdd" @reset="search = ''; status = ''" />
    <div v-else class="panel overflow-hidden">
      <!-- Tabel (desktop) -->
      <div class="hidden md:block overflow-x-auto">
        <table class="table-std table-roomy">
          <thead>
            <tr>
              <th>Perlengkapan</th>
              <th>Jenis</th>
              <th>Status</th>
              <th class="text-right">Sisa</th>
              <th><span class="sr-only">Aksi</span></th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="m in paged" :key="m.id" class="hover:bg-ink-50/60">
              <td class="min-w-[14rem]">
                <p class="font-medium break-words">{{ m.name }}</p>
                <p class="text-xs text-ink-500">{{ subText(m) }}</p>
              </td>
              <td>{{ materialTypeLabel(m.type) }}</td>
              <td><span class="badge" :class="stockStatusBadge(m.stockStatus)">{{ stockStatusLabel(m.stockStatus) }}</span></td>
              <td class="num">{{ formatNumber(m.stockQuantity) }} {{ m.unit }}</td>
              <td class="!py-1.5">
                <div class="flex items-center justify-end gap-1">
                  <button v-if="m.stockStatus === 'ok'" class="btn-secondary" :aria-label="`Pakai ${m.name}`" @click="openUse(m)">Pakai</button>
                  <button v-else class="btn-secondary" :aria-label="`Beli ${m.name}`" @click="openBuy(m)">Beli</button>
                  <RowMenu :items="rowActions(m)" :label="`Aksi untuk ${m.name}`" />
                </div>
              </td>
            </tr>
          </tbody>
        </table>
      </div>

      <!-- Daftar (HP) -->
      <ul class="md:hidden divide-y divide-ink-200 px-4">
        <li v-for="m in paged" :key="m.id" class="py-3.5">
          <div class="flex items-start gap-3">
            <div class="min-w-0 flex-1">
              <p class="text-sm font-semibold break-words">{{ m.name }}</p>
              <p class="text-xs text-ink-500">{{ subText(m) }}</p>
            </div>
            <span class="badge shrink-0" :class="stockStatusBadge(m.stockStatus)">{{ stockStatusLabel(m.stockStatus) }}</span>
          </div>
          <div class="mt-1 flex items-center justify-between gap-2">
            <p class="min-w-0 text-xs text-ink-600">{{ materialTypeLabel(m.type) }}, sisa {{ formatNumber(m.stockQuantity) }} {{ m.unit }}</p>
            <RowMenu class="-my-2 -mr-2" :items="rowActions(m, true)" :label="`Aksi untuk ${m.name}`" />
          </div>
        </li>
      </ul>
      <AppPagination v-model:page="page" v-model:page-size="pageSize" :total-pages="totalPages" :total="total" :range-start="rangeStart" :range-end="rangeEnd" />
    </div>

    <AppModal v-if="showForm" :title="editing ? 'Ubah perlengkapan' : 'Tambah perlengkapan'" subtitle="Barang habis pakai untuk pemasangan" @close="showForm = false">
      <form class="space-y-4" @submit.prevent="save">
        <label class="block">
          <span class="label">Nama</span>
          <input v-model="form.name" class="input" required placeholder="Kabel ties 20 cm, klem 20 mm" />
        </label>
        <div class="grid grid-cols-2 gap-4">
          <div class="min-w-0">
            <span class="label">Jenis</span>
            <AppSelect v-model="form.type" :options="materialTypeOptions(form.type).map((t) => ({ value: t.id, label: t.label }))" aria-label="Jenis" />
          </div>
          <div class="min-w-0">
            <span class="label">Satuan pakai</span>
            <AppSelect v-model="form.unit" :options="[...MATERIAL_UNITS, ...(form.unit && !MATERIAL_UNITS.includes(form.unit) ? [form.unit] : [])]" aria-label="Satuan pakai" />
          </div>
          <div class="min-w-0">
            <span class="label">Harga modal per {{ form.unit || 'pcs' }}</span>
            <IdrInput v-model="form.pricePerUnit" required input-class="w-full" />
          </div>
          <label class="block min-w-0">
            <span class="label">{{ editing ? 'Stok' : 'Stok awal' }}</span>
            <input v-model.number="form.stockQuantity" type="number" min="0" step="1" inputmode="numeric" class="input-num" />
          </label>
          <div class="min-w-0">
            <span class="label">Satuan beli</span>
            <AppSelect v-model="form.purchaseUnit" :options="[{ value: '', label: 'Sama' }, ...MATERIAL_BUY_UNITS, ...(form.purchaseUnit && !MATERIAL_BUY_UNITS.includes(form.purchaseUnit) ? [form.purchaseUnit] : [])]" aria-label="Satuan beli" />
          </div>
          <label class="block min-w-0">
            <span class="label">Isi per {{ form.purchaseUnit || 'satuan beli' }}</span>
            <input v-model.number="form.unitsPerPurchase" type="number" min="1" step="1" inputmode="numeric" class="input-num" />
          </label>
        </div>
        <p v-if="formConversion" class="note-box bg-accent-100 text-accent-700">{{ formConversion }}<template v-if="form.pricePerUnit">, harga beli {{ formatIDR(formBuyPrice) }} per {{ purchaseUnitOf(form) }}</template>.</p>
        <label class="block">
          <span class="label">Menipis jika sisa</span>
          <input v-model.number="form.lowStockQuantity" type="number" min="0" step="1" inputmode="numeric" class="input-num" />
        </label>
        <p class="text-xs text-ink-500">{{ editing ? 'Mengubah stok di sini' : 'Stok awal' }} tidak memotong kas.</p>
        <p v-if="errorMsg" class="text-sm text-red-600">{{ errorMsg }}</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="showForm = false">Batal</button>
          <button type="submit" class="btn-primary"><CheckIcon />Simpan</button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="showBuy" :title="buyPick ? 'Beli perlengkapan' : `Beli ${buyTarget?.name}`" :subtitle="`${buyTarget ? `Stok sekarang ${formatNumber(buyTarget.stockQuantity)} ${buyTarget.unit}. ` : ''}Total masuk pengeluaran.`" @close="showBuy = false">
      <form class="space-y-4" @submit.prevent="saveBuy">
        <div v-if="buyPick">
          <span class="label">Perlengkapan</span>
          <AppSelect v-model="buyId" :options="materialOptions" placeholder="Pilih perlengkapan" search-placeholder="Cari perlengkapan…" required aria-label="Perlengkapan" @change="fillBuy" />
        </div>
        <div class="grid grid-cols-1 gap-4 sm:grid-cols-2">
          <div class="date-field">
            <label class="label">Tanggal</label>
            <DateInput v-model="buyForm.date" required />
          </div>
          <label class="block min-w-0">
            <span class="label">Toko</span>
            <input v-model="buyForm.supplier" class="input" list="perlengkapan-supplier-list" required placeholder="Toko bangunan" />
            <datalist id="perlengkapan-supplier-list">
              <option v-for="s in suppliers" :key="s.id" :value="s.name" />
            </datalist>
          </label>
        </div>
        <div>
          <div class="grid grid-cols-2 gap-4">
            <label class="block min-w-0">
              <span class="label">Jumlah, {{ buyUnit }}</span>
              <input v-model.number="buyForm.quantity" type="number" min="1" step="1" inputmode="numeric" class="input-num" required />
            </label>
            <div class="min-w-0">
              <span class="label">Harga per {{ buyUnit }}</span>
              <IdrInput v-model="buyForm.unitPrice" required input-class="w-full" />
            </div>
          </div>
          <p v-if="purchaseStockMultiplier(buyTarget) > 1" class="mt-1 text-xs text-ink-500">Masuk stok {{ formatNumber(buyStockIn) }} {{ buyTarget.unit }}</p>
        </div>
        <div class="grid grid-cols-1 gap-4 sm:grid-cols-2">
          <div class="min-w-0">
            <span class="label">Ongkir</span>
            <IdrInput v-model="buyForm.shippingFee" input-class="w-full" />
          </div>
          <label class="block min-w-0">
            <span class="label">Catatan</span>
            <input v-model="buyForm.notes" class="input" placeholder="Opsional" />
          </label>
        </div>
        <dl class="sum-box"><div class="sum-box__total !pt-0"><dt>Total kas keluar</dt><dd>{{ formatIDR(buyTotal) }}</dd></div></dl>
        <p v-if="buyError" class="text-sm text-red-600">{{ buyError }}</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="showBuy = false">Batal</button>
          <button type="submit" class="btn-primary" :disabled="buySaving"><CheckIcon />{{ buySaving ? 'Menyimpan…' : 'Simpan pembelian' }}</button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="showUse" :title="usePick ? 'Pakai perlengkapan' : `Pakai ${useTarget?.name}`" :subtitle="useTarget ? `Stok sekarang ${formatNumber(useTarget.stockQuantity)} ${useTarget.unit}` : 'Catat pemakaian ke proyek'" @close="showUse = false">
      <form class="space-y-4" @submit.prevent="saveUse">
        <div v-if="usePick">
          <span class="label">Perlengkapan</span>
          <AppSelect v-model="useId" :options="materialOptions" placeholder="Pilih perlengkapan" search-placeholder="Cari perlengkapan…" required aria-label="Perlengkapan" />
        </div>
        <div>
          <span class="label">Proyek</span>
          <AppSelect v-model="useProjectId" :options="(projects || []).map((p) => ({ value: String(p.id), label: p.name, hint: p.customerName }))" placeholder="Pilih proyek" search-placeholder="Cari proyek…" required aria-label="Proyek" />
        </div>
        <div class="grid grid-cols-1 gap-4 sm:grid-cols-2">
          <label class="block min-w-0">
            <span class="label">Jumlah dipakai</span>
            <input v-model.number="useQty" type="number" min="1" step="1" inputmode="numeric" class="input-num" required />
          </label>
          <div class="date-field">
            <label class="label">Tanggal</label>
            <DateInput v-model="useDate" required />
          </div>
        </div>
        <dl v-if="useTarget" class="sum-box"><div><dt>{{ formatNumber(Number(useQty) || 0) }} {{ useTarget.unit }} × {{ formatIDR(useTarget.pricePerUnit) }}</dt><dd>{{ formatIDR((Number(useQty) || 0) * (Number(useTarget.pricePerUnit) || 0)) }}</dd></div></dl>
        <p v-if="useOver" class="text-sm text-red-600">Melebihi stok yang ada.</p>
        <p class="text-xs text-ink-500">Nilai ini dipotong dari jasa proyek. Kas tidak terpotong lagi.</p>
        <p v-if="useError" class="text-sm text-red-600">{{ useError }}</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="showUse = false">Batal</button>
          <button type="submit" class="btn-primary" :disabled="useSaving"><CheckIcon />{{ useSaving ? 'Menyimpan…' : 'Catat pemakaian' }}</button>
        </div>
      </form>
    </AppModal>

    <StockRepairModal v-if="showRepair" kind="materials" @close="showRepair = false" @done="reload" />
  </div>
</template>
