<script setup>
import { ArrowPathIcon, ChartBarIcon, CheckCircleIcon } from '@heroicons/vue/24/outline'

const isTechnician = computed(() => useState('authUser').value?.role === 'technician')
const { data, refresh, status } = await useFetch('/api/dashboard', {
  immediate: !isTechnician.value
})
const { data: monthly } = useFetch('/api/reports/monthly', {
  query: { months: 6 },
  immediate: !isTechnician.value,
  lazy: true,
  server: false
})

const parseYmd = (v) => new Date(`${v}T00:00:00`)
const longDate = (v) => (v ? parseYmd(v).toLocaleDateString('id-ID', { weekday: 'long', day: 'numeric', month: 'long' }) : 'Dashboard')
const today = computed(() => data.value?.range?.to || todayStr())
const tomorrow = computed(() => {
  const d = parseYmd(today.value)
  d.setDate(d.getDate() + 1)
  return d.toLocaleDateString('sv-SE')
})
const monthName = computed(() => parseYmd(today.value).toLocaleDateString('id-ID', { month: 'long' }))
const periodLabel = computed(() => {
  const d = parseYmd(today.value)
  const until = d.toLocaleDateString('id-ID', { day: 'numeric', month: 'long', year: 'numeric' })
  return `${d.getDate() > 1 ? '1 sampai ' : ''}${until}, dibanding periode sama bulan lalu`
})

const change = (n) => (n > 0 ? `naik ${n}%` : n < 0 ? `turun ${Math.abs(n)}%` : 'sama')
const profitChange = computed(() => {
  const n = data.value?.vsPrev?.netProfit || 0
  return { text: change(n).replace(/^./, (c) => c.toUpperCase()), class: n > 0 ? 'bg-green-100 text-green-700' : n < 0 ? 'bg-red-100 text-red-600' : 'bg-ink-100 text-ink-600' }
})

const bars = computed(() => {
  const list = (monthly.value || []).map((m) => ({
    key: m.month,
    label: parseYmd(`${m.month}-01`).toLocaleDateString('id-ID', { month: 'short' }),
    // Bulan berjalan memakai angka yang sama dengan angka besar di sebelahnya.
    value: m.month === data.value?.month ? data.value?.pl?.netProfit || 0 : m.netProfit,
    current: m.month === data.value?.month
  }))
  const max = Math.max(...list.map((b) => Math.abs(b.value)), 1)
  return list.map((b) => ({ ...b, height: Math.max((Math.abs(b.value) / max) * 100, 3), short: (b.value / 1e6).toLocaleString('id-ID', { maximumFractionDigits: 1 }) }))
})

const strip = computed(() => {
  const d = data.value || {}
  const late = d.receivables?.overdueCount || 0
  return [
    { label: 'Pendapatan', value: d.pl?.netRevenue, note: `${d.pl?.orderCount || 0} transaksi`, to: '/reports' },
    { label: 'Kas keluar', value: d.pl?.totalCashOut, note: change(d.vsPrev?.totalCashOut || 0), to: '/expenses' },
    { label: 'Piutang', value: d.receivables?.total, note: late ? `${late} tagihan terlambat` : 'tidak ada yang terlambat', bad: late > 0, to: '/sales?status=unpaid' },
    { label: 'Berulang per bulan', value: d.mrr?.amount, note: `${d.mrr?.count || 0} langganan aktif`, to: '/subscriptions' }
  ]
})

const running = computed(() => data.value?.running || [])
const projectMoney = computed(() => {
  const value = running.value.reduce((a, p) => a + p.value, 0)
  const remaining = running.value.reduce((a, p) => a + p.remaining, 0)
  return { value, remaining, paid: value - remaining, percent: value ? Math.round(((value - remaining) / value) * 100) : 0 }
})
const paidPercent = (p) => (p.value ? Math.round(((p.value - p.remaining) / p.value) * 100) : 0)

const ACTION_LIMIT = 5
const showAllActions = ref(false)
const actions = computed(() => {
  const list = data.value?.actions || []
  return showAllActions.value ? list : list.slice(0, ACTION_LIMIT)
})
const ACTION_BADGE = { red: 'bg-red-100 text-red-600', amber: 'bg-amber-100 text-amber-700', ink: 'bg-accent-100 text-accent-700' }

const quoteParts = computed(() => {
  const q = data.value?.quotes || {}
  return [
    { key: 'draft', label: 'Draft', count: q.draft || 0, color: 'bg-ink-300' },
    { key: 'sent', label: 'Dikirim', count: q.sent || 0, color: 'bg-amber-400' },
    { key: 'deal', label: 'Deal', count: q.deal || 0, color: 'bg-green-700' },
    { key: 'lost', label: 'Batal', count: q.lost || 0, color: 'bg-red-500' }
  ]
})

