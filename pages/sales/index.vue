<script setup>
import { AdjustmentsHorizontalIcon, ArrowUturnLeftIcon, BanknotesIcon, CheckIcon, DocumentTextIcon, MagnifyingGlassIcon, PlusIcon, TrashIcon } from '@heroicons/vue/24/outline'
import { normalizeProductStatus } from '~/utils/productStatus.js'
import { SALE_METHOD_OPTIONS, discountedTotal, saleDiscountText, saleLate, saleRemaining, saleStatus } from '~/utils/saleView.js'
import { PERIOD_OPTIONS, inPeriod, periodNote, periodTitle } from '~/utils/period.js'
import { shortDate } from '~/utils/dateText.js'

const route = useRoute()
const { data: sales, refresh } = await useFetch('/api/sales')
const { data: products, refresh: refreshProducts } = await useFetch('/api/products')
const today = todayStr()

const STATUSES = [{ id: '', label: 'Semua' }, { id: 'unpaid', label: 'Belum lunas' }, { id: 'paid', label: 'Lunas' }]
const search = ref('')
const status = ref(['unpaid', 'paid'].includes(route.query.status) ? route.query.status : '')
const period = ref(status.value === 'unpaid' ? '' : 'month')
const dateFrom = ref('')
const dateTo = ref('')
const showFilters = ref(false)

const rows = computed(() =>
  (sales.value || []).map((s) => ({
    ...s,
    title: String(s.productName || '').replace(' · ', ' '),
    gross: (s.salePricePerUnit || 0) * (s.quantity || 0),
    due: saleRemaining(s),
    state: saleStatus(s, today)
  }))
)
const inRange = computed(() => rows.value.filter((s) => inPeriod(s.date, period.value, { today, from: dateFrom.value, to: dateTo.value })))
const matching = computed(() => {
  const q = search.value.trim().toLowerCase()
  if (!q) return inRange.value
  return inRange.value.filter((s) => [s.title, s.customerName, s.invoiceNumber, s.notes].some((v) => String(v || '').toLowerCase().includes(q)))
})
const isPaid = (s) => s.paymentStatus === 'paid'
const tabs = computed(() => STATUSES.map((t) => ({ ...t, count: matching.value.filter((s) => !t.id || isPaid(s) === (t.id === 'paid')).length })))
const filtered = computed(() => matching.value.filter((s) => !status.value || isPaid(s) === (status.value === 'paid')))
const { page, pageSize, paged, total, totalPages, rangeStart, rangeEnd, reset } = usePagination(filtered, 10)
watch([search, status, period, dateFrom, dateTo], reset)

function showAllUnpaid() {
  search.value = ''
  status.value = 'unpaid'
  period.value = ''
}
function clearFilters() {
  search.value = ''
  status.value = ''
  period.value = ''
}
const hasFilter = computed(() => !!(search.value || status.value || period.value))

const sum = (list, key) => list.reduce((a, r) => a + (r[key] || 0), 0)
const cards = computed(() => {
  const list = inRange.value
  const open = rows.value.filter((s) => !isPaid(s))
  const late = open.filter((s) => saleLate(s, today)).length
  return [
    { label: 'Transaksi', value: `${list.length} penjualan`, note: periodNote(period.value) },
    { label: 'Pendapatan kotor', value: formatIDR(sum(list, 'grossRevenue')), note: 'sebelum modal' },
    { label: 'Pendapatan bersih', value: formatIDR(sum(list, 'netMargin')), note: 'setelah diskon dan modal barang', tone: sum(list, 'netMargin') < 0 ? 'text-red-600' : 'text-green-600' },
    // Tagihan lama tetap dihitung walau daftar sedang dibatasi per bulan.
    { label: 'Belum dibayar', value: formatIDR(sum(open, 'due')), note: open.length ? `${open.length} invoice${late ? `, ${late} terlambat` : ''}` : 'semua lunas', tone: late ? 'text-red-600' : '', onClick: open.length ? showAllUnpaid : null }
  ]
})

const payTarget = ref(null)
async function afterPay() {
  payTarget.value = null
  await refresh()
}
function rowActions(s) {
  return [
    { label: 'Buka invoice', icon: DocumentTextIcon, to: `/sales/${s.id}/invoice` },
    { label: isPaid(s) ? 'Ubah pembayaran' : 'Catat pembayaran', icon: BanknotesIcon, onClick: () => (payTarget.value = s) },
    isPaid(s) && { label: 'Tandai belum dibayar', icon: ArrowUturnLeftIcon, onClick: () => markUnpaid(s) },
    { label: 'Hapus penjualan', icon: TrashIcon, danger: true, onClick: () => remove(s) }
  ]
}

