<script setup>
import { AdjustmentsHorizontalIcon, CheckIcon, DocumentTextIcon, FolderIcon, MagnifyingGlassIcon, PlusIcon, TrashIcon, XMarkIcon } from '@heroicons/vue/24/outline'
import { RAB_STATUSES, rabStatusLabel, rabStatusBadge } from '~/utils/rab.js'
import { JOB_TYPES, jobTypeLabel } from '~/utils/jobType.js'
import { RAB_FOLLOW_UP_DAYS, rabAge, rabSummary } from '~/utils/rabView.js'
import { daysBetween, shortDate, ymd } from '~/utils/dateText.js'

const route = useRoute()
const { data: orders, refresh } = await useFetch('/api/custom-orders')
const today = todayStr()

const search = ref('')
const status = ref(RAB_STATUSES.includes(route.query.status) ? route.query.status : '')
const jobType = ref('')
const period = ref('')
const dateFrom = ref('')
const dateTo = ref('')
const showFilters = ref(false)
const typeOptions = [{ value: '', label: 'Semua tipe' }, ...JOB_TYPES.map((t) => ({ value: t, label: jobTypeLabel[t] }))]
const periodOptions = [
  { value: '', label: 'Semua tanggal' },
  { value: 'month', label: 'Bulan ini' },
  { value: '30', label: '30 hari terakhir' },
  { value: 'year', label: 'Tahun ini' },
  { value: 'range', label: 'Pilih tanggal…' }
]
function inPeriod(row) {
  const date = ymd(row.date)
  if (period.value === 'month') return date.slice(0, 7) === today.slice(0, 7)
  if (period.value === 'year') return date.slice(0, 4) === today.slice(0, 4)
  if (period.value === '30') return daysBetween(date, today) >= 0 && daysBetween(date, today) < 30
  if (period.value === 'range') return (!dateFrom.value || date >= dateFrom.value) && (!dateTo.value || date <= dateTo.value)
  return true
}

const matching = computed(() => {
  const q = search.value.trim().toLowerCase()
  return (orders.value || []).filter((row) =>
    (!jobType.value || row.jobType === jobType.value) &&
    inPeriod(row) &&
    (!q || `${row.title} ${row.customerName}`.toLowerCase().includes(q)))
})
const tabs = computed(() => [
  { id: '', label: 'Semua', count: matching.value.length },
  ...RAB_STATUSES.map((s) => ({ id: s, label: rabStatusLabel[s], count: matching.value.filter((r) => r.status === s).length }))
])
const filtered = computed(() =>
  matching.value.filter((r) => !status.value || r.status === status.value).map((r) => ({ ...r, age: rabAge(r, today) }))
)
const { page, pageSize, paged, total, totalPages, rangeStart, rangeEnd, reset } = usePagination(filtered, 10)
watch([search, status, jobType, period, dateFrom, dateTo], reset)

const hasFilter = computed(() => !!(search.value || status.value || jobType.value || period.value))
const emptyText = computed(() => (hasFilter.value ? 'Tidak ada RAB yang cocok.' : 'Belum ada RAB.'))

const cards = computed(() => {
  const s = rabSummary(orders.value, today)
  return [
    { label: 'Menunggu jawaban', value: formatIDR(s.waiting.amount), note: `${s.waiting.count} penawaran dikirim` },
    { label: 'Deal bulan ini', value: formatIDR(s.dealMonth.amount), note: `${s.dealMonth.count} penawaran`, tone: s.dealMonth.count ? 'text-green-600' : '' },
    { label: 'Tingkat deal', value: s.rate.percent == null ? '–' : `${s.rate.percent}%`, note: s.rate.answered ? `${s.rate.deal} dari ${s.rate.answered} yang dijawab` : 'belum ada jawaban' },
    { label: 'Belum dibalas', value: `${s.stale} penawaran`, note: s.stale ? `${RAB_FOLLOW_UP_DAYS} hari atau lebih` : 'tidak ada yang terlambat', tone: s.stale ? 'text-red-600' : '' }
  ]
})
function rowActions(row) {
  return [
    { label: 'Versi pelanggan', icon: DocumentTextIcon, to: `/rab/${row.id}/quote` },
    row.projectId ? { label: 'Buka proyek', icon: FolderIcon, to: `/projects/${row.projectId}` } : { label: 'Hapus RAB', icon: TrashIcon, danger: true, onClick: () => remove(row) }
  ]
}

const showForm = ref(false)
const form = ref({})
const errorMsg = ref('')
const saving = ref(false)

