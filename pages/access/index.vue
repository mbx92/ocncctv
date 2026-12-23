<script setup>
import { KeyIcon, MagnifyingGlassIcon, PlusIcon } from '@heroicons/vue/24/outline'
import { handoverStatusClass, handoverStatusLabel } from '~/utils/deviceAccess.js'

const { data: rows, refresh } = await useFetch('/api/device-access')
const { data: projects } = await useFetch('/api/products', { lazy: true, default: () => [] })
const today = todayStr()
const list = computed(() => rows.value || [])
const search = ref('')
const status = ref('all')
const order = { pending: 0, waiting: 1, accepted: 2, none: 3 }
const day = (v) => (v ? todayStr(new Date(v)) : '')
const dateOf = (r) => (r.status === 'accepted' ? day(r.latest?.signedAt) : String(r.completedAt || ''))
const matched = computed(() => {
  const q = search.value.trim().toLowerCase()
  return list.value
    .filter((r) => !q || `${r.name} ${r.customerName} ${r.search}`.toLowerCase().includes(q))
    .sort((a, b) => order[a.status] - order[b.status] || Number(b.projectStatus === 'done') - Number(a.projectStatus === 'done') || dateOf(b).localeCompare(dateOf(a)))
})
const count = (s) => matched.value.filter((r) => r.status === s).length
const tabs = computed(() => [
  { id: 'all', label: 'Semua', count: matched.value.length },
  ...['pending', 'waiting', 'accepted'].map((id) => ({ id, label: handoverStatusLabel[id], count: count(id) }))
])
const filtered = computed(() => matched.value.filter((r) => status.value === 'all' || r.status === status.value))
const { page, pageSize, totalPages, total, rangeStart, rangeEnd, paged } = usePagination(filtered)
watch([search, status], () => { page.value = 1 })

