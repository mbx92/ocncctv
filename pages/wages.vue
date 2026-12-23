<script setup>
import { BanknotesIcon } from '@heroicons/vue/24/outline'
import { technicianPayStatus } from '~/utils/technicianPortal.js'
import { shortDate } from '~/utils/dateText.js'

const { data, error } = await useFetch('/api/me/work')
const today = todayStr()
const s = computed(() => data.value?.summary || {})
const projects = computed(() => (data.value?.projects || []).filter((p) => p.wageAmount || p.paidAmount))
const cards = computed(() => [
  { label: 'Belum dibayar', value: formatIDR(s.value.unpaidTotal), note: s.value.unpaidCount ? `${s.value.unpaidCount} proyek` : 'Semua sudah dibayar', tone: s.value.unpaidCount ? 'text-amber-700' : 'text-green-700' },
  { label: 'Dibayar bulan ini', value: formatIDR(s.value.monthPaid), note: `${s.value.monthCount || 0} proyek`, tone: s.value.monthPaid ? 'text-green-700' : '' },
  { label: 'Total tahun ini', value: formatIDR(s.value.yearPaid), note: `${s.value.yearCount || 0} proyek` }
])
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <div><h1 class="page-title">Upah</h1><p class="mt-0.5 text-sm text-ink-500">Dibayar dari kas OCN</p></div>
    <p v-if="error" class="panel p-5 text-sm text-red-600">{{ error.data?.statusMessage || 'Upah belum bisa dimuat. Coba lagi.' }}</p>
    <template v-else>
      <StatStrip :cards="cards" />
      <div class="panel overflow-hidden">
        <table v-if="projects.length" class="table-std table-roomy hidden md:table">
          <thead><tr><th>Proyek</th><th>Dibayar</th><th>Status</th><th class="text-right">Upah</th></tr></thead>
          <tbody>
            <tr v-for="p in projects" :key="p.id" class="relative">
              <td><NuxtLink :to="`/projects/${p.id}`" class="font-semibold after:absolute after:inset-0">{{ p.name }}</NuxtLink><div class="text-xs text-ink-500">{{ p.customerName }}</div></td>
              <td>{{ shortDate(p.lastPaidAt, today) || '–' }}</td>
              <td><span class="badge" :class="technicianPayStatus(p).class">{{ technicianPayStatus(p).label }}</span></td>
              <td class="text-right font-medium">{{ formatIDR(p.wageAmount) }}<div v-if="p.paidAmount && p.unpaidAmount" class="text-xs font-normal text-ink-500">sisa {{ formatIDR(p.unpaidAmount) }}</div></td>
            </tr>
          </tbody>
        </table>
        <ul v-if="projects.length" class="divide-y divide-ink-200 px-4 md:hidden">
          <li v-for="p in projects" :key="p.id">
            <NuxtLink :to="`/projects/${p.id}`" class="flex items-start justify-between gap-3 py-3.5">
              <span class="min-w-0"><span class="block text-sm font-semibold">{{ p.name }}</span><span class="block text-xs text-ink-500">{{ p.customerName }}</span><span v-if="p.lastPaidAt" class="mt-1.5 block text-xs text-ink-600">Dibayar {{ shortDate(p.lastPaidAt, today) }}</span></span>
              <span class="shrink-0 text-right"><span class="block text-sm font-semibold">{{ formatIDR(p.wageAmount) }}</span><span class="badge mt-1" :class="technicianPayStatus(p).class">{{ technicianPayStatus(p).label }}</span><span v-if="p.paidAmount && p.unpaidAmount" class="mt-1 block text-xs text-ink-500">sisa {{ formatIDR(p.unpaidAmount) }}</span></span>
            </NuxtLink>
          </li>
        </ul>
        <EmptyState v-if="!projects.length" :icon="BanknotesIcon" :filtered="false" title="Belum ada upah tercatat" none="" text="Upah muncul setelah pekerjaan dibagi oleh admin." />
      </div>
    </template>
  </div>
</template>
