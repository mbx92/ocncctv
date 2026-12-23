<script setup>
import { AdjustmentsHorizontalIcon, CheckIcon, MagnifyingGlassIcon, PencilSquareIcon, PlusIcon, TrashIcon } from '@heroicons/vue/24/outline'
import { categoryNameOf } from '~/utils/expenseCategory.js'
import { PERIOD_OPTIONS, inPeriod, periodNote, periodTitle } from '~/utils/period.js'
import { shortDate } from '~/utils/dateText.js'
import { technicianPayStatus } from '~/utils/technicianPortal.js'
import { isPersonalCategory, personalCapitalShortfall } from '~/utils/personalExpense.js'

const route = useRoute()
const today = todayStr()
const productId = ref(Number(route.query.productId) || '')
const search = ref('')
const category = ref('')
// Dibuka dari halaman proyek: tampilkan semua tanggal untuk proyek itu.
const period = ref(productId.value ? '' : 'month')
const dateFrom = ref('')
const dateTo = ref('')
const showFilters = ref(false)

const { data: expenses, refresh } = await useFetch('/api/expenses', {
  query: computed(() => (productId.value ? { productId: productId.value } : {}))
})
const { data: unpaidWages, refresh: refreshUnpaid } = await useFetch('/api/technicians/unpaid', { default: () => [] })
const { data: products } = await useFetch('/api/products')
const { data: systemProjects } = await useFetch('/api/system-projects', { default: () => [] })
const { data: categories, refresh: refreshCategories } = await useFetch('/api/expense-categories')
const { data: technicians, refresh: refreshTechnicians } = await useFetch('/api/technicians')

function sourceNote(e) {
  if (e.fromPurchase) return `Dari pembelian${e.productName ? `, ${e.productName}` : ''}`
  if (e.fromMachine) return 'Dari Peralatan, ubah di sana'
  return ''
}
const rows = computed(() =>
  (expenses.value || []).map((e) => ({
    ...e,
    categoryLabel: e.categoryName || categoryNameOf(categories.value, e.category),
    project: [e.projectName, e.systemProjectName].filter(Boolean).join(', '),
    note: sourceNote(e)
  }))
)
const filtered = computed(() => {
  const q = search.value.trim().toLowerCase()
  return rows.value.filter((e) =>
    (!category.value || e.category === category.value) &&
    inPeriod(e.date, period.value, { today, from: dateFrom.value, to: dateTo.value }) &&
    (!q || [e.description, e.productName, e.project, e.technicianName, e.categoryLabel].some((v) => String(v || '').toLowerCase().includes(q))))
})
const grandTotal = computed(() => filtered.value.reduce((a, e) => a + e.amount, 0))
const byCategory = computed(() => {
  const map = new Map()
  for (const e of filtered.value) map.set(e.categoryLabel, (map.get(e.categoryLabel) || 0) + e.amount)
  const list = [...map].map(([name, amount]) => ({ name, amount })).sort((a, b) => b.amount - a.amount)
  const max = Math.max(...list.map((c) => c.amount), 1)
  return list.map((c) => ({ ...c, width: Math.max((c.amount / max) * 100, 2) }))
})
const { page, pageSize, paged, total, totalPages, rangeStart, rangeEnd, reset } = usePagination(filtered, 10)
watch([search, category, productId, period, dateFrom, dateTo], reset)

const categoryOptions = computed(() => [{ value: '', label: 'Semua kategori' }, ...(categories.value || []).map((c) => ({ value: c.key, label: c.name }))])
const projectOptions = computed(() => [{ value: '', label: 'Semua proyek' }, ...(products.value || []).map((p) => ({ value: p.id, label: p.name, hint: p.customerName }))])
const totalNote = computed(() => {
  const narrowed = search.value || category.value || productId.value
  return `Total ${periodNote(period.value)}${narrowed ? ', sesuai filter' : ''}`
})
function clearFilters() {
  search.value = ''
  category.value = ''
  productId.value = ''
  period.value = ''
}
function rowActions(e) {
  if (e.fromMachine) return []
  return [
    { label: 'Ubah pengeluaran', icon: PencilSquareIcon, onClick: () => openEdit(e) },
    { label: 'Hapus pengeluaran', icon: TrashIcon, danger: true, onClick: () => remove(e) }
  ]
}

