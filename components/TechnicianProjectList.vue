<script setup>
import { PRODUCT_STATUSES, productStatusClass, productStatusLabel } from '~/utils/productStatus.js'
import { shortDate } from '~/utils/dateText.js'
import { MagnifyingGlassIcon } from '@heroicons/vue/24/outline'

const { data, error } = await useFetch('/api/me/work')
const today = todayStr()
const all = computed(() => data.value?.projects || [])
const search = ref('')
const tab = ref('')
const tabs = computed(() => [
  { key: '', label: 'Semua', count: all.value.length },
  ...['in_progress', 'waiting', 'pending', 'done']
    .filter((s) => PRODUCT_STATUSES.includes(s))
    .map((s) => ({ key: s, label: productStatusLabel[s], count: all.value.filter((p) => p.status === s).length }))
    .filter((t) => t.count || t.key !== 'pending')
])
const filtered = computed(() => {
  const q = search.value.trim().toLowerCase()
  return all.value.filter((p) => (!tab.value || p.status === tab.value) && (!q || `${p.name} ${p.customerName || ''} ${p.description || ''}`.toLowerCase().includes(q)))
})
const { page, pageSize, paged, total, totalPages, rangeStart, rangeEnd, reset } = usePagination(filtered, 10)
watch([search, tab], reset)
const startOf = (p) => p.startedAt || p.plannedStartDate
const empty = computed(() => (search.value || tab.value ? 'Tidak ada proyek yang cocok.' : 'Belum ada proyek. Proyek muncul setelah namamu dicatat di upah proyek.'))
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <div><h1 class="page-title">Proyek saya</h1><p class="mt-0.5 text-sm text-ink-500">{{ all.length }} proyek ditugaskan</p></div>
    <p v-if="error" class="panel p-5 text-sm text-red-600">{{ error.data?.statusMessage || 'Proyek belum bisa dimuat. Coba lagi.' }}</p>
    <template v-else>
      <div class="flex flex-col gap-3 md:flex-row md:items-center md:justify-between">
        <div class="tab-bar" role="group" aria-label="Status proyek">
          <button v-for="t in tabs" :key="t.key" type="button" class="tab" :class="{ 'tab--active': tab === t.key }" :aria-pressed="tab === t.key" @click="tab = t.key">{{ t.label }} <span class="ml-1 text-xs" :class="tab === t.key ? 'text-accent-600' : 'text-ink-500'">{{ t.count }}</span></button>
        </div>
        <div v-if="all.length > 5" class="relative md:w-64">
          <MagnifyingGlassIcon class="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-ink-500 pointer-events-none" />
          <input v-model="search" class="input pl-9 w-full" type="search" placeholder="Proyek atau pelanggan" aria-label="Cari proyek" />
        </div>
      </div>
      <div class="panel overflow-hidden">
        <table class="table-std table-roomy hidden md:table">
          <thead><tr><th>Proyek</th><th>Mulai</th><th>Status</th><th class="text-right">Upah saya</th></tr></thead>
          <tbody>
            <tr v-for="p in paged" :key="p.id" class="relative">
              <td><NuxtLink :to="`/projects/${p.id}`" class="font-semibold after:absolute after:inset-0">{{ p.name }}</NuxtLink><div class="text-xs text-ink-500">{{ p.customerName }}</div></td>
              <td>{{ shortDate(startOf(p), today) || '–' }}</td>
              <td><span class="badge" :class="productStatusClass(p.status)">{{ productStatusLabel[p.status] }}</span></td>
              <td class="text-right font-medium">{{ formatIDR(p.wageAmount) }}</td>
            </tr>
          </tbody>
        </table>
        <ul class="divide-y divide-ink-200 px-4 md:hidden">
          <li v-for="p in paged" :key="p.id">
            <NuxtLink :to="`/projects/${p.id}`" class="flex items-start justify-between gap-3 py-3.5">
              <span class="min-w-0"><span class="block text-sm font-semibold">{{ p.name }}</span><span class="block text-xs text-ink-500">{{ p.customerName }}</span><span class="mt-1.5 block text-xs text-ink-600">{{ startOf(p) ? `Mulai ${shortDate(startOf(p), today)}` : 'Belum dijadwalkan' }}</span></span>
              <span class="shrink-0 text-right"><span class="block text-sm font-semibold">{{ formatIDR(p.wageAmount) }}</span><span class="badge mt-1" :class="productStatusClass(p.status)">{{ productStatusLabel[p.status] }}</span></span>
            </NuxtLink>
          </li>
        </ul>
        <p v-if="!total" class="p-8 text-center text-sm text-ink-500">{{ empty }}</p>
        <AppPagination v-if="totalPages > 1" v-model:page="page" v-model:page-size="pageSize" :total-pages="totalPages" :total="total" :range-start="rangeStart" :range-end="rangeEnd" />
      </div>
    </template>
  </div>
</template>
