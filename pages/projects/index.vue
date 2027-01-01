<script setup>
import { AdjustmentsHorizontalIcon, CheckIcon, FolderIcon, ListBulletIcon, MagnifyingGlassIcon, PlusIcon, TrashIcon } from '@heroicons/vue/24/outline'
import { productStatusLabel, productStatusClass, normalizeProductStatus } from '~/utils/productStatus.js'
import { JOB_TYPES, jobTypeLabel } from '~/utils/jobType.js'
import { PROJECT_PAYMENT_STATUSES } from '~/utils/projectPayment.js'
import { PROJECT_GROUPS, groupProjects, projectPaymentView, projectSchedule } from '~/utils/projectView.js'
import { shortDate } from '~/utils/dateText.js'

const isAdmin = computed(() => useState('authUser').value?.role === 'admin')
const isTechnician = computed(() => useState('authUser').value?.role === 'technician')
const { data: products, refresh } = await useFetch('/api/products', {
  immediate: !isTechnician.value
})
const today = todayStr()

const search = ref('')
const statusFilter = ref('')
const jobTypeFilter = ref('')
const paymentFilter = ref('')
const showFilters = ref(false)
const paymentOptions = [
  { value: '', label: 'Semua pembayaran' },
  { value: 'open', label: 'Belum lunas (semua)' },
  ...PROJECT_PAYMENT_STATUSES.map((s) => ({ value: s.value, label: s.label }))
]
const typeOptions = [{ value: '', label: 'Semua tipe' }, ...JOB_TYPES.map((t) => ({ value: t, label: jobTypeLabel[t] }))]

function matchesPayment(p) {
  const st = p.payment?.status || 'none'
  if (!paymentFilter.value) return true
  if (paymentFilter.value === 'open') return st === 'unpaid' || st === 'overdue'
  return st === paymentFilter.value
}

const rows = computed(() =>
  (products.value || []).map((p) => ({
    ...p,
    group: normalizeProductStatus(p.status),
    schedule: projectSchedule(p),
    pay: projectPaymentView(p, today)
  }))
)

// Cocok dengan semua filter selain tab status; dasar angka di tab.
const matching = computed(() => {
  const q = search.value.trim().toLowerCase()
  return rows.value.filter((p) => {
    if (jobTypeFilter.value && p.jobType !== jobTypeFilter.value) return false
    if (!matchesPayment(p)) return false
    return !q || [p.name, p.customerName, p.description].some((v) => String(v || '').toLowerCase().includes(q))
  })
})
const tabs = computed(() => [
  { id: '', label: 'Semua', count: matching.value.length },
  ...PROJECT_GROUPS.map((s) => ({ id: s, label: productStatusLabel[s], count: matching.value.filter((p) => p.group === s).length }))
])
const filtered = computed(() =>
  matching.value
    .filter((p) => !statusFilter.value || p.group === statusFilter.value)
    .sort((a, b) =>
      PROJECT_GROUPS.indexOf(a.group) - PROJECT_GROUPS.indexOf(b.group) ||
      String(b.schedule.date).localeCompare(String(a.schedule.date)) ||
      a.name.localeCompare(b.name, 'id'))
)
const { page, pageSize, paged, total, totalPages, rangeStart, rangeEnd, reset } = usePagination(filtered, 10)
watch([search, statusFilter, jobTypeFilter, paymentFilter], reset)
const groups = computed(() => groupProjects(paged.value, filtered.value))

const hasFilter = computed(() => !!(search.value || statusFilter.value || jobTypeFilter.value || paymentFilter.value))
const subtitle = computed(() => {
  const running = rows.value.filter((p) => p.group === 'in_progress').length
  return `${rows.value.length} proyek CCTV dan jaringan, ${running} sedang dikerjakan`
})
function rowActions(p) {
  return [
    { label: isAdmin.value ? 'Atur item' : 'Lihat item', icon: ListBulletIcon, to: `/projects/${p.id}?tab=items` },
    isAdmin.value && { label: 'Hapus proyek', icon: TrashIcon, danger: true, onClick: () => remove(p) }
  ]
}

const showForm = ref(false)
const form = ref({})
const errorMsg = ref('')
function openAdd() {
  form.value = { name: '', customerId: null, customerName: '', description: '', jobType: 'install' }
  errorMsg.value = ''
  showForm.value = true
}
async function save() {
  errorMsg.value = ''
  try {
    const p = await $fetch('/api/products', { method: 'POST', body: form.value })
    showForm.value = false
    await navigateTo(`/projects/${p.id}`)
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal menyimpan'
  }
}
async function remove(p) {
  if (!(await useConfirm().confirm(`Hapus proyek "${p.name}"?`))) return
  try {
    await $fetch(`/api/products/${p.id}`, { method: 'DELETE' })
    await refresh()
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus')
  }
}

