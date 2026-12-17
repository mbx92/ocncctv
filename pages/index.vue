<script setup>
import { ArrowPathIcon, ArrowTrendingUpIcon, ArrowTrendingDownIcon, ChartBarIcon, CheckCircleIcon } from '@heroicons/vue/24/outline'

const { theme } = useTheme()
const isTechnician = computed(() => useState('authUser').value?.role === 'technician')
const { data, refresh, status } = await useFetch('/api/dashboard', {
  immediate: !isTechnician.value
})

const monthLabel = computed(() => {
  const key = data.value?.month
  if (!key) return ''
  const [y, m] = key.split('-')
  return new Date(Number(y), Number(m) - 1, 1).toLocaleDateString('id-ID', { month: 'long', year: 'numeric' })
})

function deltaClass(n) {
  if (n > 0) return 'text-green-600'
  if (n < 0) return 'text-red-600'
  return 'text-ink-400'
}
function signedPct(n) {
  if (n == null) return '—'
  const v = Number(n) || 0
  return (v > 0 ? '+' : '') + v + '%'
}

const today = new Date().toLocaleDateString('sv-SE')
const scheduleDays = computed(() => {
  const list = data.value?.schedule || []
  const tomorrow = new Date(Date.now() + 86400000).toLocaleDateString('sv-SE')
  return [
    { key: today, label: 'Hari ini', items: list.filter((x) => x.date === today) },
    { key: tomorrow, label: 'Besok', items: list.filter((x) => x.date === tomorrow) }
  ]
})
const showAllActions = ref(false)
const actions = computed(() => {
  const list = data.value?.actions || []
  return showAllActions.value ? list : list.slice(0, 6)
})
const TONE = {
  red: { dot: 'bg-red-500', chip: 'bg-red-50 text-red-700' },
  amber: { dot: 'bg-amber-500', chip: 'bg-amber-50 text-amber-700' },
  ink: { dot: 'bg-ink-300', chip: 'bg-ink-100 text-ink-600' }
}
const lowStock = computed(() => [
  ...(data.value?.lowMaterials || []).map((m) => ({ key: `m${m.id}`, name: m.name, to: '/materials', empty: m.stockStatus === 'empty', label: `${m.stockStatus === 'empty' ? 'Habis' : 'Menipis'} · ${formatNumber(m.stockQuantity)} ${m.unit || ''}` })),
  ...(data.value?.lowPackaging || []).map((p) => ({ key: `p${p.id}`, name: p.name, to: '/products', empty: !p.stockQuantity, label: `${formatNumber(p.stockQuantity)} ${p.unit || ''}` }))
])
</script>

