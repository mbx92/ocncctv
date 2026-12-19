<script setup>
import {
  PlusIcon,
  PencilSquareIcon,
  TrashIcon,
  CheckIcon,
  XMarkIcon,
  MagnifyingGlassIcon
} from '@heroicons/vue/24/outline'
import { PRODUCT_STATUSES, productStatusLabel, productStatusClass, normalizeProductStatus } from '~/utils/productStatus.js'
import { JOB_TYPES, jobTypeLabel, jobTypeClass } from '~/utils/jobType.js'
import { PROJECT_PAYMENT_STATUSES, projectPaymentMeta } from '~/utils/projectPayment.js'

const isAdmin = computed(() => useState('authUser').value?.role === 'admin')
const isTechnician = computed(() => useState('authUser').value?.role === 'technician')
const { data: products, refresh } = await useFetch('/api/products', {
  immediate: !isTechnician.value
})

const statusLabel = productStatusLabel

const search = ref('')
const statusFilter = ref('')
const jobTypeFilter = ref('')
const paymentFilter = ref('')
const paymentOptions = [
  { value: '', label: 'Semua pembayaran' },
  { value: 'open', label: 'Belum lunas (semua)' },
  ...PROJECT_PAYMENT_STATUSES.map((s) => ({ value: s.value, label: s.label }))
]
function matchesPayment(p) {
  const st = p.payment?.status || 'none'
  if (!paymentFilter.value) return true
  if (paymentFilter.value === 'open') return st === 'unpaid' || st === 'overdue'
  return st === paymentFilter.value
}

function ymd(value) {
  const raw = String(value || '').slice(0, 10)
  return /^\d{4}-\d{2}-\d{2}$/.test(raw) ? raw : ''
}

function projectDate(p) {
  const status = normalizeProductStatus(p.status)
  const planned = ymd(p.plannedStartDate)
  const started = ymd(p.startedAt)
  const done = ymd(p.completedAt)
  if (status === 'done' && (done || started || planned)) {
    return { date: done || started || planned, kind: done ? 'Selesai' : started ? 'Mulai' : 'Rencana' }
  }
  if (status === 'pending' && (done || started || planned)) {
    return { date: done || started || planned, kind: done ? 'Selesai' : started ? 'Mulai' : 'Rencana' }
  }
  if (status === 'in_progress' && (started || planned)) {
    return { date: started || planned, kind: started ? 'Mulai' : 'Rencana' }
  }
  if (planned) return { date: planned, kind: 'Rencana' }
  if (started) return { date: started, kind: 'Mulai' }
  const created = ymd(p.createdAt)
  return { date: created, kind: created ? 'Dibuat' : '' }
}

const filteredProducts = computed(() => {
  const q = search.value.trim().toLowerCase()
  const list = (products.value || []).filter((p) => {
    if (statusFilter.value && p.status !== statusFilter.value) return false
    if (jobTypeFilter.value && p.jobType !== jobTypeFilter.value) return false
    if (!matchesPayment(p)) return false
    if (!q) return true
    return (
      p.name.toLowerCase().includes(q) ||
      (p.description || '').toLowerCase().includes(q) ||
      (p.customerName || '').toLowerCase().includes(q)
    )
  })
  return [...list].sort((a, b) => {
    const da = projectDate(a).date
    const db = projectDate(b).date
    if (da && db) {
      const byDate = db.localeCompare(da)
      if (byDate) return byDate
    } else if (da) return -1
    else if (db) return 1
    return a.name.localeCompare(b.name, 'id')
  })
})
const { page, pageSize, paged, total, totalPages, rangeStart, rangeEnd, reset } = usePagination(
  filteredProducts,
  10
)
watch([search, statusFilter, jobTypeFilter, paymentFilter], reset)

const pagedRows = computed(() =>
  (paged.value || []).map((p) => ({ ...p, schedule: projectDate(p) }))
)