const showForm = ref(false)
const showCategories = ref(false)
const showTechnicians = ref(false)
const editing = ref(null)
const form = ref({})
const errorMsg = ref('')
const saving = ref(false)
const technicianWork = ref(null)
const loadingTechnicianWork = ref(false)
const selectedWageIds = ref([])
const wagePayouts = ref({})
const personalDraw = ref(null)
const loadingPersonalDraw = ref(false)

function isTechnicianExpense() {
  return form.value.category === 'technician'
}
function isWageCreate() {
  return isTechnicianExpense() && !editing.value
}
const selectedCategory = computed(() => (categories.value || []).find((c) => c.key === form.value.category))
const formKind = computed(() => {
  if (isPersonalCategory({ key: form.value.category, name: selectedCategory.value?.name })) return 'personal'
  switch (form.value.category) {
    case 'technician':
      return 'technician'
    case 'material':
    case 'packaging':
      return 'stock'
    case 'machine':
      return 'asset'
    case 'electricity':
      return 'utility'
    case 'tool':
      return 'tool'
    case 'rnd':
      return 'rnd'
    default:
      return 'general'
  }
})
const formTitle = computed(() => {
  if (editing.value) return 'Ubah pengeluaran'
  if (formKind.value === 'personal') return 'Catat pengeluaran pribadi'
  return isTechnicianExpense() ? 'Catat upah teknisi' : 'Catat pengeluaran'
})
const formSubtitle = computed(() => {
  switch (formKind.value) {
    case 'technician':
      return editing.value ? 'Ubah nominal atau proyek upah yang sudah tercatat.' : 'Bisa diambil sebagian. Sisanya tetap belum dibayar.'
    case 'personal':
      return 'Dipotong dari upah pemilik lebih dulu'
    case 'utility':
      return 'Tagihan listrik, token, atau utilitas. Masuk biaya operasional.'
    case 'tool':
      return 'Perkakas kecil atau bahan habis pakai, bukan aset di Peralatan.'
    case 'rnd':
      return 'Bisa untuk proyek tertentu atau riset umum tanpa proyek.'
    default:
      return 'Mengurangi kas'
  }
})
const descriptionPlaceholder = computed(() => {
  if (formKind.value === 'personal') return 'Makan, bensin pribadi, belanja rumah…'
  const placeholders = {
    electricity: 'Token listrik atau tagihan PLN',
    tool: 'Tang, bor, konektor…',
    rnd: 'Uji coba, sampel, atau riset',
    material: 'Beli kabel atau conduit (stok tidak bertambah)',
    packaging: 'Beli kamera atau NVR (stok tidak bertambah)',
    machine: 'Beli alat (tanpa masuk daftar aset)',
    other: 'Bensin, ongkir, sewa…',
    technician: 'Upah teknisi'
  }
  return placeholders[form.value.category] || 'Keterangan pengeluaran'
})
const showProjectField = computed(() => {
  if (isWageCreate()) return false
  return ['stock', 'tool', 'rnd', 'general', 'technician'].includes(formKind.value)
})
const personalRemaining = computed(() => {
  const remaining = Number(personalDraw.value?.remaining) || 0
  const current = editing.value && isPersonalCategory({ key: editing.value.category })
    ? Number(editing.value.amount) || 0
    : 0
  return remaining + current
})
const personalShortfall = computed(() => personalCapitalShortfall(form.value.amount, personalRemaining.value))
const wageProjects = computed(() => technicianWork.value?.projects || [])
const unpaidWageProjects = computed(() => wageProjects.value.filter((p) => p.unpaidAmount > 0))
const selectedWageTotal = computed(() =>
  selectedWageIds.value.reduce((sum, id) => sum + Math.max(Math.round(Number(wagePayouts.value[id]) || 0), 0), 0)
)
const allUnpaidSelected = computed(
  () =>
    unpaidWageProjects.value.length > 0 &&
    unpaidWageProjects.value.every((p) => selectedWageIds.value.includes(p.id))
)