useOpenFromQuery(() => openAdd())

function clearFilters() {
  search.value = statusFilter.value = jobTypeFilter.value = paymentFilter.value = ''
}
</script>

<template>
  <TechnicianProjectList v-if="isTechnician" />
  <div v-else class="space-y-3 md:space-y-4">
    <div class="flex items-start justify-between gap-3">
      <div class="min-w-0">
        <h1 class="page-title">Proyek</h1>
        <p class="hidden sm:block mt-0.5 text-sm text-ink-500">{{ subtitle }}</p>
      </div>
      <button v-if="isAdmin" class="btn-primary shrink-0" @click="openAdd">
        <PlusIcon />Tambah<span class="hidden sm:inline -ml-1">proyek</span>
      </button>
    </div>

    <div class="flex flex-col gap-2 xl:flex-row xl:items-center xl:justify-between">
      <div class="tab-bar order-last xl:order-first" role="group" aria-label="Status proyek">
        <button v-for="t in tabs" :key="t.id" type="button" class="tab" :class="statusFilter === t.id ? 'tab--active' : ''" :aria-pressed="statusFilter === t.id" @click="statusFilter = t.id">
          {{ t.label }}<span class="text-xs font-medium" :class="statusFilter === t.id ? 'text-accent-500' : 'text-ink-500'">{{ t.count }}</span>
        </button>
      </div>
      <div class="flex flex-wrap gap-2 md:flex-nowrap">
        <div class="relative flex-1 min-w-0 md:order-last xl:w-56 xl:flex-none">
          <MagnifyingGlassIcon class="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-ink-400 pointer-events-none" />
          <input v-model="search" class="input pl-9" type="search" enterkeyhint="search" autocomplete="off" placeholder="Nama atau pelanggan" aria-label="Cari proyek" />
        </div>
        <button type="button" class="btn-secondary !px-2.5 md:hidden" aria-label="Filter" :aria-expanded="showFilters" :class="jobTypeFilter || paymentFilter ? '!border-accent-500 !text-accent-500' : ''" @click="showFilters = !showFilters"><AdjustmentsHorizontalIcon /></button>
        <AppSelect v-model="paymentFilter" class="w-full md:!block md:w-48" :class="showFilters ? '' : 'hidden'" :options="paymentOptions" aria-label="Filter pembayaran" />
        <AppSelect v-model="jobTypeFilter" class="w-full md:!block md:w-36" :class="showFilters ? '' : 'hidden'" :options="typeOptions" aria-label="Filter tipe" />
      </div>
    </div>

    <EmptyState v-if="!total" :icon="FolderIcon" :filtered="hasFilter" title="Belum ada proyek" none="Tidak ada proyek yang cocok" text="Proyek dibuat otomatis saat RAB deal. Untuk pekerjaan tanpa RAB, tambah sendiri." action="Tambah proyek" @action="openAdd" @reset="clearFilters" />

    <template v-else>
      <!-- Tabel (desktop) -->
      <div class="panel hidden md:block overflow-hidden">
        <div class="overflow-x-auto">
          <table class="table-std table-roomy">
            <thead>
              <tr>
                <th>Proyek</th>
                <th>Jadwal</th>
                <th>Teknisi</th>
                <th>Pembayaran</th>
                <th class="text-right">Pendapatan</th>
                <th class="text-right">Laba</th>
                <th><span class="sr-only">Aksi</span></th>
              </tr>
            </thead>
            <tbody v-for="g in groups" :key="g.status">
              <tr class="bg-ink-50">
                <td colspan="7" class="!py-2.5">
                  <span class="badge mr-2" :class="productStatusClass(g.status)">{{ productStatusLabel[g.status] }}</span>
                  <span class="text-xs text-ink-500">{{ g.text }}</span>
                </td>
              </tr>
              <tr v-for="p in g.rows" :key="p.id" class="hover:bg-ink-50/60">
                <td class="min-w-[11rem]">
                  <NuxtLink :to="`/projects/${p.id}`" class="font-semibold text-ink-900 hover:text-accent-600">{{ p.name }}</NuxtLink>
                  <div v-if="p.customerName" class="text-xs text-ink-500">{{ p.customerName }}</div>
                </td>
                <td class="whitespace-nowrap">
                  <template v-if="p.schedule.date">{{ shortDate(p.schedule.date, today) }}<div class="text-xs text-ink-500">{{ p.schedule.kind }}</div></template>
                  <span v-else class="text-ink-500">Belum ada</span>
                </td>
                <td>
                  <span v-if="p.technicians?.length" class="flex gap-1"><AppAvatar v-for="t in p.technicians" :key="t" :name="t" /></span>
                  <span v-else class="text-ink-500 whitespace-nowrap">Belum ada</span>
                </td>
                <td>
                  <div class="flex items-center gap-3 whitespace-nowrap">
                    <ProgressRing :percent="p.pay.percent" :size="36" :stroke="6" :label="`${p.pay.percent}% terbayar`" />
                    <div><span :class="p.pay.bad ? 'text-red-600' : ''">{{ p.pay.title }}</span><div class="text-xs text-ink-500">{{ p.pay.note }}</div></div>
                  </div>
                </td>
                <td class="num">
                  <span v-if="p.hasScope" class="font-medium">{{ formatIDR(p.revenue) }}</span>
                  <span v-else class="text-ink-500">Belum ada data</span>
                </td>
                <td class="num">
                  <span v-if="p.hasScope" class="font-medium" :class="(p.profit || 0) >= 0 ? 'text-green-600' : 'text-red-600'">{{ formatIDR(p.profit) }}</span>
                  <span v-else class="text-ink-400">–</span>
                </td>
                <td class="!py-1 text-right"><RowMenu :items="rowActions(p)" :label="`Aksi untuk ${p.name}`" /></td>
              </tr>
            </tbody>
          </table>
        </div>
        <AppPagination v-model:page="page" v-model:page-size="pageSize" :total-pages="totalPages" :total="total" :range-start="rangeStart" :range-end="rangeEnd" />
      </div>

      <!-- Kartu (HP) -->
      <div class="md:hidden space-y-2">
        <div v-for="p in paged" :key="p.id" class="panel relative p-4">
          <div class="flex items-center gap-3">
            <ProgressRing :percent="p.pay.percent" :size="48" :stroke="8" :label="`${p.pay.percent}% terbayar`" />
            <div class="min-w-0 flex-1">
              <NuxtLink :to="`/projects/${p.id}`" class="block font-semibold break-words after:absolute after:inset-0">{{ p.name }}</NuxtLink>
              <p v-if="p.customerName" class="text-xs text-ink-500 truncate">{{ p.customerName }}</p>
            </div>
            <span class="badge shrink-0" :class="productStatusClass(p.status)">{{ productStatusLabel[p.group] }}</span>
            <RowMenu class="relative -mx-2" :items="rowActions(p)" :label="`Aksi untuk ${p.name}`" />
          </div>
          <div class="mt-2.5 flex items-end justify-between gap-3">
            <div class="min-w-0">
              <p class="text-sm font-medium" :class="p.pay.bad ? 'text-red-600' : ''">{{ p.pay.title }}</p>
              <p class="text-xs text-ink-500">{{ p.pay.note }}</p>
            </div>
            <div class="flex shrink-0 items-center gap-1.5 text-xs text-ink-600">
              <span v-if="p.schedule.date" class="mr-0.5">{{ p.schedule.kind }} {{ shortDate(p.schedule.date, today) }}</span>
              <AppAvatar v-for="t in (p.technicians || []).slice(0, 3)" :key="t" :name="t" />
            </div>
          </div>
        </div>
        <div class="panel"><AppPagination class="!border-t-0" v-model:page="page" v-model:page-size="pageSize" :total-pages="totalPages" :total="total" :range-start="rangeStart" :range-end="rangeEnd" /></div>
      </div>
    </template>

    <AppModal v-if="showForm" title="Tambah proyek" @close="showForm = false">
      <form class="space-y-3" @submit.prevent="save">
        <div>
          <label class="label">Nama</label>
          <input v-model="form.name" class="input" required placeholder="Pasang 4 kamera rumah" />
        </div>
        <div>
          <span class="label">Pelanggan</span>
          <CustomerPicker v-model:name="form.customerName" v-model:id="form.customerId" />
        </div>
        <JobTypePicker v-model="form.jobType" />
        <div>
          <label class="label">Deskripsi</label>
          <input v-model="form.description" class="input" placeholder="Opsional" />
        </div>
        <p class="text-xs text-ink-500">Status awalnya Menunggu, sampai Anda menekan Mulai.</p>
        <p v-if="errorMsg" class="note-box bg-red-100 text-red-600" role="alert">{{ errorMsg }}</p>
        <div class="flex justify-end gap-2 pt-2">
          <button type="button" class="btn-secondary" @click="showForm = false">Batal</button>
          <button type="submit" class="btn-primary"><CheckIcon class="w-4 h-4" />Simpan</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