<template>
  <TechnicianHome v-if="isTechnician" />
  <div v-else class="space-y-4" :class="{ 'network-dashboard': theme === 'professional' }">
    <NetworkingDashboard v-if="theme === 'professional'" :data="data" :month="monthLabel" :loading="status === 'pending'" @refresh="refresh()" />
    <div v-else class="flex items-start justify-between gap-2">
        <div class="min-w-0">
          <h1 class="text-xl font-bold">Dashboard</h1>
          <p class="text-xs text-ink-500">
            {{ monthLabel }} · {{ formatDate(data?.range?.from) }} – {{ formatDate(data?.range?.to) }}
            <span class="text-ink-400"> (vs periode sama bulan lalu)</span>
          </p>
        </div>
        <div class="flex items-center gap-1.5 shrink-0">
          <div class="hidden md:flex items-center gap-1.5">
            <CatalogSyncBanner />
            <RemindersBanner />
          </div>
          <NuxtLink to="/reports" class="btn-secondary !px-2.5" aria-label="Laporan">
            <ChartBarIcon class="w-4 h-4" /><span class="hidden sm:inline">Laporan</span>
          </NuxtLink>
          <button class="btn-secondary !px-2.5" aria-label="Muat ulang" :disabled="status === 'pending'" @click="refresh()">
            <ArrowPathIcon class="w-4 h-4" /><span class="hidden sm:inline">Muat ulang</span>
          </button>
        </div>
      </div>

      <!-- 4 angka utama -->
      <div v-if="theme !== 'professional'" class="grid grid-cols-2 lg:grid-cols-4 gap-2 sm:gap-3">
        <div class="panel p-3 sm:p-4">
          <div class="text-xs font-semibold uppercase tracking-wide text-ink-500">Pendapatan</div>
          <div class="mt-1 text-lg sm:text-2xl font-mono font-semibold text-teal-700">{{ formatIDR(data?.pl?.netRevenue) }}</div>
          <div class="mt-1 flex items-center gap-1 text-xs" :class="deltaClass(data?.vsPrev?.netRevenue)">
            <ArrowTrendingUpIcon v-if="(data?.vsPrev?.netRevenue || 0) >= 0" class="w-3.5 h-3.5" />
            <ArrowTrendingDownIcon v-else class="w-3.5 h-3.5" />
            {{ signedPct(data?.vsPrev?.netRevenue) }}
            <span class="text-ink-400 font-normal">{{ data?.pl?.orderCount || 0 }} transaksi</span>
          </div>
        </div>
        <div class="panel p-3 sm:p-4">
          <div class="text-xs font-semibold uppercase tracking-wide text-ink-500">Laba bersih</div>
          <div class="mt-1 text-lg sm:text-2xl font-mono font-semibold" :class="(data?.pl?.netProfit || 0) >= 0 ? 'text-green-700' : 'text-red-600'">
            {{ formatIDR(data?.pl?.netProfit) }}
          </div>
          <div class="mt-1 text-xs" :class="deltaClass(data?.vsPrev?.netProfit)">
            {{ signedPct(data?.vsPrev?.netProfit) }}
            <span class="text-ink-400">margin {{ data?.pl?.netProfitPercent || 0 }}%</span>
          </div>
        </div>
        <div class="panel p-3 sm:p-4">
          <div class="text-xs font-semibold uppercase tracking-wide text-ink-500">Piutang</div>
          <div class="mt-1 text-lg sm:text-2xl font-mono font-semibold text-ink-900">{{ formatIDR(data?.receivables?.total) }}</div>
          <div class="mt-1 text-xs" :class="data?.receivables?.overdueCount ? 'text-red-600' : 'text-ink-500'">
            {{ data?.receivables?.overdueCount ? `${data.receivables.overdueCount} tagihan terlambat` : 'tidak ada yang terlambat' }}
          </div>
        </div>
        <div class="panel p-3 sm:p-4">
          <div class="text-xs font-semibold uppercase tracking-wide text-ink-500">Pendapatan berulang</div>
          <div class="mt-1 text-lg sm:text-2xl font-mono font-semibold text-accent-700">{{ formatIDR(data?.mrr?.amount) }}</div>
          <NuxtLink to="/subscriptions" class="mt-1 block text-xs text-ink-500 hover:underline">per bulan · {{ data?.mrr?.count || 0 }} langganan aktif</NuxtLink>
        </div>
      </div>

      <div class="grid grid-cols-1 lg:grid-cols-3 gap-3 items-start">
        <!-- Perlu tindakan -->
        <div class="panel lg:col-span-2 min-w-0 overflow-hidden">
          <div class="panel-header">
            <span class="panel-title">Perlu tindakan</span>
            <span class="text-xs text-ink-500">{{ data?.actions?.length || 0 }} hal</span>
          </div>
          <ul v-if="actions.length" class="divide-y divide-ink-100">
            <li v-for="a in actions" :key="a.key" class="flex items-center gap-3 px-4 py-2.5">
              <span class="w-2 h-2 rounded-full shrink-0" :class="TONE[a.tone].dot" />
              <div class="min-w-0 flex-1">
                <div class="text-sm font-medium flex items-center gap-2 min-w-0">
                  <span class="truncate">{{ a.title }}</span>
                  <span class="badge shrink-0 hidden sm:inline-block" :class="TONE[a.tone].chip">{{ a.group }}</span>
                </div>
                <div class="text-xs text-ink-500 truncate">{{ a.body }}</div>
              </div>
              <span v-if="a.amount != null" class="font-mono text-sm shrink-0 hidden sm:block">{{ formatIDR(a.amount) }}</span>
              <NuxtLink :to="a.to" class="btn-secondary !py-1 !px-2.5 text-xs shrink-0">{{ a.cta }}</NuxtLink>
            </li>
          </ul>
          <div v-else class="p-6 text-sm text-ink-500 flex items-center gap-2">
            <CheckCircleIcon class="w-5 h-5 text-emerald-600" />Tidak ada yang perlu ditindaklanjuti. Mantap.
          </div>
          <button
            v-if="(data?.actions?.length || 0) > 6"
            type="button"
            class="w-full px-4 py-2 text-xs text-accent-700 hover:bg-ink-50 border-t border-ink-100"
            @click="showAllActions = !showAllActions"
          >
            {{ showAllActions ? 'Tampilkan lebih sedikit' : `Tampilkan semua (${data.actions.length})` }}
          </button>
        </div>

        <!-- Jadwal -->
        <div class="panel min-w-0 overflow-hidden">
          <div class="panel-header">
            <span class="panel-title">Jadwal</span>
            <NuxtLink to="/calendar" class="text-xs text-accent-600 hover:underline">Kalender</NuxtLink>
          </div>
          <div class="p-4 space-y-4">
            <div v-for="d in scheduleDays" :key="d.key">
              <div class="text-[10px] font-semibold uppercase tracking-wider text-ink-400 mb-1.5">{{ d.label }} · {{ formatDate(d.key) }}</div>
              <NuxtLink v-for="e in d.items" :key="e.key" :to="e.to" class="flex gap-3 py-1.5 -mx-1 px-1 rounded hover:bg-ink-50">
                <span class="font-mono text-xs text-ink-500 w-10 shrink-0 pt-0.5">{{ e.time || '—' }}</span>
                <span class="min-w-0">
                  <span class="block text-sm font-medium truncate">{{ e.title }}</span>
                  <span class="block text-xs text-ink-500 truncate">
                    {{ e.kind }}<span v-if="e.customer"> · {{ e.customer }}</span>
                    <span v-if="e.technicians.length"> · {{ e.technicians.join(', ') }}</span>
                  </span>
                </span>
              </NuxtLink>
              <p v-if="!d.items.length" class="text-sm text-ink-400">Tidak ada jadwal.</p>
            </div>
          </div>
        </div>
      </div>

      <div class="grid grid-cols-1 lg:grid-cols-3 gap-3 items-start">
        <!-- Proyek berjalan -->
        <div class="panel lg:col-span-2 min-w-0 overflow-hidden">
          <div class="panel-header">
            <span class="panel-title">Proyek berjalan</span>
            <div class="flex gap-3 text-xs">
              <NuxtLink to="/projects" class="text-accent-600 hover:underline">CCTV</NuxtLink>
              <NuxtLink to="/system-projects" class="text-accent-600 hover:underline">Sistem</NuxtLink>
            </div>
          </div>
          <ul v-if="data?.running?.length" class="md:hidden divide-y divide-ink-100">
            <li v-for="p in data.running" :key="`m-${p.key}`">
              <NuxtLink :to="p.to" class="block px-4 py-3 space-y-1">
                <div class="flex items-center gap-2 min-w-0">
                  <span class="badge !text-[10px] !px-1.5 shrink-0" :class="p.type === 'Sistem' ? 'bg-accent-50 text-accent-700' : 'bg-teal-50 text-teal-700'">{{ p.type }}</span>
                  <span class="font-medium truncate">{{ p.name }}</span>
                </div>
                <div class="text-xs text-ink-500 truncate">{{ p.customer || '—' }}<span v-if="p.technicians.length"> · {{ p.technicians.join(', ') }}</span></div>
                <div v-if="p.progress != null" class="h-1.5 rounded-full bg-ink-100 overflow-hidden"><div class="h-full bg-teal-500" :style="{ width: `${p.progress}%` }" /></div>
                <div v-if="p.value" class="flex justify-between text-xs">
                  <span class="text-ink-500">Nilai <span class="font-mono text-ink-800">{{ formatIDR(p.value) }}</span></span>
                  <span class="text-ink-500">Sisa <span class="font-mono" :class="p.remaining ? 'text-amber-700' : 'text-emerald-700'">{{ formatIDR(p.remaining) }}</span></span>
                </div>
              </NuxtLink>
            </li>
          </ul>
          <div v-if="data?.running?.length" class="hidden md:block overflow-x-auto">
            <table class="table-std">
              <thead>
                <tr><th>Proyek</th><th>Progres</th><th class="text-right">Nilai</th><th class="text-right">Sisa tagihan</th></tr>
              </thead>
              <tbody>
                <tr v-for="p in data.running" :key="p.key">
                  <td class="min-w-0 max-w-[16rem]">
                    <NuxtLink :to="p.to" class="font-medium hover:underline block truncate">{{ p.name }}</NuxtLink>
                    <div class="text-xs text-ink-500 truncate">
                      <span class="badge !text-[10px] !px-1.5 mr-1" :class="p.type === 'Sistem' ? 'bg-accent-50 text-accent-700' : 'bg-teal-50 text-teal-700'">{{ p.type }}</span>
                      {{ p.customer || '—' }}<span v-if="p.technicians.length"> · {{ p.technicians.join(', ') }}</span>
                    </div>
                  </td>
                  <td class="w-40">
                    <template v-if="p.progress != null">
                      <div class="text-xs text-ink-600">{{ p.progress }}% modul</div>
                      <div class="h-1.5 rounded-full bg-ink-100 mt-1 overflow-hidden"><div class="h-full bg-teal-500" :style="{ width: `${p.progress}%` }" /></div>
                    </template>
                    <span v-else class="text-xs text-ink-500">{{ p.since ? `mulai ${formatDate(p.since)}` : 'berjalan' }}</span>
                  </td>
                  <td class="num">{{ p.value ? formatIDR(p.value) : '—' }}</td>
                  <td class="num" :class="p.remaining ? 'text-amber-700' : 'text-emerald-700'">{{ p.value ? formatIDR(p.remaining) : '—' }}</td>
                </tr>
              </tbody>
            </table>
          </div>
          <p v-else class="p-4 text-sm text-ink-500">Tidak ada proyek yang sedang berjalan.</p>
        </div>

        <div class="space-y-3 min-w-0">
          <!-- Penawaran bulan ini -->
          <div class="panel">
            <div class="panel-header">
              <span class="panel-title">Penawaran bulan ini</span>
              <NuxtLink to="/rab" class="text-xs text-accent-600 hover:underline">RAB</NuxtLink>
            </div>
            <div class="p-4 space-y-3">
              <div class="flex items-end justify-between gap-2">
                <div>
                  <div class="text-2xl font-bold font-mono">{{ data?.quotes?.count || 0 }}</div>
                  <div class="text-xs text-ink-500">penawaran · RAB {{ formatIDR(data?.quotes?.rabValue) }}</div>
                </div>
                <div class="text-right">
                  <div class="text-lg font-semibold font-mono" :class="data?.quotes?.dealRate != null ? 'text-emerald-700' : 'text-ink-400'">
                    {{ data?.quotes?.dealRate != null ? `${data.quotes.dealRate}%` : '—' }}
                  </div>
                  <div class="text-xs text-ink-500">tingkat deal</div>
                </div>
              </div>
              <div class="grid grid-cols-4 gap-1 text-center text-xs">
                <div class="rounded bg-ink-50 py-1.5"><div class="font-mono font-semibold">{{ data?.quotes?.draft || 0 }}</div><div class="text-ink-500">Draft</div></div>
                <div class="rounded bg-amber-50 py-1.5"><div class="font-mono font-semibold">{{ data?.quotes?.sent || 0 }}</div><div class="text-ink-500">Dikirim</div></div>
                <div class="rounded bg-emerald-50 py-1.5"><div class="font-mono font-semibold">{{ data?.quotes?.deal || 0 }}</div><div class="text-ink-500">Deal</div></div>
                <div class="rounded bg-red-50 py-1.5"><div class="font-mono font-semibold">{{ data?.quotes?.lost || 0 }}</div><div class="text-ink-500">Batal</div></div>
              </div>
            </div>
          </div>

          <!-- Stok menipis -->
          <div class="panel">
            <div class="panel-header">
              <span class="panel-title">Stok menipis</span>
              <NuxtLink to="/purchases" class="text-xs text-accent-600 hover:underline">Pembelian</NuxtLink>
            </div>
            <div class="p-4 space-y-1.5 text-sm">
              <NuxtLink v-for="s in lowStock.slice(0, 6)" :key="s.key" :to="s.to" class="flex items-center justify-between gap-2 hover:bg-ink-50 -mx-1 px-1 rounded">
                <span class="truncate">{{ s.name }}</span>
                <span class="badge shrink-0 font-mono" :class="s.empty ? 'bg-red-100 text-red-700' : 'bg-amber-100 text-amber-800'">{{ s.label }}</span>
              </NuxtLink>
              <p v-if="lowStock.length > 6" class="text-xs text-ink-500">+{{ lowStock.length - 6 }} lainnya</p>
              <p v-if="!lowStock.length" class="text-ink-500">Semua stok aman.</p>
            </div>
          </div>
        </div>
      </div>

      <!-- Rincian bulan ini -->
      <div class="panel">
        <div class="panel-header">
          <span class="panel-title">Rincian bulan ini</span>
          <NuxtLink to="/reports" class="text-xs text-accent-600 hover:underline">Laporan lengkap</NuxtLink>
        </div>
        <div class="dashboard-secondary-metrics grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-6 divide-ink-100">
          <div class="p-3 sm:p-4">
            <div class="text-[10px] uppercase font-semibold text-ink-400">Omzet kotor</div>
            <div class="font-mono font-semibold">{{ formatIDR(data?.pl?.grossRevenue) }}</div>
          </div>
          <div class="p-3 sm:p-4">
            <div class="text-[10px] uppercase font-semibold text-ink-400">Modal barang</div>
            <div class="font-mono font-semibold">{{ formatIDR(data?.pl?.cogs) }}</div>
          </div>
          <div class="p-3 sm:p-4">
            <div class="text-[10px] uppercase font-semibold text-ink-400">Laba kotor</div>
            <div class="font-mono font-semibold" :class="(data?.pl?.grossProfit || 0) >= 0 ? 'text-green-700' : 'text-red-600'">
              {{ formatIDR(data?.pl?.grossProfit) }} <span class="text-xs text-ink-400 font-normal">{{ data?.pl?.grossProfitPercent || 0 }}%</span>
            </div>
          </div>
          <div class="p-3 sm:p-4">
            <div class="text-[10px] uppercase font-semibold text-ink-400">Pembelian stok</div>
            <div class="font-mono font-semibold">{{ formatIDR(data?.purchases?.amount) }}</div>
            <div class="text-xs text-ink-400">{{ data?.purchases?.count || 0 }} transaksi</div>
          </div>
          <div class="p-3 sm:p-4">
            <div class="text-[10px] uppercase font-semibold text-ink-400">Kas keluar</div>
            <div class="font-mono font-semibold text-red-600">{{ formatIDR(data?.pl?.totalCashOut) }}</div>
            <div class="text-xs truncate" :class="deltaClass(-(data?.vsPrev?.totalCashOut || 0))" :title="`Termasuk perlengkapan ${formatIDR(data?.pl?.materialPurchases)}`">{{ signedPct(data?.vsPrev?.totalCashOut) }} <span class="text-ink-400">vs bln lalu</span></div>
          </div>
          <div class="p-3 sm:p-4">
            <div class="text-[10px] uppercase font-semibold text-ink-400">Estimasi kas</div>
            <div class="font-mono font-semibold">{{ formatIDR(data?.capital?.estimatedCash) }}</div>
            <div class="text-xs text-ink-400 truncate" :title="`Modal kas ${formatIDR(data?.capital?.netCapital)} · Aset alat ${formatIDR(data?.capital?.equipmentAssets)}`">aset alat {{ formatIDR(data?.capital?.equipmentAssets) }}</div>
          </div>
        </div>
      </div>
  </div>
</template>