function isWageSelected(id) {
  return selectedWageIds.value.includes(id)
}
function toggleWage(project) {
  if (!project?.unpaidAmount) return
  if (isWageSelected(project.id)) {
    selectedWageIds.value = selectedWageIds.value.filter((id) => id !== project.id)
    const next = { ...wagePayouts.value }
    delete next[project.id]
    wagePayouts.value = next
  } else {
    selectedWageIds.value = [...selectedWageIds.value, project.id]
    wagePayouts.value = { ...wagePayouts.value, [project.id]: project.unpaidAmount }
  }
}
function toggleAllUnpaidWages() {
  if (allUnpaidSelected.value) {
    selectedWageIds.value = []
    wagePayouts.value = {}
    return
  }
  selectedWageIds.value = unpaidWageProjects.value.map((p) => p.id)
  wagePayouts.value = Object.fromEntries(unpaidWageProjects.value.map((p) => [p.id, p.unpaidAmount]))
}
function setWagePayout(project, amount) {
  const max = Math.max(Math.round(Number(project.unpaidAmount) || 0), 0)
  wagePayouts.value = {
    ...wagePayouts.value,
    [project.id]: Math.min(Math.max(Math.round(Number(amount) || 0), 0), max)
  }
}

async function loadTechnicianProjects() {
  const technicianId = form.value.technicianId
  if (!isWageCreate() || !technicianId) {
    technicianWork.value = null
    selectedWageIds.value = []
    wagePayouts.value = {}
    return
  }
  loadingTechnicianWork.value = true
  try {
    technicianWork.value = await $fetch(`/api/technicians/${technicianId}/work`)
    selectedWageIds.value = []
    wagePayouts.value = {}
  } catch {
    technicianWork.value = null
    selectedWageIds.value = []
    wagePayouts.value = {}
  } finally {
    loadingTechnicianWork.value = false
  }
}

async function loadPersonalDraw() {
  if (formKind.value !== 'personal') {
    personalDraw.value = null
    return
  }
  loadingPersonalDraw.value = true
  try {
    personalDraw.value = await $fetch('/api/expenses/personal-draw')
    if (personalDraw.value?.technician?.id) {
      form.value.technicianId = String(personalDraw.value.technician.id)
    }
  } catch {
    personalDraw.value = null
  } finally {
    loadingPersonalDraw.value = false
  }
}

function openAdd() {
  editing.value = null
  form.value = {
    date: todayStr(),
    category: 'other',
    description: '',
    amount: 0,
    relatedProductId: '',
    systemProjectId: '',
    technicianId: ''
  }
  technicianWork.value = null
  selectedWageIds.value = []
  wagePayouts.value = {}
  personalDraw.value = null
  errorMsg.value = ''
  showForm.value = true
}
function openEdit(e) {
  editing.value = e
  form.value = {
    ...e,
    relatedProductId: e.relatedProductId || '',
    systemProjectId: e.systemProjectId || '',
    technicianId: e.technicianId != null ? String(e.technicianId) : ''
  }
  technicianWork.value = null
  selectedWageIds.value = []
  wagePayouts.value = {}
  personalDraw.value = null
  errorMsg.value = ''
  showForm.value = true
  loadPersonalDraw()
}
function openTechnicians() {
  showTechnicians.value = true
}
function closeTechnicians() {
  showTechnicians.value = false
  refreshTechnicians()
}

function onExpenseTechnician() {
  if (form.value.technicianId && !editing.value) form.value.category = 'technician'
  loadTechnicianProjects()
}

function onExpenseCategoryChange() {
  if (formKind.value === 'personal') {
    technicianWork.value = null
    selectedWageIds.value = []
    wagePayouts.value = {}
    form.value.relatedProductId = ''
    loadPersonalDraw()
    return
  }
  personalDraw.value = null
  if (!isTechnicianExpense()) {
    form.value.technicianId = ''
    technicianWork.value = null
    selectedWageIds.value = []
    wagePayouts.value = {}
  } else {
    loadTechnicianProjects()
  }
  if (!showProjectField.value) form.value.relatedProductId = ''
}