function openAdd() {
  form.value = {
    date: todayStr(),
    customerName: '',
    title: '',
    notes: '',
    jobType: 'install'
  }
  errorMsg.value = ''
  showForm.value = true
}

async function save() {
  errorMsg.value = ''
  saving.value = true
  try {
    const created = await $fetch('/api/custom-orders', { method: 'POST', body: form.value })
    showForm.value = false
    await navigateTo(`/rab/${created.id}`)
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal menyimpan'
  } finally {
    saving.value = false
  }
}

async function remove(row) {
  if (row.projectId) {
    useToast().error('RAB yang sudah Deal tidak bisa dihapus')
    return
  }
  if (!(await useConfirm().confirm(`Hapus RAB "${row.title}" milik ${row.customerName}?`, { title: 'Hapus RAB' }))) return
  try {
    await $fetch(`/api/custom-orders/${row.id}`, { method: 'DELETE' })
    await refresh()
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus')
  }
}

useOpenFromQuery(() => openAdd())
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <div class="flex items-start justify-between gap-3">
      <div class="min-w-0">
        <h1 class="page-title">RAB & Penawaran</h1>
        <p class="mt-0.5 text-sm text-ink-500">Belum deal berarti belum jadi proyek. Kas dan stok tidak bergerak.</p>
      </div>
      <button class="btn-primary shrink-0" @click="openAdd"><PlusIcon />Buat<span class="hidden sm:inline -ml-1">RAB</span></button>
    </div>

    <dl class="grid grid-cols-2 gap-2 sm:gap-3 lg:grid-cols-4 lg:gap-0 lg:rounded-card lg:bg-white lg:p-2">
      <div v-for="c in cards" :key="c.label" class="rounded-card bg-white p-4 min-w-0">
        <dt class="text-xs sm:text-sm text-ink-500">{{ c.label }}</dt>
        <dd class="mt-1">
          <span class="block text-base sm:text-xl font-semibold tracking-[-0.015em]">{{ c.value }}</span>
          <span class="block mt-0.5 text-xs" :class="c.tone || 'text-ink-500'">{{ c.note }}</span>
        </dd>
      </div>
    </dl>

    <div class="flex flex-col gap-2 xl:flex-row xl:items-center xl:justify-between">
      <div class="tab-bar order-last xl:order-first" role="group" aria-label="Status RAB">
        <button v-for="t in tabs" :key="t.id" type="button" class="tab" :class="status === t.id ? 'tab--active' : ''" :aria-pressed="status === t.id" @click="status = t.id">
          {{ t.label }}<span class="text-xs font-medium" :class="status === t.id ? 'text-accent-500' : 'text-ink-500'">{{ t.count }}</span>
        </button>
      </div>
      <div class="flex flex-wrap gap-2 md:flex-nowrap">
        <div class="relative flex-1 min-w-0 md:order-last xl:w-56 xl:flex-none">
          <MagnifyingGlassIcon class="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-ink-400 pointer-events-none" />
          <input v-model="search" class="input pl-9" type="search" enterkeyhint="search" autocomplete="off" placeholder="Judul atau pelanggan" aria-label="Cari RAB" />
        </div>
        <button type="button" class="btn-secondary !px-2.5 md:hidden" aria-label="Filter" :aria-expanded="showFilters" :class="jobType || period ? '!border-accent-500 !text-accent-500' : ''" @click="showFilters = !showFilters"><AdjustmentsHorizontalIcon /></button>
        <AppSelect v-model="jobType" class="w-full md:!block md:w-36" :class="showFilters ? '' : 'hidden'" :options="typeOptions" aria-label="Filter tipe" />
        <AppSelect v-model="period" class="w-full md:!block md:w-44" :class="showFilters ? '' : 'hidden'" :options="periodOptions" aria-label="Filter tanggal" />
      </div>
    </div>
    <div v-if="period === 'range'" class="grid grid-cols-2 gap-2 max-w-sm xl:ml-auto">
      <div class="date-field"><label class="label">Dari</label><DateInput v-model="dateFrom" /></div>
      <div class="date-field"><label class="label">Sampai</label><DateInput v-model="dateTo" /></div>
    </div>

    <p v-if="!total" class="panel px-4 py-10 text-center text-sm text-ink-500">{{ emptyText }}</p>

    <template v-else>
      <div class="md:hidden space-y-2">
        <div v-for="row in paged" :key="row.id" class="panel relative p-4">
          <div class="flex items-start gap-2">
            <div class="min-w-0 flex-1">
              <NuxtLink :to="`/rab/${row.id}`" class="block font-semibold break-words after:absolute after:inset-0">{{ row.title }}</NuxtLink>
              <p class="text-xs text-ink-500 truncate">{{ row.customerName }}</p>
            </div>
            <span class="badge shrink-0 mt-1.5" :class="rabStatusBadge[row.status]">{{ rabStatusLabel[row.status] }}</span>
            <RowMenu class="relative -mr-2" :items="rowActions(row)" :label="`Aksi untuk ${row.title}`" />
          </div>
          <dl class="mt-2 space-y-1.5 text-sm">
            <div class="flex justify-between gap-3">
              <dt class="text-xs leading-5 text-ink-500">Tanggal</dt>
              <dd class="text-right">{{ shortDate(row.date, today) }}<span class="block text-xs" :class="row.age.bad ? 'text-red-600' : 'text-ink-500'">{{ row.age.text }}</span></dd>
            </div>
            <div class="flex justify-between gap-3">
              <dt class="text-xs leading-5 text-ink-500">Harga jual</dt>
              <dd class="font-medium">{{ formatIDR(row.totalSale) }}</dd>
            </div>
          </dl>
        </div>
        <div class="panel"><AppPagination class="!border-t-0" v-model:page="page" v-model:page-size="pageSize" :total-pages="totalPages" :total="total" :range-start="rangeStart" :range-end="rangeEnd" /></div>
      </div>

      <div class="panel hidden md:block overflow-hidden">
        <div class="overflow-x-auto">
          <table class="table-std table-roomy">
            <thead>
              <tr>
                <th>Judul</th>
                <th>Tanggal</th>
                <th>Tipe</th>
                <th>Status</th>
                <th class="text-right">Harga jual</th>
                <th><span class="sr-only">Aksi</span></th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="row in paged" :key="row.id" class="hover:bg-ink-50/60">
                <td>
                  <NuxtLink :to="`/rab/${row.id}`" class="font-semibold hover:text-accent-600">{{ row.title }}</NuxtLink>
                  <div class="text-xs text-ink-500">{{ row.customerName }}</div>
                </td>
                <td class="whitespace-nowrap">{{ shortDate(row.date, today) }}<div class="text-xs" :class="row.age.bad ? 'text-red-600' : 'text-ink-500'">{{ row.age.text }}</div></td>
                <td class="whitespace-nowrap">{{ jobTypeLabel[row.jobType] || '–' }}</td>
                <td><span class="badge" :class="rabStatusBadge[row.status]">{{ rabStatusLabel[row.status] }}</span></td>
                <td class="num font-medium">{{ formatIDR(row.totalSale) }}</td>
                <td class="!py-1.5">
                  <div class="flex items-center justify-end gap-1">
                    <NuxtLink :to="`/rab/${row.id}`" class="btn-secondary !h-9 !min-h-9">Buka</NuxtLink>
                    <RowMenu :items="rowActions(row)" :label="`Aksi untuk ${row.title}`" />
                  </div>
                </td>
              </tr>
            </tbody>
          </table>
        </div>
        <AppPagination v-model:page="page" v-model:page-size="pageSize" :total-pages="totalPages" :total="total" :range-start="rangeStart" :range-end="rangeEnd" />
      </div>
    </template>

    <AppModal v-if="showForm" title="RAB baru" @close="showForm = false">
      <form class="space-y-3" @submit.prevent="save">
        <div class="date-field">
          <label class="label">Tanggal</label>
          <DateInput v-model="form.date" required />
        </div>
        <div>
          <label class="label">Nama pelanggan</label>
          <input v-model="form.customerName" class="input" required placeholder="nama / toko" />
        </div>
        <div>
          <label class="label">Judul pekerjaan</label>
          <input v-model="form.title" class="input" required placeholder="mis. pasang CCTV 8 channel gudang" />
        </div>
        <JobTypePicker v-model="form.jobType" />
        <div>
          <label class="label">Catatan</label>
          <input v-model="form.notes" class="input" placeholder="opsional" />
        </div>
        <p class="text-xs text-ink-500">Setelah simpan, isi barang katalog dan jasa di halaman detail.</p>
        <p v-if="errorMsg" class="text-sm text-red-600">{{ errorMsg }}</p>
        <div class="flex justify-end gap-2 pt-2">
          <button type="button" class="btn-secondary" @click="showForm = false"><XMarkIcon class="w-4 h-4" />Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving">
            <CheckIcon class="w-4 h-4" />{{ saving ? 'Menyimpan…' : 'Simpan & isi item' }}
          </button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