const lowStock = computed(() => [
  ...(data.value?.lowMaterials || []).map((m) => ({ key: `m${m.id}`, name: m.name, to: '/materials', empty: m.stockStatus === 'empty', label: m.stockStatus === 'empty' ? 'Habis' : `${formatNumber(m.stockQuantity)} ${m.unit || ''}` })),
  ...(data.value?.lowPackaging || []).map((p) => ({ key: `p${p.id}`, name: p.name, to: '/products', empty: !p.stockQuantity, label: p.stockQuantity ? `${formatNumber(p.stockQuantity)} ${p.unit || ''}` : 'Habis' }))
])

const details = computed(() => {
  const d = data.value || {}
  return [
    { label: 'Omzet kotor', value: d.pl?.grossRevenue },
    { label: 'Modal barang', value: d.pl?.cogs },
    { label: 'Laba kotor', value: d.pl?.grossProfit, note: `margin ${d.pl?.grossProfitPercent || 0}%` },
    { label: 'Pembelian stok', value: d.purchases?.amount, note: `${d.purchases?.count || 0} transaksi` },
    { label: 'Estimasi kas', value: d.capital?.estimatedCash, note: `modal kas ${formatIDR(d.capital?.netCapital)}` },
    { label: 'Aset alat', value: d.capital?.equipmentAssets }
  ]
})
const linkClass = 'text-sm font-medium text-accent-500 hover:underline'
</script>