async function onTechnicianCreated(created) {
  await refreshTechnicians()
  if (created?.id != null) {
    form.value.technicianId = String(created.id)
    onExpenseTechnician()
  }
}

async function onCategoryCreated(created) {
  await refreshCategories()
  form.value.category = created.key
  onExpenseCategoryChange()
}
async function onCategoryRemoved(row) {
  await refreshCategories()
  if (form.value.category !== row.key) return
  form.value.category = 'other'
  onExpenseCategoryChange()
}
async function save() {
  errorMsg.value = ''
  saving.value = true
  try {
    if (isWageCreate()) {
      if (!form.value.technicianId) {
        errorMsg.value = 'Pilih teknisi'
        return
      }
      if (!selectedWageIds.value.length) {
        errorMsg.value = 'Centang minimal satu proyek'
        return
      }
      const lines = selectedWageIds.value.map((id) => ({
        productId: id,
        amount: Math.max(Math.round(Number(wagePayouts.value[id]) || 0), 0)
      }))
      if (lines.some((line) => line.amount <= 0)) {
        errorMsg.value = 'Isi nominal yang diambil untuk setiap proyek yang dipilih'
        return
      }
      const result = await $fetch('/api/expenses/technician-wages', {
        method: 'POST',
        body: {
          date: form.value.date,
          technicianId: form.value.technicianId,
          lines
        }
      })
      useToast().success(`Tersimpan ${result.count} upah teknisi.`)
    } else {
      if (formKind.value === 'personal' && personalDraw.value?.technician?.id) {
        form.value.technicianId = String(personalDraw.value.technician.id)
        form.value.relatedProductId = ''
      }
      const saved = editing.value
        ? await $fetch(`/api/expenses/${editing.value.id}`, { method: 'PUT', body: form.value })
        : await $fetch('/api/expenses', { method: 'POST', body: form.value })
      if (saved?.capitalWithdrawal?.amount) {
        useToast().success(`Tersimpan. Penarikan modal ${formatIDR(saved.capitalWithdrawal.amount)}.`)
      }
    }
    showForm.value = false
    await Promise.all([refresh(), refreshUnpaid()])
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal menyimpan'
  } finally {
    saving.value = false
  }
}
async function remove(e) {
  if (!(await useConfirm().confirm(`Hapus pengeluaran "${e.description}"?`))) return
  try {
    await $fetch(`/api/expenses/${e.id}`, { method: 'DELETE' })
    await Promise.all([refresh(), refreshUnpaid()])
  } catch (err) {
    useToast().error(err.data?.statusMessage || 'Gagal menghapus')
  }
}

