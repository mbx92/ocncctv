<script setup>
import { MagnifyingGlassIcon, PlusIcon, UsersIcon } from '@heroicons/vue/24/outline'
import { matchesCustomer } from '~/utils/customers.js'
import { shortDate } from '~/utils/dateText.js'

const { data, refresh } = await useFetch('/api/customers', { default: () => ({ customers: [], duplicates: [] }) })
const isAdmin = computed(() => useState('authUser').value?.role === 'admin')
const today = todayStr()
const all = computed(() => data.value?.customers || [])
const active = computed(() => all.value.filter((c) => !c.archivedAt))
const archivedCount = computed(() => all.value.length - active.value.length)
const ongoing = computed(() => active.value.filter((c) => c.ongoing).length)

const search = ref('')
const showArchive = ref(false)
const source = computed(() => (showArchive.value ? all.value.filter((c) => c.archivedAt) : active.value))
const filtered = computed(() => source.value
  .filter((c) => matchesCustomer(c, search.value))
  .sort((a, b) => String(b.lastDate || '').localeCompare(String(a.lastDate || '')) || a.name.localeCompare(b.name)))
const { page, pageSize, totalPages, total, rangeStart, rangeEnd, paged, reset } = usePagination(filtered, 25)
watch([search, showArchive], reset)

const pair = computed(() => {
  const ids = data.value?.duplicates?.[0]
  const found = ids?.map((id) => all.value.find((c) => c.id === id)).filter(Boolean)
  // Yang punya riwayat lebih banyak diusulkan lebih dulu.
  return found?.length === 2 ? found.sort((a, b) => b.recordCount - a.recordCount) : null
})
const person = (c) => [c.contactName, c.address].filter(Boolean).join(', ') || 'Belum ada kontak'

const adding = ref(false)
const merging = ref(false)
async function saved(row) {
  adding.value = false
  await navigateTo(`/customers/${row.id}`)
}
async function resolved(text) {
  merging.value = false
  await refresh()
  useToast().success(text)
}
function clearFilters() {
  search.value = ''
}
useOpenFromQuery(() => { adding.value = true })
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <div class="flex items-start justify-between gap-3">
      <div><h1 class="page-title">Pelanggan</h1><p class="text-sm text-ink-500">{{ active.length }} pelanggan, {{ ongoing }} punya pekerjaan berjalan</p></div>
      <button type="button" class="btn-primary shrink-0" @click="adding = true"><PlusIcon /><span class="sm:hidden">Tambah</span><span class="hidden sm:inline">Tambah pelanggan</span></button>
    </div>

    <div v-if="isAdmin && pair" class="note-box flex items-center justify-between gap-3 bg-amber-100">
      <p class="min-w-0 break-words text-ink-900">{{ pair[0].name }} dan {{ pair[1].name }} mungkin pelanggan yang sama.</p>
      <button type="button" class="link-action" @click="merging = true">Periksa</button>
    </div>

    <EmptyState v-if="!all.length" class="panel" :icon="UsersIcon" title="Belum ada pelanggan" text="Pelanggan tercatat otomatis saat Anda membuat RAB, atau tambahkan di sini." action="Tambah pelanggan" @action="adding = true" />
    <div v-else class="panel overflow-hidden">
      <div class="flex flex-wrap items-center justify-between gap-3 p-3 md:px-6">
        <div class="relative w-full md:w-[22.5rem]"><MagnifyingGlassIcon class="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-ink-500" /><input v-model="search" type="search" class="input pl-9" placeholder="Cari nama, nomor, atau pengirim transfer" aria-label="Cari pelanggan" /></div>
        <button v-if="archivedCount || showArchive" type="button" class="link-action" @click="showArchive = !showArchive">{{ showArchive ? 'Kembali ke pelanggan aktif' : `Lihat arsip (${archivedCount})` }}</button>
      </div>
      <p v-if="!filtered.length" class="border-t border-ink-200 px-6 py-12 text-center text-sm text-ink-500">{{ search ? 'Tidak ada pelanggan yang cocok.' : 'Arsip kosong.' }} <button v-if="search" type="button" class="link-action" @click="clearFilters">Hapus pencarian</button></p>
      <template v-else>
        <table class="table-std table-roomy hidden border-t border-ink-200 md:table">
          <thead><tr><th>Pelanggan</th><th>WhatsApp</th><th>Pekerjaan</th><th class="text-right">Sudah dibayar</th><th class="text-right">Terakhir</th></tr></thead>
          <tbody>
            <tr v-for="c in paged" :key="c.id" class="cursor-pointer hover:bg-ink-50" @click="navigateTo(`/customers/${c.id}`)">
              <td><NuxtLink :to="`/customers/${c.id}`" class="font-semibold hover:text-accent-600" @click.stop>{{ c.name }}</NuxtLink><p class="text-xs text-ink-500">{{ person(c) }}</p></td>
              <td class="whitespace-nowrap" :class="c.phone ? '' : 'text-ink-500'">{{ c.phone || 'Belum diisi' }}</td>
              <td><div class="flex flex-wrap items-center gap-2"><span :class="c.work ? '' : 'text-ink-500'">{{ c.work || 'Belum ada' }}</span><span v-if="c.waitingRab" class="badge bg-amber-100 text-amber-800">RAB terkirim</span><span v-else-if="c.ongoing" class="badge bg-sky-100 text-sky-800">Berjalan</span></div></td>
              <td class="whitespace-nowrap text-right font-semibold">{{ formatIDR(c.paid) }}</td>
              <td class="whitespace-nowrap text-right text-ink-500">{{ c.lastDate ? shortDate(c.lastDate, '-') : '–' }}</td>
            </tr>
          </tbody>
        </table>
        <ul class="divide-y divide-ink-200 border-t border-ink-200 px-4 md:hidden">
          <li v-for="c in paged" :key="c.id">
            <NuxtLink :to="`/customers/${c.id}`" class="flex items-start justify-between gap-3 py-3.5">
              <span class="min-w-0"><span class="block text-sm font-semibold break-words">{{ c.name }}</span><span class="block text-xs text-ink-500 break-words">{{ person(c) }}</span><span class="mt-1 block text-xs text-ink-600">{{ c.work || 'Belum ada pekerjaan' }}</span></span>
              <span class="grid shrink-0 justify-items-end gap-1"><span class="text-sm font-semibold">{{ formatIDR(c.paid) }}</span><span v-if="c.waitingRab" class="badge bg-amber-100 text-amber-800">RAB terkirim</span><span v-else-if="c.ongoing" class="badge bg-sky-100 text-sky-800">Berjalan</span></span>
            </NuxtLink>
          </li>
        </ul>
        <AppPagination v-model:page="page" v-model:page-size="pageSize" :total-pages="totalPages" :total="total" :range-start="rangeStart" :range-end="rangeEnd" />
      </template>
    </div>

    <CustomerFormModal v-if="adding" @close="adding = false" @saved="saved" />
    <CustomerMergeModal v-if="merging && pair" :pair="pair" @close="merging = false" @merged="(c) => resolved(`Digabung ke ${c.name}.`)" @distinct="resolved('Dicatat sebagai dua pelanggan.')" />
  </div>
</template>