const showForm = ref(false)
const form = ref({})
const errorMsg = ref('')
function openAdd() {
  form.value = { name: '', customerName: '', description: '', jobType: 'install' }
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
</script>

<template>
  <TechnicianProjectList v-if="isTechnician" />
  <div v-else class="space-y-4">
    <div class="flex items-center justify-between gap-2">
      <div>
        <h1 class="text-xl font-bold">Proyek</h1>
        <p class="text-xs text-ink-500">Proyek dari ERP masuk sebagai Pending. Sync lewat Pengaturan → Integrasi.</p>
      </div>
      <div class="flex items-center gap-2">
        <button v-if="isAdmin" class="btn-primary" @click="openAdd">
          <PlusIcon class="w-4 h-4" /><span class="hidden sm:inline">Tambah Proyek</span><span class="sm:hidden">Tambah</span>
        </button>
      </div>
    </div>

    <div class="flex flex-col sm:flex-row flex-wrap gap-2">
      <div class="relative w-full sm:flex-1 sm:min-w-[12rem] md:max-w-xs">
        <MagnifyingGlassIcon class="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-ink-400 pointer-events-none" />
        <input
          v-model="search"
          class="input pl-9 w-full"
          type="search"
          enterkeyhint="search"
          autocomplete="off"
          placeholder="Cari nama atau deskripsi…"
        />
      </div>
      <AppSelect v-model="statusFilter" class="w-full sm:w-40" :options="[{ value: '', label: 'Semua status' }, ...PRODUCT_STATUSES.map((s) => ({ value: s, label: statusLabel[s] }))]" />
      <AppSelect v-model="paymentFilter" class="w-full sm:w-48" :options="paymentOptions" aria-label="Filter pembayaran" />
      <AppSelect v-model="jobTypeFilter" class="w-full sm:w-44" :options="[{ value: '', label: 'Semua tipe' }, ...JOB_TYPES.map((t) => ({ value: t, label: jobTypeLabel[t] }))]" />
    </div>

    <!-- Tabel (desktop) -->
    <div class="panel hidden md:block">
      <div class="overflow-x-auto">
        <table class="table-std">
          <thead>
            <tr>
              <th>Proyek</th>
              <th>Tanggal</th>
              <th>Status</th>
              <th>Pembayaran</th>
              <th class="text-right">Pendapatan</th>
              <th class="text-right">Laba</th>
              <th></th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="p in pagedRows" :key="p.id">
              <td>
                <NuxtLink :to="`/projects/${p.id}`" class="font-medium text-ink-900 hover:text-accent-600">
                  {{ p.name }}
                </NuxtLink>
                <div v-if="p.customerName" class="text-xs text-ink-500">{{ p.customerName }}</div>
                <div v-if="p.description && p.description !== p.customerName" class="text-xs text-ink-400">
                  {{ p.description }}
                </div>
                <div v-if="p.erpProjectId" class="text-[10px] uppercase tracking-wide text-ink-400 mt-0.5">Dari ERP</div>
                <div v-if="p.jobType" class="mt-0.5">
                  <span class="badge" :class="jobTypeClass(p.jobType)">{{ jobTypeLabel[p.jobType] }}</span>
                </div>
              </td>
              <td class="whitespace-nowrap">
                <div class="font-mono text-xs">{{ p.schedule.date ? formatDate(p.schedule.date) : '—' }}</div>
                <div v-if="p.schedule.kind" class="text-[10px] uppercase tracking-wide text-ink-400">{{ p.schedule.kind }}</div>
              </td>
              <td><span class="badge" :class="productStatusClass(p.status)">{{ statusLabel[p.status] }}</span></td>
              <td class="whitespace-nowrap">
                <span class="badge" :class="projectPaymentMeta(p.payment?.status).badge">{{ projectPaymentMeta(p.payment?.status).label }}</span>
                <div v-if="p.payment?.due" class="text-xs font-mono text-ink-500 mt-0.5">sisa {{ formatIDR(p.payment.due) }}</div>
                <div v-if="p.payment?.dueDate && p.payment.status !== 'paid'" class="text-[11px]" :class="p.payment.status === 'overdue' ? 'text-red-600' : 'text-ink-400'">
                  tempo {{ formatDate(p.payment.dueDate) }}
                </div>
                <div v-else-if="p.payment?.paidAt" class="text-[11px] text-ink-400">{{ formatDate(p.payment.paidAt) }}</div>
              </td>
              <td class="num">
                <span v-if="p.hasScope">{{ formatIDR(p.revenue) }}</span>
                <span v-else class="text-ink-400 text-xs">belum ada data</span>
                <div v-if="p.downPaymentTotal" class="text-xs text-ink-400 font-normal">
                  DP {{ formatIDR(p.downPaymentTotal) }}
                </div>
              </td>
              <td class="num">
                <span v-if="p.hasScope" :class="(p.profit || 0) >= 0 ? '' : 'text-red-600'">{{ formatIDR(p.profit) }}</span>
                <span v-else class="text-ink-400 text-xs">—</span>
              </td>
              <td class="whitespace-nowrap text-right">
                <div class="btn-actions justify-end">
                  <NuxtLink :to="`/projects/${p.id}?tab=items`" class="btn-action">
                    <PencilSquareIcon class="w-3.5 h-3.5" />{{ isAdmin ? 'Item' : 'Lihat' }}
                  </NuxtLink>
                  <button v-if="isAdmin" class="btn-action-danger" @click="remove(p)">
                    <TrashIcon class="w-3.5 h-3.5" />Hapus
                  </button>
                </div>
              </td>
            </tr>
            <tr v-if="!total">
              <td colspan="7" class="text-center text-ink-500 py-6">
                {{ search || statusFilter || jobTypeFilter || paymentFilter ? 'Tidak ada proyek yang cocok.' : 'Belum ada proyek.' }}
              </td>
            </tr>
          </tbody>
        </table>
      </div>
      <AppPagination
        v-model:page="page"
        v-model:pageSize="pageSize"
        :total-pages="totalPages"
        :total="total"
        :range-start="rangeStart"
        :range-end="rangeEnd"
      />
    </div>

    <!-- Kartu (mobile) -->
    <div class="md:hidden space-y-2">
      <div v-for="p in pagedRows" :key="p.id" class="panel p-3 space-y-1">
        <div class="flex items-start justify-between gap-2">
          <NuxtLink :to="`/projects/${p.id}`" class="font-medium break-words hover:text-accent-600">{{ p.name }}</NuxtLink>
          <div class="flex flex-col items-end gap-1 shrink-0">
            <span class="badge" :class="productStatusClass(p.status)">{{ statusLabel[p.status] }}</span>
            <span class="badge" :class="projectPaymentMeta(p.payment?.status).badge">{{ projectPaymentMeta(p.payment?.status).label }}</span>
          </div>
        </div>
        <div v-if="p.customerName" class="text-xs text-ink-500">{{ p.customerName }}</div>
        <div v-if="p.payment?.due" class="text-xs" :class="p.payment.status === 'overdue' ? 'text-red-600' : 'text-ink-500'">
          Sisa tagihan <span class="font-mono">{{ formatIDR(p.payment.due) }}</span><template v-if="p.payment.dueDate"> · tempo {{ formatDate(p.payment.dueDate) }}</template>
        </div>
        <div v-if="p.jobType" class="text-xs">
          <span class="badge" :class="jobTypeClass(p.jobType)">{{ jobTypeLabel[p.jobType] }}</span>
        </div>
        <div v-if="p.schedule.date" class="text-xs text-ink-500">
          <span class="font-mono">{{ formatDate(p.schedule.date) }}</span>
          <span v-if="p.schedule.kind" class="text-ink-400"> · {{ p.schedule.kind }}</span>
        </div>
        <div class="text-sm font-mono">
          <span v-if="p.hasScope">Pendapatan {{ formatIDR(p.revenue) }} · Laba {{ formatIDR(p.profit) }}</span>
          <span v-else class="text-ink-400 text-xs">Belum ada data pendapatan</span>
          <span v-if="p.downPaymentTotal" class="text-xs text-ink-400"> · DP {{ formatIDR(p.downPaymentTotal) }}</span>
        </div>
        <div class="btn-actions pt-1">
          <NuxtLink :to="`/projects/${p.id}?tab=items`" class="btn-action">
            <PencilSquareIcon class="w-3.5 h-3.5" />{{ isAdmin ? 'Item' : 'Lihat' }}
          </NuxtLink>
          <button v-if="isAdmin" class="btn-action-danger" @click="remove(p)">
            <TrashIcon class="w-3.5 h-3.5" />Hapus
          </button>
        </div>
      </div>
      <p v-if="!total" class="panel p-6 text-center text-sm text-ink-500">
        {{ search || statusFilter || jobTypeFilter ? 'Tidak ada proyek yang cocok.' : 'Belum ada proyek.' }}
      </p>
      <div v-else class="panel">
        <AppPagination
          v-model:page="page"
          v-model:pageSize="pageSize"
          :total-pages="totalPages"
          :total="total"
          :range-start="rangeStart"
          :range-end="rangeEnd"
        />
      </div>
    </div>

    <AppModal v-if="showForm" title="Tambah Proyek" @close="showForm = false">
      <form class="space-y-3" @submit.prevent="save">
        <div>
          <label class="label">Nama</label>
          <input v-model="form.name" class="input" required placeholder="Pemasangan 4 kamera rumah…" />
        </div>
        <div>
          <label class="label">Pelanggan</label>
          <input v-model="form.customerName" class="input" placeholder="nama klien / toko" />
        </div>
        <JobTypePicker v-model="form.jobType" />
        <div>
          <label class="label">Deskripsi</label>
          <input v-model="form.description" class="input" placeholder="opsional" />
        </div>
        <p class="text-xs text-ink-500">Proyek baru berstatus Menunggu sampai diklik Mulai.</p>
        <p v-if="errorMsg" class="text-sm text-red-600">{{ errorMsg }}</p>
        <div class="flex justify-end gap-2 pt-2">
          <button type="button" class="btn-secondary" @click="showForm = false"><XMarkIcon class="w-4 h-4" />Batal</button>
          <button type="submit" class="btn-primary"><CheckIcon class="w-4 h-4" />Simpan</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