const late = computed(() => list.value.filter((r) => r.status === 'pending' && r.projectStatus === 'done'))
const who = (r) => r.customerName || r.name
const lateText = computed(() => {
  const names = [...new Set(late.value.map(who))]
  if (!names.length) return 'Semua proyek selesai sudah punya bukti terima.'
  return `${names.length > 2 ? `${names.slice(0, 2).join(', ')}, dan ${names.length - 2} lainnya` : names.join(' dan ')} belum punya bukti terima.`
})
const accessTotal = computed(() => list.value.reduce((s, r) => s + r.accessCount, 0))
const customers = computed(() => new Set(list.value.map((r) => who(r).toLowerCase())).size)
const weak = computed(() => list.value.reduce((s, r) => s + r.weakCount, 0))
const totals = computed(() => [
  { label: 'Menunggu', value: list.value.filter((r) => r.status === 'waiting').length },
  { label: 'Diterima', value: list.value.filter((r) => r.status === 'accepted').length },
  { label: 'Password bawaan', value: weak.value, warn: weak.value > 0 }
])
function note(r) {
  if (r.status === 'accepted') return `${r.latest?.signerName}, ${shortDate(day(r.latest?.signedAt), today)}`
  if (r.status === 'waiting') return `Dibuat ${shortDate(day(r.open?.sentAt), today)}`
  if (r.status === 'none') return 'Semua khusus OCN'
  if (r.reason === 'locked') return 'Tautan terkunci'
  if (r.reason === 'expired') return 'Tautan kedaluwarsa'
  if (r.reason === 'changed') return 'Akses berubah'
  return r.completedAt ? `Selesai ${shortDate(r.completedAt, today)}` : 'Proyek belum selesai'
}
const again = (r) => (r.latest?.resendCount ? `${r.latest.resendCount} kali` : '-')
const action = (r) => ({ pending: 'Serahkan', waiting: 'Kirim ulang' })[r.status] || 'Buka'
const link = (r) => ({ path: `/projects/${r.id}`, query: { tab: 'access', ...(r.status === 'pending' ? { aksi: 'serahkan' } : r.status === 'waiting' ? { aksi: 'kirim' } : {}) } })
const adding = ref(false)
const projectOptions = computed(() => projects.value.map((p) => ({ value: String(p.id), label: [p.name, p.customerName].filter(Boolean).join(', ') })))
async function saved(id) {
  adding.value = false
  await refresh()
  await navigateTo({ path: `/projects/${id}`, query: { tab: 'access' } })
}
function clearFilters() {
  search.value = ''
  status.value = 'all'
}
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <div class="flex items-start justify-between gap-3">
      <div><h1 class="page-title">Akses Perangkat</h1><p class="text-sm text-ink-500">{{ accessTotal }} akses di {{ customers }} pelanggan</p></div>
      <button type="button" class="btn-primary shrink-0" @click="adding = true"><PlusIcon /><span class="sm:hidden">Tambah</span><span class="hidden sm:inline">Tambah akses</span></button>
    </div>

    <section v-if="list.length" class="panel-dark flex flex-col gap-4 p-5 md:flex-row md:items-center md:justify-between md:p-6">
      <div><p class="text-sm text-ink-300">Selesai, akses belum diserahkan</p><p class="mt-1 text-2xl font-semibold tracking-[-0.02em]">{{ late.length }} proyek</p><p class="mt-1 text-sm text-ink-300">{{ lateText }}</p></div>
      <dl class="grid grid-cols-3 gap-6 md:gap-10"><div v-for="t in totals" :key="t.label"><dt class="text-xs text-ink-300">{{ t.label }}</dt><dd class="mt-1 text-2xl font-semibold" :class="t.warn ? 'text-amber-300' : ''">{{ t.value }}</dd></div></dl>
    </section>

    <div v-if="list.length" class="flex flex-col-reverse gap-2 md:flex-row md:items-center md:justify-between">
      <div class="tab-bar" role="group" aria-label="Status serah terima">
        <button v-for="t in tabs" :key="t.id" type="button" class="tab" :class="status === t.id ? 'tab--active' : ''" :aria-pressed="status === t.id" @click="status = t.id">{{ t.label }}<span class="text-xs font-medium" :class="status === t.id ? 'text-accent-500' : 'text-ink-500'">{{ t.count }}</span></button>
      </div>
      <div class="relative md:w-72"><MagnifyingGlassIcon class="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-ink-500" /><input v-model="search" type="search" class="input pl-9" placeholder="Pelanggan, IP, nomor seri" aria-label="Cari akses" /></div>
    </div>

    <EmptyState v-if="!filtered.length" class="panel" :icon="KeyIcon" title="Belum ada akses perangkat" text="Catat password NVR, kamera, dan WiFi per proyek, lalu serahkan ke pelanggan dengan bukti terima." action="Tambah akses" :filtered="list.length > 0" none="Tidak ada akses yang cocok" @action="adding = true" @reset="clearFilters" />
    <div v-else class="panel overflow-hidden">
      <table class="table-std table-roomy hidden md:table">
        <thead><tr><th class="w-2/5">Pelanggan</th><th>Akses</th><th>Serah terima</th><th>Diminta ulang</th><th><span class="sr-only">Aksi</span></th></tr></thead>
        <tbody>
          <tr v-for="r in paged" :key="r.id">
            <td><NuxtLink :to="{ path: `/projects/${r.id}`, query: { tab: 'access' } }" class="font-semibold hover:text-accent-600">{{ who(r) }}</NuxtLink><p v-if="r.customerName" class="text-xs text-ink-500">{{ r.name }}</p></td>
            <td class="whitespace-nowrap">{{ r.accessCount }} akses</td>
            <td><div class="flex flex-wrap items-center gap-2"><span class="badge" :class="handoverStatusClass[r.status]">{{ handoverStatusLabel[r.status] }}</span><span class="text-ink-600">{{ note(r) }}</span></div></td>
            <td class="whitespace-nowrap text-ink-600">{{ again(r) }}</td>
            <td class="text-right"><NuxtLink :to="link(r)" :class="r.status === 'pending' && r.projectStatus === 'done' ? 'btn-primary' : 'btn-secondary'">{{ action(r) }}</NuxtLink></td>
          </tr>
        </tbody>
      </table>
      <ul class="divide-y divide-ink-200 px-4 md:hidden">
        <li v-for="r in paged" :key="r.id" class="py-3.5">
          <div class="flex items-start justify-between gap-3"><div class="min-w-0"><p class="text-sm font-semibold break-words">{{ who(r) }}</p><p class="text-xs text-ink-500 break-words">{{ r.customerName ? `${r.name}, ` : '' }}{{ r.accessCount }} akses</p></div><span class="badge shrink-0" :class="handoverStatusClass[r.status]">{{ handoverStatusLabel[r.status] }}</span></div>
          <div class="mt-2 flex items-center justify-between gap-3"><p class="text-xs text-ink-600">{{ note(r) }}{{ r.latest?.resendCount ? `, diminta ulang ${r.latest.resendCount} kali` : '' }}</p><NuxtLink :to="link(r)" class="link-action shrink-0">{{ action(r) }}</NuxtLink></div>
        </li>
      </ul>
      <AppPagination v-model:page="page" v-model:page-size="pageSize" :total-pages="totalPages" :total="total" :range-start="rangeStart" :range-end="rangeEnd" />
    </div>
    <AccessFormModal v-if="adding" :projects="projectOptions" @close="adding = false" @saved="saved" />
  </div>
</template>