// Form upah dengan teknisi (dan proyek) yang sudah terpilih.
async function openWage(technicianId, projectId) {
  openAdd()
  form.value.category = 'technician'
  form.value.technicianId = technicianId ? String(technicianId) : ''
  await loadTechnicianProjects()
  const work = unpaidWageProjects.value.find((p) => p.id === projectId)
  if (work && !isWageSelected(work.id)) toggleWage(work)
}
useOpenFromQuery(({ projectId, technicianId }) => {
  if (technicianId) return openWage(technicianId, projectId)
  openAdd()
  if (projectId) form.value.relatedProductId = projectId
})
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <div class="flex items-start justify-between gap-3">
      <div class="min-w-0">
        <h1 class="page-title">Pengeluaran</h1>
        <p class="mt-0.5 text-sm text-ink-500">{{ periodTitle(period, today) }}</p>
      </div>
      <button class="btn-primary shrink-0" @click="openAdd"><PlusIcon />Catat<span class="hidden sm:inline -ml-1">pengeluaran</span></button>
    </div>

    <div class="grid grid-cols-1 items-start gap-3 md:gap-4 xl:grid-cols-[minmax(0,1fr)_22.5rem]">
      <div class="min-w-0 space-y-3 md:space-y-4">
        <div class="flex flex-wrap gap-2 md:flex-nowrap">
          <div class="relative flex-1 min-w-0">
            <MagnifyingGlassIcon class="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-ink-400 pointer-events-none" />
            <input v-model="search" class="input pl-9" type="search" enterkeyhint="search" autocomplete="off" placeholder="Deskripsi" aria-label="Cari pengeluaran" />
          </div>
          <button type="button" class="btn-secondary !px-2.5 md:hidden" aria-label="Filter" :aria-expanded="showFilters" :class="category || productId || period !== 'month' ? '!border-accent-500 !text-accent-500' : ''" @click="showFilters = !showFilters"><AdjustmentsHorizontalIcon /></button>
          <AppSelect v-model="category" class="w-full md:!block md:w-40" :class="showFilters ? '' : 'hidden'" :options="categoryOptions" search-placeholder="Cari kategori…" aria-label="Filter kategori" />
          <AppSelect v-model="productId" class="w-full md:!block md:w-40" :class="showFilters ? '' : 'hidden'" :options="projectOptions" search-placeholder="Cari proyek…" aria-label="Filter proyek" />
          <AppSelect v-model="period" class="w-full md:!block md:w-40" :class="showFilters ? '' : 'hidden'" :options="PERIOD_OPTIONS" aria-label="Filter tanggal" />
        </div>
        <div v-if="period === 'range'" class="grid grid-cols-2 gap-2 max-w-sm md:ml-auto">
          <div class="date-field"><label class="label">Dari</label><DateInput v-model="dateFrom" /></div>
          <div class="date-field"><label class="label">Sampai</label><DateInput v-model="dateTo" /></div>
        </div>

        <div v-if="!total" class="panel px-4 py-10 text-center text-sm text-ink-500">
          <p>Tidak ada pengeluaran{{ period === 'month' && !search && !category && !productId ? ' bulan ini' : ' yang cocok' }}.</p>
          <button v-if="search || category || productId || period" type="button" class="link-action mt-2" @click="clearFilters">Lihat semua pengeluaran</button>
        </div>
        <div v-else class="panel overflow-hidden">
          <!-- Tabel (desktop) -->
          <div class="hidden md:block overflow-x-auto">
            <table class="table-std table-roomy">
              <thead>
                <tr>
                  <th>Pengeluaran</th>
                  <th>Tanggal</th>
                  <th>Kategori</th>
                  <th>Proyek</th>
                  <th class="text-right">Jumlah</th>
                  <th><span class="sr-only">Aksi</span></th>
                </tr>
              </thead>
              <tbody>
                <tr v-for="e in paged" :key="e.id" class="hover:bg-ink-50/60">
                  <td class="min-w-[12rem]">
                    <p class="font-medium break-words">{{ e.description }}</p>
                    <p v-if="e.note" class="text-xs text-ink-500 break-words">{{ e.note }}</p>
                  </td>
                  <td class="whitespace-nowrap">{{ shortDate(e.date, today) }}</td>
                  <td>{{ e.categoryLabel }}</td>
                  <td><template v-if="e.project">{{ e.project }}</template><span v-else class="text-ink-500">–</span></td>
                  <td class="num font-medium">{{ formatIDR(e.amount) }}</td>
                  <td class="!py-1 text-right"><RowMenu :items="rowActions(e)" :label="`Aksi untuk ${e.description}`" /></td>
                </tr>
              </tbody>
            </table>
          </div>

          <!-- Daftar (HP) -->
          <ul class="md:hidden divide-y divide-ink-200 px-4">
            <li v-for="e in paged" :key="e.id" class="py-3.5">
              <div class="flex items-start gap-3">
                <div class="min-w-0 flex-1">
                  <p class="text-sm font-semibold break-words">{{ e.description }}</p>
                  <p v-if="e.note" class="text-xs text-ink-500 break-words">{{ e.note }}</p>
                </div>
                <p class="shrink-0 text-sm font-semibold">{{ formatIDR(e.amount) }}</p>
              </div>
              <div class="mt-1 flex min-h-5 items-center justify-between gap-2">
                <p class="min-w-0 text-xs text-ink-600">{{ [shortDate(e.date, today), e.categoryLabel, e.project].filter(Boolean).join(' / ') }}</p>
                <RowMenu class="-my-2 -mr-2" :items="rowActions(e)" :label="`Aksi untuk ${e.description}`" />
              </div>
            </li>
          </ul>
          <AppPagination v-model:page="page" v-model:page-size="pageSize" :total-pages="totalPages" :total="total" :range-start="rangeStart" :range-end="rangeEnd" />
        </div>
      </div>

      <aside class="grid min-w-0 grid-cols-1 items-start gap-3 md:grid-cols-2 md:gap-4 xl:grid-cols-1">
        <section class="panel p-5" aria-label="Total pengeluaran">
          <p class="text-2xl font-semibold tracking-[-0.02em]">{{ formatIDR(grandTotal) }}</p>
          <p class="text-xs text-ink-500">{{ totalNote }}</p>
          <ul v-if="byCategory.length" class="mt-4 space-y-3.5">
            <li v-for="c in byCategory" :key="c.name">
              <div class="flex items-baseline justify-between gap-3 text-sm"><span class="min-w-0 break-words">{{ c.name }}</span><span class="shrink-0 font-medium">{{ formatIDR(c.amount) }}</span></div>
              <div class="mt-1.5 h-2 rounded-full bg-accent-500" :style="{ width: `${c.width}%` }"></div>
            </li>
          </ul>
        </section>

        <section class="panel p-5">
          <div class="flex items-baseline justify-between gap-3">
            <h2 class="panel-title">Upah belum dibayar</h2>
            <button v-if="unpaidWages.length" type="button" class="link-action" @click="openWage(unpaidWages.length === 1 ? unpaidWages[0].id : null)">Bayar</button>
          </div>
          <ul v-if="unpaidWages.length" class="mt-2">
            <li v-for="t in unpaidWages" :key="t.id">
              <button type="button" class="-mx-2 flex w-[calc(100%+1rem)] items-baseline justify-between gap-3 rounded-lg px-2 py-1.5 text-left text-sm hover:bg-ink-50" :aria-label="`Bayar upah ${t.name}`" @click="openWage(t.id)">
                <span class="min-w-0 text-ink-600">{{ t.name }}<span class="block text-xs text-ink-500">{{ t.projectCount }} proyek</span></span>
                <span class="shrink-0 font-medium">{{ formatIDR(t.amount) }}</span>
              </button>
            </li>
          </ul>
          <p v-else class="mt-2 text-sm text-ink-500">Semua upah sudah dibayar.</p>
        </section>
      </aside>
    </div>

    <AppModal v-if="showForm" :title="formTitle" :subtitle="formSubtitle" :size="isWageCreate() ? 'lg' : 'md'" @close="showForm = false">
      <form class="space-y-4 min-w-0" @submit.prevent="save">
        <div class="grid grid-cols-1 gap-4" :class="isWageCreate() ? 'sm:grid-cols-3' : 'sm:grid-cols-2'">
          <div class="date-field">
            <label class="label">Tanggal</label>
            <DateInput v-model="form.date" required />
          </div>
          <div class="min-w-0">
            <div class="flex items-baseline justify-between gap-2">
              <label class="label">Kategori</label>
              <button type="button" class="link-action" aria-label="Kelola kategori" @click="showCategories = true">Kelola</button>
            </div>
            <AppSelect v-model="form.category" :options="(categories || []).map((c) => ({ value: c.key, label: c.name }))" placeholder="Pilih kategori" search-placeholder="Cari kategori…" required aria-label="Kategori" @change="onExpenseCategoryChange" />
          </div>
          <div v-if="isTechnicianExpense()" class="min-w-0" :class="isWageCreate() ? '' : 'sm:col-span-2'">
            <div class="flex items-baseline justify-between gap-2">
              <label class="label">Teknisi</label>
              <button type="button" class="link-action" aria-label="Kelola teknisi" @click="openTechnicians">Kelola</button>
            </div>
            <AppSelect v-model="form.technicianId" :options="(technicians || []).map((t) => ({ value: String(t.id), label: t.name }))" placeholder="Pilih teknisi" search-placeholder="Cari teknisi…" required aria-label="Teknisi" @change="onExpenseTechnician" />
          </div>
        </div>

        <template v-if="isWageCreate()">
          <p v-if="!form.technicianId" class="note-box bg-ink-50 text-ink-600">Pilih teknisi untuk melihat proyeknya.</p>
          <p v-else-if="loadingTechnicianWork" class="note-box bg-ink-50 text-ink-600">Memuat proyek…</p>
          <p v-else-if="!wageProjects.length" class="note-box bg-ink-50 text-ink-600">Teknisi ini belum tercatat di pembagian upah proyek.</p>
          <div v-else>
            <div v-if="unpaidWageProjects.length > 1" class="mb-2 flex justify-end">
              <button type="button" class="link-action" @click="toggleAllUnpaidWages">{{ allUnpaidSelected ? 'Batal semua' : 'Pilih semua yang belum dibayar' }}</button>
            </div>
            <div class="divide-y divide-ink-200 sm:overflow-hidden sm:rounded-panel sm:border sm:border-ink-200">
              <div class="wage-row wage-row--head bg-ink-50 !py-2 text-xs text-ink-500">
                <span></span><span>Proyek</span><span class="text-right">Upah</span><span class="text-right">Dibayar</span><span>Status</span><span>Diambil</span>
              </div>
              <div v-for="p in wageProjects" :key="p.id" class="wage-row">
                <input :id="`wage-${p.id}`" type="checkbox" class="h-5 w-5 accent-accent-500" :checked="isWageSelected(p.id)" :disabled="p.unpaidAmount <= 0" @change="toggleWage(p)" />
                <label :for="`wage-${p.id}`" class="min-w-0" :class="p.unpaidAmount > 0 ? 'cursor-pointer' : ''">
                  <span class="block font-medium break-words">{{ p.name }}</span>
                  <span v-if="p.customerName" class="block text-xs text-ink-500">{{ p.customerName }}</span>
                  <span class="block text-xs text-ink-600 sm:hidden">Upah {{ formatIDR(p.wageAmount) }}, dibayar {{ formatIDR(p.paidAmount) }}</span>
                </label>
                <span class="hidden text-right whitespace-nowrap sm:block">{{ formatIDR(p.wageAmount) }}</span>
                <span class="hidden text-right whitespace-nowrap sm:block">{{ formatIDR(p.paidAmount) }}</span>
                <div class="flex flex-col items-end gap-1.5 sm:contents">
                  <span><span class="badge whitespace-nowrap" :class="technicianPayStatus(p).class">{{ technicianPayStatus(p).label }}</span></span>
                  <div v-if="isWageSelected(p.id)" class="w-32 sm:w-full">
                    <IdrInput :model-value="wagePayouts[p.id] || 0" input-class="w-full" :min="0" :aria-label="`Diambil dari ${p.name}`" @update:model-value="setWagePayout(p, $event)" />
                  </div>
                  <span v-else class="hidden text-ink-500 sm:block">–</span>
                </div>
              </div>
            </div>
          </div>
          <dl class="sum-box">
            <div class="sum-box__total !pt-0"><dt>Total diambil</dt><dd>{{ formatIDR(selectedWageTotal) }}</dd></div>
          </dl>
        </template>

        <template v-else-if="formKind === 'personal'">
          <p v-if="loadingPersonalDraw" class="note-box bg-ink-50 text-ink-600">Memuat upah pemilik…</p>
          <p v-else-if="!personalDraw?.technician" class="note-box bg-amber-100 text-amber-700">Teknisi bernama Pande belum ada. Tambahkan di daftar teknisi supaya total upah muncul di sini.</p>
          <template v-else>
            <dl class="sum-box">
              <div><dt>Total upah {{ personalDraw.technician.name }}, {{ personalDraw.projectCount }} proyek</dt><dd>{{ formatIDR(personalDraw.wageTotal) }}</dd></div>
              <div><dt>Sudah dipakai</dt><dd>- {{ formatIDR(personalDraw.personalSpent) }}</dd></div>
              <div class="sum-box__total"><dt>Sisa</dt><dd :class="personalRemaining < 0 ? 'text-red-600' : ''">{{ formatIDR(personalRemaining) }}</dd></div>
            </dl>
            <details v-if="personalDraw.projects.length" class="text-sm">
              <summary class="link-action w-fit cursor-pointer">Rincian upah per proyek</summary>
              <ul class="mt-2 divide-y divide-ink-200">
                <li v-for="p in personalDraw.projects" :key="p.id" class="flex justify-between gap-3 py-2"><span class="min-w-0 break-words">{{ p.name }}</span><span class="shrink-0 font-medium">{{ formatIDR(p.wageAmount) }}</span></li>
              </ul>
            </details>
          </template>
          <label class="block">
            <span class="label">Deskripsi</span>
            <input v-model="form.description" class="input" required :placeholder="descriptionPlaceholder" />
          </label>
          <div>
            <span class="label">Jumlah</span>
            <IdrInput v-model="form.amount" required input-class="w-full" />
          </div>
          <p v-if="personalShortfall > 0" class="note-box bg-amber-100 text-amber-700">Selisih {{ formatIDR(personalShortfall) }} dicatat sebagai penarikan modal.</p>
        </template>

        <template v-else>
          <p v-if="formKind === 'stock'" class="note-box bg-accent-100 text-accent-700">
            Beli barang ke toko sebaiknya dicatat di <NuxtLink to="/purchases" class="font-semibold underline underline-offset-2">Pembelian</NuxtLink> supaya stok ikut bertambah. Di sini hanya memotong kas.
          </p>
          <p v-else-if="formKind === 'asset'" class="note-box bg-accent-100 text-accent-700">
            Beli alat baru sebaiknya dicatat di <NuxtLink to="/machines" class="font-semibold underline underline-offset-2">Peralatan</NuxtLink> supaya masuk aset. Di sini hanya memotong kas.
          </p>
          <label class="block">
            <span class="label">{{ formKind === 'utility' ? 'Keterangan tagihan' : 'Deskripsi' }}</span>
            <input v-model="form.description" class="input" required :placeholder="descriptionPlaceholder" />
          </label>
          <div>
            <span class="label">Jumlah</span>
            <IdrInput v-model="form.amount" required input-class="w-full" />
          </div>
          <div v-if="showProjectField">
            <span class="label">Proyek terkait</span>
            <AppSelect v-model="form.relatedProductId" :options="[{ value: '', label: 'Tidak terkait proyek' }, ...(products || []).map((p) => ({ value: p.id, label: p.name, hint: p.customerName }))]" search-placeholder="Cari proyek…" aria-label="Proyek terkait" />
          </div>
          <div v-if="systemProjects?.length">
            <span class="label">Proyek sistem</span>
            <AppSelect v-model="form.systemProjectId" :options="[{ value: '', label: 'Tidak terkait proyek sistem' }, ...systemProjects.map((p) => ({ value: p.id, label: p.name, hint: p.customerName }))]" search-placeholder="Cari proyek sistem…" aria-label="Proyek sistem" />
          </div>
        </template>

        <p v-if="errorMsg" class="text-sm text-red-600">{{ errorMsg }}</p>
        <div class="flex flex-wrap items-center justify-end gap-2">
          <p v-if="isWageCreate()" class="w-full text-center text-sm text-ink-500 sm:mr-auto sm:w-auto">{{ selectedWageIds.length }} proyek dipilih</p>
          <button type="button" class="btn-secondary" @click="showForm = false">Batal</button>
          <button type="submit" class="btn-primary flex-1 sm:flex-none" :disabled="saving"><CheckIcon />{{ saving ? 'Menyimpan…' : 'Simpan' }}</button>
        </div>
      </form>
    </AppModal>

    <TechnicianManageModal v-if="showTechnicians" nested @close="closeTechnicians" @created="onTechnicianCreated" @changed="refreshTechnicians" />
    <ExpenseCategoryModal v-if="showCategories" nested @close="showCategories = false" @created="onCategoryCreated" @removed="onCategoryRemoved" />
  </div>
</template>

<style scoped>
.wage-row {
  @apply grid items-start gap-3 py-3 text-sm;
  grid-template-columns: 1.25rem minmax(0, 1fr) auto;
}
@media (max-width: 639px) {
  .wage-row--head {
    display: none;
  }
}
@media (min-width: 640px) {
  .wage-row {
    @apply items-center px-4;
    grid-template-columns: 1.25rem minmax(0, 1fr) 6rem 6rem 7.5rem 8.5rem;
  }
}
</style>