// Form catat penjualan
const showForm = ref(false)
const form = ref({})
const errorMsg = ref('')
const saving = ref(false)

const sellableProducts = computed(() => (products.value || []).filter((p) => !p.hasSale))

function preferredProduct() {
  const list = sellableProducts.value
  return (
    list.find((p) => normalizeProductStatus(p.status) === 'in_progress') ||
    list.find((p) => normalizeProductStatus(p.status) === 'waiting') ||
    list[0] ||
    null
  )
}

function applyProject(p) {
  form.value.quantity = 1
  form.value.salePricePerUnit = p?.grossRevenue || p?.revenue || 0
  form.value.customerName = p?.customerName || ''
  form.value.downPaymentAmount = p?.downPaymentTotal || 0
}

function openAdd() {
  const p = preferredProduct()
  form.value = {
    date: todayStr(),
    productId: p?.id || '',
    quantity: 1,
    salePricePerUnit: p?.grossRevenue || p?.revenue || 0,
    customerName: p?.customerName || '',
    notes: '',
    discountAmount: 0,
    discountKind: 'amount',
    discountPercent: 0,
    downPaymentAmount: p?.downPaymentTotal || 0,
    paymentNotes: '',
    paymentStatus: 'paid',
    paymentMethod: 'cash',
    paidAt: todayStr(),
    dueDate: ''
  }
  errorMsg.value = ''
  showForm.value = true
}

const selectedProduct = computed(() =>
  (products.value || []).find((p) => p.id === Number(form.value.productId))
)

const preview = computed(() => {
  const p = selectedProduct.value
  const totals = discountedTotal(
    Math.max(Number(form.value.salePricePerUnit) || 0, 0),
    // Diskon hanya diisi saat langsung lunas.
    form.value.paymentStatus === 'paid' ? form.value : {},
    p?.downPaymentTotal ?? form.value.downPaymentAmount
  )
  return {
    ...totals,
    hasCost: !!p?.hasRab,
    goodsCost: p?.hasRab ? p.goodsCost || 0 : 0,
    goodsSale: p?.goodsSale || 0,
    serviceSale: p?.serviceSale || 0
  }
})
const belowCost = computed(() => preview.value.hasCost && preview.value.net < preview.value.goodsCost)
const rabValue = computed(() => selectedProduct.value?.grossRevenue || selectedProduct.value?.revenue || 0)
const projectOptions = computed(() =>
  sellableProducts.value.map((p) => ({
    value: p.id,
    label: [p.name, p.customerName].filter(Boolean).join(', '),
    hint: [p.hasRab ? formatIDR(p.grossRevenue || p.revenue) : '', p.downPaymentTotal ? `DP ${formatIDR(p.downPaymentTotal)}` : ''].filter(Boolean).join(', ')
  }))
)

watch(
  () => form.value.productId,
  (id) => {
    if (!showForm.value) return
    applyProject((products.value || []).find((p) => p.id === Number(id)))
  }
)

watch(
  () => form.value.paymentStatus,
  (status) => {
    if (!showForm.value) return
    if (status === 'paid') {
      if (!form.value.paidAt) form.value.paidAt = form.value.date || todayStr()
      if (!form.value.paymentMethod) form.value.paymentMethod = 'cash'
    } else if (!form.value.dueDate) {
      const base = form.value.date || todayStr()
      const d = new Date(`${base}T00:00:00`)
      d.setDate(d.getDate() + 7)
      form.value.dueDate = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
    }
  }
)

async function save() {
  errorMsg.value = ''
  saving.value = true
  // Isian khusus "sudah dibayar" yang tersembunyi jangan ikut tersimpan.
  const unpaidReset = form.value.paymentStatus === 'paid' ? {} : { discountKind: 'amount', discountAmount: 0, discountPercent: 0, paymentNotes: '' }
  try {
    await $fetch('/api/sales', { method: 'POST', body: { ...form.value, ...unpaidReset, channel: 'direct', marketplaceFeePercent: 0 } })
    showForm.value = false
    await refresh()
    await refreshProducts()
    useToast().success('Penjualan tercatat.')
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal menyimpan'
  } finally {
    saving.value = false
  }
}
async function markUnpaid(s) {
  try {
    await $fetch(`/api/sales/${s.id}/payment`, { method: 'PUT', body: { paymentStatus: 'unpaid' } })
    await refresh()
    useToast().success('Ditandai belum bayar.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal memperbarui pembayaran')
  }
}
async function remove(s) {
  if (!(await useConfirm().confirm('Hapus catatan penjualan ini?'))) return
  await $fetch(`/api/sales/${s.id}`, { method: 'DELETE' })
  await refresh()
  await refreshProducts()
}

