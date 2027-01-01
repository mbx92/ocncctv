<script setup>
import { formatWhen } from '~/utils/coolifyMonitor.js'
import { plainText } from '~/utils/dateText.js'

const { data: logs } = await useFetch('/api/audit-logs')

const entityLabel = {
  device_access: 'Akses perangkat',
  device_handover: 'Serah terima akses',
  coolify: 'Server Coolify',
  auth: 'Login',
  material: 'Perlengkapan',
  machine: 'Peralatan',
  packaging: 'Produk',
  stock_count: 'Stok opname',
  product: 'Proyek',
  customer: 'Pelanggan',
  product_recipe: 'Recipe',
  product_file: 'File 3D',
  library_file: 'Galeri 3D',
  custom_order: 'RAB',
  custom_order_file: 'File RAB',
  service: 'Jasa',
  settings: 'Pengaturan',
  user: 'User',
  expense: 'Pengeluaran',
  sale: 'Penjualan',
  mcp_grant: 'Sambungan Claude'
}
const actionBadge = {
  create: 'bg-green-100 text-green-700',
  update: 'bg-accent-100 text-accent-700',
  delete: 'bg-amber-100 text-amber-700',
  login: 'bg-ink-50 text-ink-600',
  login_failed: 'bg-red-100 text-red-700',
  login_blocked: 'bg-red-100 text-red-700'
}
const actionLabel = {
  create: 'Tambah',
  update: 'Ubah',
  delete: 'Hapus',
  login: 'Login',
  login_failed: 'Login gagal',
  login_blocked: 'Diblokir'
}

const KINDS = [{ value: 'all', label: 'Semua' }, { value: 'data', label: 'Data' }, { value: 'login', label: 'Login' }]
const kind = ref('all')
const user = ref('')
const entityFilter = ref('')
const isLogin = (l) => String(l.action).startsWith('login')
const users = computed(() => [...new Set((logs.value || []).map((l) => l.username).filter(Boolean))].sort())
const entities = computed(() => [...new Set((logs.value || []).map((l) => l.entity))].map((e) => ({ value: e, label: entityLabel[e] || e })).sort((a, b) => a.label.localeCompare(b.label)))
const filteredLogs = computed(() =>
  (logs.value || []).filter(
    (l) =>
      (kind.value === 'all' || isLogin(l) === (kind.value === 'login')) &&
      (!user.value || l.username === user.value) &&
      (!entityFilter.value || l.entity === entityFilter.value)
  )
)
const { page, pageSize, paged, total, totalPages, rangeStart, rangeEnd, reset } = usePagination(
  filteredLogs,
  25
)
watch([entityFilter, kind, user], reset)

const failedLoginCount = computed(
  () => (logs.value || []).filter((l) => l.action === 'login_failed' || l.action === 'login_blocked').length
)
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <p v-if="failedLoginCount" class="note-box bg-red-100 text-red-700">{{ failedLoginCount }} percobaan login gagal dalam 200 aktivitas terakhir.</p>
    <div class="flex flex-wrap items-center justify-between gap-2">
      <div class="tab-bar" role="group" aria-label="Jenis aktivitas"><button v-for="k in KINDS" :key="k.value" type="button" class="tab" :class="kind === k.value ? 'tab--active' : ''" :aria-pressed="kind === k.value" @click="kind = k.value">{{ k.label }}</button></div>
      <div class="flex gap-2 max-sm:w-full">
        <AppSelect v-model="entityFilter" class="flex-1 sm:w-44" :options="[{ value: '', label: 'Semua bagian' }, ...entities]" search-placeholder="Cari bagian…" />
        <AppSelect v-model="user" class="flex-1 sm:w-40" :options="[{ value: '', label: 'Semua user' }, ...users.map((u) => ({ value: u, label: u }))]" search-placeholder="Cari user…" />
      </div>
    </div>
    <section class="panel overflow-hidden">
      <p v-if="!total" class="px-4 py-10 text-center text-sm text-ink-500">Tidak ada aktivitas yang cocok.</p>
      <template v-else>
        <ul class="divide-y divide-ink-200 px-4 md:hidden">
          <li v-for="l in paged" :key="l.id" class="flex items-start justify-between gap-3 py-3.5">
            <div class="min-w-0"><p class="text-sm font-medium break-words">{{ plainText(l.summary) }}</p><p class="mt-0.5 text-xs text-ink-500">{{ formatWhen(l.createdAt) }}, {{ l.username }}</p></div>
            <span class="badge shrink-0" :class="actionBadge[l.action]">{{ actionLabel[l.action] || l.action }}</span>
          </li>
        </ul>
        <table class="table-std table-roomy hidden md:table">
          <thead><tr><th>Kegiatan</th><th>Waktu</th><th>User</th><th>Aksi</th></tr></thead>
          <tbody>
            <tr v-for="l in paged" :key="l.id">
              <td><p class="break-words">{{ plainText(l.summary) }}</p><p class="text-xs text-ink-500">{{ entityLabel[l.entity] || l.entity }}</p></td>
              <td class="whitespace-nowrap">{{ formatWhen(l.createdAt) }}</td>
              <td>{{ l.username }}</td>
              <td><span class="badge whitespace-nowrap" :class="actionBadge[l.action]">{{ actionLabel[l.action] || l.action }}</span></td>
            </tr>
          </tbody>
        </table>
        <AppPagination v-model:page="page" v-model:page-size="pageSize" :total-pages="totalPages" :total="total" :range-start="rangeStart" :range-end="rangeEnd" />
      </template>
    </section>
  </div>
</template>