<template>
  <TechnicianHome v-if="isTechnician" />
  <div v-else class="space-y-3 md:space-y-4">
    <div class="hidden md:flex items-start justify-between gap-3">
      <div class="min-w-0">
        <h1 class="page-title">{{ longDate(today) }}</h1>
        <p class="text-sm text-ink-500">{{ periodLabel }}</p>
      </div>
      <div class="flex items-center gap-2 shrink-0">
        <CatalogSyncBanner />
        <RemindersBanner />
        <button class="btn-secondary !px-2.5" aria-label="Muat ulang" title="Muat ulang" :disabled="status === 'pending'" @click="refresh()">
          <ArrowPathIcon :class="status === 'pending' ? 'animate-spin' : ''" />
        </button>
        <NuxtLink to="/reports" class="btn-secondary"><ChartBarIcon />Laporan</NuxtLink>
        <CreateMenu />
      </div>
    </div>

    <DashboardSchedule
      :schedule="data?.schedule || []"
      :today="today"
      :tomorrow="tomorrow"
      :title="longDate(today)"
      :pending="status === 'pending'"
      @refresh="refresh()"
    />

    <div class="grid grid-cols-1 lg:grid-cols-3 gap-3 md:gap-4">
      <section class="panel p-4 sm:p-6 lg:col-span-2 min-w-0 flex flex-col">
        <div class="flex items-end justify-between gap-6 lg:mb-5">
          <div class="min-w-0">
            <h2 class="panel-title">Laba bersih {{ monthName }}</h2>
            <p class="mt-1 text-[2rem] leading-10 sm:text-[2.75rem] sm:leading-[3rem] font-semibold tracking-[-0.025em] tabular-nums whitespace-nowrap" :class="(data?.pl?.netProfit || 0) < 0 ? 'text-red-600' : ''">{{ formatIDR(data?.pl?.netProfit) }}</p>
            <p class="mt-2 flex flex-wrap items-center gap-2 text-sm text-ink-500">
              <span class="badge" :class="profitChange.class">{{ profitChange.text }}</span>dari periode yang sama bulan lalu
            </p>
            <p v-if="bars.length" class="mt-2 hidden xl:block text-xs text-ink-500">Grafik dalam juta rupiah</p>
          </div>
          <div v-if="bars.length" class="hidden xl:flex h-36 items-end gap-2.5 shrink-0" role="img" :aria-label="`Laba bersih dalam juta rupiah: ${bars.map((b) => `${b.label} ${b.short}`).join(', ')}`">
            <div v-for="b in bars" :key="b.key" class="flex h-full w-11 flex-col items-center justify-end text-xs text-ink-500">
              <span class="mb-1 tabular-nums" :class="b.current ? 'font-semibold text-ink-900' : ''">{{ b.short }}</span>
              <span class="block w-full min-h-0 rounded-lg" :class="b.value < 0 ? 'bg-red-200' : b.current ? 'bg-accent-500' : 'bg-accent-100'" :style="{ height: `${b.height * 0.72}%` }" />
              <span class="mt-1.5">{{ b.label }}</span>
            </div>
          </div>
        </div>
        <div class="mt-5 lg:mt-auto grid grid-cols-2 xl:grid-cols-4 gap-x-4 gap-y-4 rounded-panel bg-ink-50 p-4">
          <NuxtLink v-for="s in strip" :key="s.label" :to="s.to" class="group min-w-0">
            <span class="block text-xs text-ink-500">{{ s.label }}</span>
            <span class="block mt-0.5 text-base font-semibold tracking-tight tabular-nums truncate group-hover:underline">{{ formatIDR(s.value) }}</span>
            <span class="block text-xs" :class="s.bad ? 'text-red-600' : 'text-ink-500'">{{ s.note }}</span>
          </NuxtLink>
        </div>
      </section>

      <section class="panel p-4 sm:p-6 min-w-0">
        <h2 class="panel-title">Uang proyek berjalan</h2>
        <template v-if="projectMoney.value">
          <div class="my-4 grid place-items-center">
            <ProgressRing :percent="projectMoney.percent" :size="136" :stroke="16" :label="`${projectMoney.percent}% sudah dibayar`">
              <span><span class="block text-xl font-semibold tracking-tight">{{ projectMoney.percent }}%</span><span class="block text-xs text-ink-500">terbayar</span></span>
            </ProgressRing>
          </div>
          <dl class="space-y-2 text-sm">
            <div class="flex items-center gap-2"><span class="w-2 h-2 rounded-full bg-accent-500" /><dt class="text-ink-600">Sudah dibayar</dt><dd class="ml-auto font-semibold tabular-nums">{{ formatIDR(projectMoney.paid) }}</dd></div>
            <div class="flex items-center gap-2"><span class="w-2 h-2 rounded-full bg-ink-300" /><dt class="text-ink-600">Belum dibayar</dt><dd class="ml-auto font-semibold tabular-nums">{{ formatIDR(projectMoney.remaining) }}</dd></div>
          </dl>
        </template>
        <p v-else class="mt-2 text-sm text-ink-500">Belum ada proyek berjalan yang punya nilai.</p>
      </section>
    </div>

    <div class="grid grid-cols-1 lg:grid-cols-3 gap-3 md:gap-4">
      <section class="panel p-4 sm:p-6 lg:col-span-2 min-w-0">
        <div class="flex items-center justify-between gap-3">
          <h2 class="panel-title">Perlu tindakan</h2>
          <button v-if="(data?.actions?.length || 0) > ACTION_LIMIT" type="button" :class="linkClass" @click="showAllActions = !showAllActions">{{ showAllActions ? 'Tampilkan sedikit' : `Lihat semua (${data.actions.length})` }}</button>
        </div>
        <ul v-if="actions.length" class="mt-1 -mb-2 divide-y divide-ink-200">
          <li v-for="a in actions" :key="a.key" class="flex items-center gap-3 py-3">
            <div class="min-w-0 flex-1 md:flex md:items-center">
              <span class="block md:w-28 md:shrink-0"><span class="badge mb-1 md:mb-0" :class="ACTION_BADGE[a.tone]">{{ a.group }}</span></span>
              <span class="block min-w-0">
                <span class="block text-sm font-semibold md:truncate">{{ a.title }}</span>
                <span class="block text-xs text-ink-500 truncate">{{ a.body }}</span>
                <span v-if="a.amount != null" class="block md:hidden text-xs text-ink-500 tabular-nums">{{ formatIDR(a.amount) }}</span>
              </span>
            </div>
            <span v-if="a.amount != null" class="hidden md:block text-sm font-medium tabular-nums shrink-0">{{ formatIDR(a.amount) }}</span>
            <NuxtLink :to="a.to" class="btn-secondary shrink-0 md:min-w-[6rem]">{{ a.cta }}</NuxtLink>
          </li>
        </ul>
        <p v-else class="mt-3 flex items-center gap-2 text-sm text-ink-500"><CheckCircleIcon class="w-5 h-5 text-green-700" />Tidak ada yang perlu ditindaklanjuti.</p>
      </section>

      <div class="space-y-3 md:space-y-4 min-w-0">
        <section class="panel p-4 sm:p-6">
          <div class="flex items-center justify-between gap-3">
            <h2 class="panel-title">Penawaran bulan ini</h2>
            <NuxtLink to="/rab" :class="linkClass">Buka RAB</NuxtLink>
          </div>
          <div v-if="data?.quotes?.count" class="mt-3 flex h-4 gap-0.5" aria-hidden="true">
            <span v-for="q in quoteParts.filter((x) => x.count)" :key="q.key" class="rounded" :class="q.color" :style="{ flex: q.count }" />
          </div>
          <dl class="mt-3 grid grid-cols-4 gap-2">
            <div v-for="q in quoteParts" :key="q.key" class="flex flex-col-reverse">
              <dt class="flex items-center gap-1 text-xs text-ink-500"><span class="w-1.5 h-1.5 rounded-full" :class="q.color" />{{ q.label }}</dt>
              <dd class="font-semibold tabular-nums">{{ q.count }}</dd>
            </div>
          </dl>
          <p class="mt-3 text-xs text-ink-500">Nilai RAB {{ formatIDR(data?.quotes?.rabValue) }}<template v-if="data?.quotes?.dealRate != null">, {{ data.quotes.dealRate }}% jadi deal</template></p>
        </section>

        <section class="panel p-4 sm:p-6">
          <div class="flex items-center justify-between gap-3">
            <h2 class="panel-title">Stok menipis</h2>
            <NuxtLink to="/purchases" :class="linkClass">Beli</NuxtLink>
          </div>
          <ul v-if="lowStock.length" class="mt-2 -mb-1">
            <li v-for="s in lowStock.slice(0, 5)" :key="s.key">
              <NuxtLink :to="s.to" class="flex items-center justify-between gap-2 py-1.5 text-sm hover:underline">
                <span class="truncate">{{ s.name }}</span>
                <span class="badge shrink-0 tabular-nums" :class="s.empty ? 'bg-red-100 text-red-600' : 'bg-amber-100 text-amber-700'">{{ s.label }}</span>
              </NuxtLink>
            </li>
          </ul>
          <p v-if="lowStock.length > 5" class="mt-2 text-xs text-ink-500">{{ lowStock.length - 5 }} barang lain</p>
          <p v-if="!lowStock.length" class="mt-2 text-sm text-ink-500">Semua stok aman.</p>
        </section>
      </div>
    </div>

    <section>
      <div class="flex items-center justify-between gap-3 px-1 py-1.5">
        <h2 class="panel-title">Proyek berjalan</h2>
        <div class="flex gap-4"><NuxtLink to="/projects" :class="linkClass">CCTV</NuxtLink><NuxtLink to="/system-projects" :class="linkClass">Sistem</NuxtLink></div>
      </div>
      <div v-if="running.length" class="mt-1 grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-4 gap-3 md:gap-4">
        <NuxtLink v-for="p in running" :key="p.key" :to="p.to" class="panel p-4 flex items-center gap-3 min-w-0 hover:border-ink-300">
          <ProgressRing :percent="paidPercent(p)" :size="48" :stroke="7" :label="`${paidPercent(p)}% sudah dibayar`" />
          <span class="min-w-0">
            <span class="block text-sm font-semibold truncate">{{ p.name }}</span>
            <span class="block text-xs text-ink-500 truncate">{{ p.customer || p.type }}<template v-if="p.progress != null">, modul {{ p.progress }}%</template></span>
            <span class="block text-xs font-medium tabular-nums" :class="p.value && p.remaining === p.value ? 'text-red-600' : 'text-ink-700'">{{ !p.value ? 'Nilai belum diisi' : p.remaining === p.value ? `Belum dibayar, ${formatIDR(p.value)}` : p.remaining ? `Sisa ${formatIDR(p.remaining)}` : 'Lunas' }}</span>
          </span>
        </NuxtLink>
      </div>
      <p v-else class="panel mt-1 p-4 text-sm text-ink-500">Tidak ada proyek yang sedang berjalan.</p>
    </section>

    <section class="panel p-4 sm:p-6">
      <div class="flex items-center justify-between gap-3">
        <h2 class="panel-title">Rincian bulan ini</h2>
        <NuxtLink to="/reports" :class="linkClass">Laporan lengkap</NuxtLink>
      </div>
      <dl class="mt-3 grid grid-cols-2 sm:grid-cols-3 xl:grid-cols-6 gap-4">
        <div v-for="d in details" :key="d.label" class="min-w-0">
          <dt class="text-xs text-ink-500">{{ d.label }}</dt>
          <dd class="mt-0.5 font-semibold tracking-tight tabular-nums truncate" :class="(d.value || 0) < 0 ? 'text-red-600' : ''">{{ formatIDR(d.value) }}</dd>
          <dd v-if="d.note" class="text-xs text-ink-500 truncate">{{ d.note }}</dd>
        </div>
      </dl>
    </section>
  </div>
</template>