useOpenFromQuery(({ projectId }) => {
  openAdd()
  const p = sellableProducts.value.find((row) => row.id === projectId)
  if (!p) return
  form.value.productId = p.id
  applyProject(p)
})
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <div class="flex items-start justify-between gap-3">
      <div class="min-w-0">
        <h1 class="page-title">Penjualan & Invoice</h1>
        <p class="mt-0.5 text-sm text-ink-500">{{ periodTitle(period, today) }}</p>
      </div>
      <button class="btn-primary shrink-0" @click="openAdd"><PlusIcon />Catat<span class="hidden sm:inline -ml-1">penjualan</span></button>
    </div>

    <StatStrip :cards="cards" />

    <div class="flex flex-col gap-2 lg:flex-row lg:items-center lg:justify-between">
      <div class="tab-bar order-last lg:order-first" role="group" aria-label="Status pembayaran">
        <button v-for="t in tabs" :key="t.id" type="button" class="tab" :class="status === t.id ? 'tab--active' : ''" :aria-pressed="status === t.id" @click="status = t.id">
          {{ t.label }}<span class="text-xs font-medium" :class="status === t.id ? 'text-accent-500' : 'text-ink-500'">{{ t.count }}</span>
        </button>
      </div>
      <div class="flex flex-wrap gap-2 md:flex-nowrap">
        <div class="relative flex-1 min-w-0 md:order-last lg:w-60 lg:flex-none">
          <MagnifyingGlassIcon class="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-ink-400 pointer-events-none" />
          <input v-model="search" class="input pl-9" type="search" enterkeyhint="search" autocomplete="off" placeholder="Pelanggan atau invoice" aria-label="Cari penjualan" />
        </div>
        <button type="button" class="btn-secondary !px-2.5 md:hidden" aria-label="Filter" :aria-expanded="showFilters" :class="period !== 'month' ? '!border-accent-500 !text-accent-500' : ''" @click="showFilters = !showFilters"><AdjustmentsHorizontalIcon /></button>
        <AppSelect v-model="period" class="w-full md:!block md:w-44" :class="showFilters ? '' : 'hidden'" :options="PERIOD_OPTIONS" aria-label="Filter tanggal" />
      </div>
    </div>
    <div v-if="period === 'range'" class="grid grid-cols-2 gap-2 max-w-sm lg:ml-auto">
      <div class="date-field"><label class="label">Dari</label><DateInput v-model="dateFrom" /></div>
      <div class="date-field"><label class="label">Sampai</label><DateInput v-model="dateTo" /></div>
    </div>

    <div v-if="!total" class="panel px-4 py-10 text-center text-sm text-ink-500">
      <p>{{ rows.length ? 'Tidak ada penjualan yang cocok.' : 'Belum ada penjualan.' }}</p>
      <button v-if="rows.length && hasFilter" type="button" class="link-action mt-2" @click="clearFilters">Lihat semua penjualan</button>
    </div>

    <div v-else class="panel overflow-hidden">
      <!-- Tabel (desktop) -->
      <div class="hidden md:block overflow-x-auto">
        <table class="table-std table-roomy">
          <thead>
            <tr>
              <th>Proyek</th>
              <th>Tanggal</th>
              <th>Invoice</th>
              <th>Status</th>
              <th class="text-right">Belum dibayar</th>
              <th class="text-right">Nilai</th>
              <th><span class="sr-only">Aksi</span></th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="s in paged" :key="s.id" class="hover:bg-ink-50/60">
              <td class="min-w-[12rem]">
                <NuxtLink :to="`/sales/${s.id}/invoice`" class="font-semibold hover:text-accent-600">{{ s.title }}</NuxtLink>
                <div v-if="s.customerName" class="text-xs text-ink-500">{{ s.customerName }}</div>
                <div v-if="s.notes" class="text-xs text-ink-500">{{ s.notes }}</div>
              </td>
              <td class="whitespace-nowrap">{{ shortDate(s.date, today) }}</td>
              <td class="whitespace-nowrap">{{ s.invoiceNumber || '–' }}</td>
              <td>
                <span class="badge" :class="s.state.class">{{ s.state.label }}</span>
                <div v-if="s.state.note" class="mt-1 text-xs text-ink-500 whitespace-nowrap">{{ s.state.note }}</div>
                <div v-if="s.paymentNotes" class="text-xs text-ink-500 break-words">{{ s.paymentNotes }}</div>
              </td>
              <td class="num">
                <template v-if="s.due">
                  {{ formatIDR(s.due) }}
                  <div v-if="s.state.due" class="text-xs" :class="s.state.bad ? 'text-red-600' : 'text-ink-500'">{{ s.state.due }}</div>
                </template>
                <span v-else class="text-ink-500">–</span>
              </td>
              <td class="num">
                <span class="font-medium">{{ formatIDR(s.gross) }}</span>
                <div v-if="s.discountAmount" class="text-xs text-ink-500">{{ saleDiscountText(s, formatIDR) }}</div>
              </td>
              <td class="!py-1 text-right"><RowMenu :items="rowActions(s)" :label="`Aksi untuk ${s.title}`" /></td>
            </tr>
          </tbody>
        </table>
      </div>

      <!-- Daftar (HP) -->
      <ul class="md:hidden divide-y divide-ink-200 px-4">
        <li v-for="s in paged" :key="s.id" class="relative py-3.5">
          <div class="flex items-start gap-3">
            <div class="min-w-0 flex-1">
              <NuxtLink :to="`/sales/${s.id}/invoice`" class="block text-sm font-semibold break-words after:absolute after:inset-0">{{ s.title }}</NuxtLink>
              <p v-if="s.customerName" class="text-xs text-ink-500">{{ s.customerName }}</p>
            </div>
            <div class="shrink-0 text-right">
              <p class="text-sm font-semibold">{{ formatIDR(s.gross) }}</p>
              <span class="badge mt-1" :class="s.state.class">{{ s.state.label }}</span>
            </div>
          </div>
          <div class="mt-1 flex items-center justify-between gap-2">
            <p class="min-w-0 text-xs text-ink-600">
              {{ [shortDate(s.date, today), s.invoiceNumber, s.due ? `sisa ${formatIDR(s.due)}` : s.state.note && `dibayar ${s.state.note}`, s.discountAmount ? saleDiscountText(s, formatIDR) : ''].filter(Boolean).join(' / ') }}
              <span v-if="s.state.bad" class="text-red-600">{{ s.state.due }}</span>
              <span v-if="s.notes || s.paymentNotes" class="block text-ink-500">{{ [s.notes, s.paymentNotes].filter(Boolean).join(', ') }}</span>
            </p>
            <RowMenu class="relative -my-2 -mr-2" :items="rowActions(s)" :label="`Aksi untuk ${s.title}`" />
          </div>
        </li>
      </ul>
      <AppPagination v-model:page="page" v-model:page-size="pageSize" :total-pages="totalPages" :total="total" :range-start="rangeStart" :range-end="rangeEnd" />
    </div>

    <AppModal v-if="showForm" title="Catat penjualan" size="lg" @close="showForm = false">
      <form class="space-y-4" @submit.prevent="save">
        <div class="grid grid-cols-1 sm:grid-cols-2 gap-4">
          <div class="date-field">
            <label class="label">Tanggal</label>
            <DateInput v-model="form.date" required />
          </div>
          <div class="min-w-0">
            <label class="label">Proyek</label>
            <AppSelect v-model="form.productId" :options="projectOptions" :placeholder="projectOptions.length ? 'Pilih proyek' : 'Tidak ada proyek yang belum tercatat'" :disabled="!projectOptions.length" searchable search-placeholder="Cari proyek atau pelanggan…" required aria-label="Proyek" />
          </div>
        </div>
        <p v-if="selectedProduct?.hasRab" class="note-box bg-accent-100 text-accent-700">
          Nilai RAB {{ formatIDR(rabValue) }}.<template v-if="selectedProduct.downPaymentTotal"> DP {{ formatIDR(selectedProduct.downPaymentTotal) }} dipotong di invoice.</template>
        </p>
        <p v-else-if="selectedProduct" class="note-box bg-amber-100 text-amber-700">
          Proyek ini belum punya RAB, jadi nilai penjualan diisi sendiri.<template v-if="selectedProduct.downPaymentTotal"> DP {{ formatIDR(selectedProduct.downPaymentTotal) }} dipotong di invoice.</template>
        </p>
        <p v-else-if="!projectOptions.length" class="note-box bg-ink-50 text-ink-600">Semua proyek sudah tercatat atau belum ada proyek. Buat RAB deal dulu, lalu catat penjualannya di sini.</p>

        <div class="grid grid-cols-1 sm:grid-cols-2 gap-4">
          <div>
            <div class="flex items-baseline justify-between gap-2">
              <label class="label">Nilai penjualan</label>
              <button v-if="selectedProduct?.hasRab" type="button" class="link-action" @click="form.salePricePerUnit = rabValue">Pakai nilai RAB</button>
            </div>
            <IdrInput v-model="form.salePricePerUnit" required input-class="w-full" />
          </div>
          <label class="block">
            <span class="label">Nama pelanggan</span>
            <input v-model="form.customerName" class="input" placeholder="Opsional, tampil di invoice" />
          </label>
          <div>
            <label class="label">Status bayar</label>
            <AppSelect v-model="form.paymentStatus" :options="[{ value: 'unpaid', label: 'Belum dibayar' }, { value: 'paid', label: 'Sudah dibayar' }]" aria-label="Status bayar" />
          </div>
          <template v-if="form.paymentStatus === 'paid'">
            <div>
              <label class="label">Metode</label>
              <AppSelect v-model="form.paymentMethod" :options="SALE_METHOD_OPTIONS" aria-label="Metode" />
            </div>
            <div class="date-field">
              <label class="label">Tanggal bayar</label>
              <DateInput v-model="form.paidAt" />
            </div>
            <DiscountInput :form="form" :gross="preview.gross" @update="Object.assign(form, $event)" />
            <label class="block sm:col-span-2">
              <span class="label">Catatan pembayaran</span>
              <textarea v-model="form.paymentNotes" class="input min-h-[4rem]" rows="2" placeholder="Opsional"></textarea>
            </label>
          </template>
          <template v-else>
            <div class="date-field">
              <label class="label">Jatuh tempo</label>
              <DateInput v-model="form.dueDate" />
            </div>
            <p class="-mt-1 text-xs text-ink-500 sm:col-span-2">Pengingat dikirim pada tanggal jatuh tempo, lalu setiap hari sampai lunas.</p>
          </template>
        </div>
        <label class="block">
          <span class="label">Catatan</span>
          <input v-model="form.notes" class="input" placeholder="Opsional" />
        </label>

        <dl class="sum-box">
          <template v-if="preview.hasCost">
            <div v-if="preview.goodsSale"><dt>Barang</dt><dd>{{ formatIDR(preview.goodsSale) }}</dd></div>
            <div v-if="preview.serviceSale"><dt>Jasa</dt><dd>{{ formatIDR(preview.serviceSale) }}</dd></div>
            <div v-if="preview.goodsCost"><dt>Modal barang</dt><dd>{{ formatIDR(preview.goodsCost) }}</dd></div>
          </template>
          <div><dt>Pendapatan</dt><dd>{{ formatIDR(preview.gross) }}</dd></div>
          <div v-if="preview.discount"><dt>Diskon</dt><dd>- {{ formatIDR(preview.discount) }}</dd></div>
          <div v-if="preview.downPayment"><dt>Uang muka</dt><dd>- {{ formatIDR(preview.downPayment) }}</dd></div>
          <div class="sum-box__total">
            <dt>{{ form.paymentStatus === 'paid' ? 'Diterima' : 'Sisa tagihan' }}</dt>
            <dd :class="form.paymentStatus === 'paid' ? 'text-green-600' : ''">{{ formatIDR(preview.due) }}</dd>
          </div>
        </dl>
        <p v-if="belowCost" class="note-box bg-red-100 text-red-700">Nilai penjualan di bawah modal barang, jadi transaksi ini rugi.</p>
        <p v-if="errorMsg" class="text-sm text-red-600">{{ errorMsg }}</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="showForm = false">Batal</button>
          <button type="submit" class="btn-primary flex-1 sm:flex-none" :disabled="saving || !form.productId"><CheckIcon />{{ saving ? 'Menyimpan…' : 'Simpan penjualan' }}</button>
        </div>
      </form>
    </AppModal>

    <SalePayModal v-if="payTarget" :sale="payTarget" @close="payTarget = null" @saved="afterPay" />
  </div>
</template>
