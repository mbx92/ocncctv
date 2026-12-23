<script setup>
import { PrinterIcon } from '@heroicons/vue/24/outline'
import { plainText, shortDate } from '~/utils/dateText.js'
import { monthName, periodNote, reportRange, rangeText } from '~/utils/period.js'

const TABS = [
  { key: 'laba-rugi', label: 'Laba rugi' },
  { key: 'grafik', label: 'Grafik' },
  { key: 'proyek', label: 'Per proyek' },
  { key: 'pengeluaran', label: 'Pengeluaran' },
  { key: 'bulanan', label: 'Tren bulanan' }
]
const PERIODS = [
  { key: 'month', label: 'Bulan ini' },
  { key: '30', label: '30 hari' },
  { key: 'year', label: 'Tahun ini' },
  { key: 'range', label: 'Pilih tanggal' }
]

const route = useRoute()
const router = useRouter()
const today = todayStr()
const tab = ref(TABS.some((t) => t.key === route.query.tab) ? route.query.tab : TABS[0].key)
const period = ref('month')
const filters = ref(reportRange('month', today))
// Grafik dan tren selalu 12 bulan terakhir, jadi pilihan tanggal tidak berlaku.
const yearly = computed(() => tab.value === 'grafik' || tab.value === 'bulanan')

const tabBar = ref(null)
function setTab(key) {
  tab.value = key
  router.replace({ query: { ...route.query, tab: key } })
}
function showActiveTab() {
  const bar = tabBar.value
  const el = bar?.querySelector('[aria-pressed="true"]')
  if (el) bar.scrollLeft = el.offsetLeft - (bar.clientWidth - el.offsetWidth) / 2
}
watch(tab, () => nextTick(showActiveTab))
onMounted(showActiveTab)
function setPeriod(key) {
  period.value = key
  if (key !== 'range') filters.value = reportRange(key, today)
}

const query = computed(() => Object.fromEntries(Object.entries(filters.value).filter(([, v]) => v)))
const [{ data: summary, error: summaryError }, { data: byProduct, error: productError }, { data: byExpense, error: expenseError }, { data: monthly, error: monthlyError }] = await Promise.all([
  useFetch('/api/reports/summary', { query }),
  useFetch('/api/reports/products', { query }),
  useFetch('/api/reports/expenses', { query }),
  useFetch('/api/reports/monthly', { query: { months: 12 } })
])
const failed = computed(() => (yearly.value ? monthlyError.value : summaryError.value || productError.value || expenseError.value))

const subtitle = computed(() => (yearly.value ? '12 bulan terakhir' : rangeText(filters.value.dateFrom, filters.value.dateTo)))
const minus = (v) => (v ? `- ${formatIDR(v)}` : formatIDR(0))

// Laba rugi: rincian, lalu jumlahnya di baris tebal.
const plGroups = computed(() => {
  const s = summary.value || {}
  const services = [
    { label: 'Termin Proyek Sistem', value: s.systemRevenue },
    { label: 'Langganan', value: s.subscriptionRevenue },
    { label: 'Hasil investasi sistem', value: s.investmentRevenue }
  ].filter((r) => r.value)
  const income = [
    { label: services.length ? 'Penjualan dan proyek CCTV' : 'Penjualan kotor', value: formatIDR(s.salesGrossRevenue) },
    ...services.map((r) => ({ ...r, value: formatIDR(r.value) }))
  ]
  if (s.discounts) income.push({ label: 'Diskon', value: minus(s.discounts) })
  const costs = (byExpense.value?.categories || []).filter((c) => c.operating).map((c) => ({ label: c.name, value: minus(c.amount) }))
  return [
    { rows: income, label: 'Pendapatan bersih', total: s.netRevenue },
    { rows: [{ label: 'Modal barang dan jasa', value: minus(s.cogs) }], label: 'Laba kotor', total: s.grossProfit, note: `${s.grossProfitPercent || 0}% dari pendapatan bersih` },
    { rows: costs.length ? costs : [{ label: 'Biaya operasional', value: formatIDR(0) }], label: 'Laba bersih', total: s.netProfit, note: `${s.netProfitPercent || 0}% dari pendapatan bersih` }
  ]
})
const receivedPercent = computed(() => (summary.value?.netRevenue ? Math.round((summary.value.received / summary.value.netRevenue) * 100) : 0))
const activityNote = computed(() => {
  const s = summary.value || {}
  return [`${formatNumber(s.orderCount)} transaksi`, s.servicePaymentCount ? `${s.servicePaymentCount} pembayaran sistem dan langganan` : ''].filter(Boolean).join(', ')
})
// Pembelian barang, alat, dan pengeluaran pribadi memotong kas tapi bukan biaya di laba rugi.
const cashOnly = computed(() => (byExpense.value?.categories || []).filter((c) => !c.operating))

const projects = computed(() => byProduct.value || [])
const projectLink = (r) => (r.customOrderId ? `/rab/${r.customOrderId}` : r.productId ? `/projects/${r.productId}` : null)
const projectNote = (r) => [r.customerName, r.orders > 1 ? `${r.orders} transaksi, rata-rata ${formatIDR(r.avgSalePrice)}` : ''].filter(Boolean).join(', ')
const serviceRevenue = computed(() => (summary.value?.netRevenue || 0) - projects.value.reduce((a, r) => a + r.netRevenue, 0))
const productPager = usePagination(projects, 10)

const expenses = computed(() => byExpense.value?.entries || [])
const expensePager = usePagination(expenses, 10)
watch(query, () => {
  productPager.reset()
  expensePager.reset()
})

const months = computed(() => (monthly.value || []).map((m) => ({ ...m, key: m.month, name: monthName(m.month), revenue: m.netRevenue, profit: m.netProfit })))
const monthsNewestFirst = computed(() => [...months.value].reverse())
const yearCards = computed(() => {
  // Rata-rata dihitung sejak bulan pertama yang ada catatannya.
  const first = months.value.findIndex((m) => m.revenue || m.cogs || m.operatingExpenses)
  const active = first < 0 ? [] : months.value.slice(first)
  const revenue = active.reduce((a, m) => a + m.revenue, 0)
  const profit = active.reduce((a, m) => a + m.profit, 0)
  const best = active.reduce((a, m) => (!a || m.revenue > a.revenue ? m : a), null)
  return [
    { label: 'Rata-rata pendapatan', value: formatIDR(active.length ? Math.round(revenue / active.length) : 0), note: active.length < 12 ? `per bulan, ${active.length} bulan tercatat` : 'per bulan' },
    { label: 'Bulan terbaik', value: best?.revenue ? best.name : '–', note: best?.revenue ? formatIDR(best.revenue) : 'Belum ada pendapatan', tone: best?.revenue ? 'text-green-600' : '' },
    { label: 'Laba bersih 12 bulan', value: formatIDR(profit), note: `margin ${revenue ? Math.round((profit / revenue) * 100) : 0}%`, tone: profit < 0 ? 'text-red-600' : '' }
  ]
})

const loss = (v) => ((v || 0) < 0 ? 'text-red-600' : '')

// Cetak tab yang terbuka, dengan semua barisnya.
async function printReport() {
  const sizes = [productPager.pageSize.value, expensePager.pageSize.value]
  const pages = [productPager.page.value, expensePager.page.value]
  productPager.pageSize.value = Math.max(projects.value.length, 1)
  expensePager.pageSize.value = Math.max(expenses.value.length, 1)
  productPager.reset()
  expensePager.reset()
  await nextTick()
  window.print()
  ;[productPager.pageSize.value, expensePager.pageSize.value] = sizes
  ;[productPager.page.value, expensePager.page.value] = pages
}
</script>

<template>
  <div class="report space-y-3 md:space-y-4">
    <div class="flex items-start justify-between gap-3">
      <div class="min-w-0">
        <h1 class="page-title">Laporan<span class="hidden print:inline">{{ ` ${TABS.find((t) => t.key === tab).label.toLowerCase()}` }}</span></h1>
        <p class="mt-0.5 text-sm text-ink-500">{{ subtitle }}</p>
      </div>
      <button type="button" class="btn-secondary shrink-0 print:!hidden" @click="printReport"><PrinterIcon />Cetak<span class="hidden sm:inline -ml-1">atau simpan PDF</span></button>
    </div>

    <div class="flex flex-col-reverse gap-3 lg:flex-row lg:items-center lg:justify-between print:hidden">
      <div ref="tabBar" class="tab-bar relative" role="group" aria-label="Jenis laporan">
        <button v-for="t in TABS" :key="t.key" type="button" class="tab" :class="tab === t.key ? 'tab--active' : ''" :aria-pressed="tab === t.key" @click="setTab(t.key)">{{ t.label }}</button>
      </div>
      <div v-if="!yearly" class="tab-bar" role="group" aria-label="Periode">
        <button v-for="p in PERIODS" :key="p.key" type="button" class="tab max-sm:!px-2.5" :class="period === p.key ? 'tab--active' : ''" :aria-pressed="period === p.key" @click="setPeriod(p.key)">{{ p.label }}</button>
      </div>
    </div>
    <div v-if="period === 'range' && !yearly" class="grid max-w-md grid-cols-2 gap-2 lg:ml-auto print:hidden">
      <div class="date-field"><label class="label">Dari</label><DateInput v-model="filters.dateFrom" /></div>
      <div class="date-field"><label class="label">Sampai</label><DateInput v-model="filters.dateTo" /></div>
    </div>

    <p v-if="failed" class="panel px-4 py-10 text-center text-sm text-red-600">Laporan gagal dimuat. Ubah tanggal atau muat ulang halaman.</p>

    <!-- Laba rugi -->
    <div v-else-if="tab === 'laba-rugi'" class="grid grid-cols-1 items-start gap-3 md:gap-4 xl:grid-cols-[minmax(0,1fr)_22.5rem] print:!block print:space-y-4">
      <section class="panel min-w-0 p-5">
        <div class="flex flex-wrap items-baseline justify-between gap-x-3">
          <h2 class="panel-title">Laba rugi</h2>
          <p class="text-xs text-ink-500">{{ activityNote }}</p>
        </div>
        <dl class="text-sm">
          <div v-for="g in plGroups" :key="g.label" class="border-b border-ink-200 pb-3 pt-3.5 last:border-0 last:pb-0">
            <div v-for="r in g.rows" :key="r.label" class="flex items-baseline justify-between gap-3 py-1.5">
              <dt class="min-w-0 text-ink-500">{{ r.label }}</dt><dd class="shrink-0 font-medium">{{ r.value }}</dd>
            </div>
            <div class="flex items-baseline justify-between gap-3 pt-2.5">
              <dt class="min-w-0 font-semibold">{{ g.label }}<span v-if="g.note" class="block text-xs font-normal text-ink-500">{{ g.note }}</span></dt>
              <dd class="shrink-0 text-lg font-semibold tracking-[-0.01em]" :class="loss(g.total)">{{ formatIDR(g.total) }}</dd>
            </div>
          </div>
        </dl>
      </section>

      <aside class="grid min-w-0 grid-cols-1 items-start gap-3 md:grid-cols-2 md:gap-4 xl:grid-cols-1 print:!grid-cols-2">
        <section class="panel-dark flex items-center gap-5 p-5" aria-label="Margin dan uang diterima">
          <DualRing :outer="receivedPercent" :inner="summary?.netProfitPercent" :size="144" :label="`${receivedPercent}% pendapatan sudah diterima, margin laba ${summary?.netProfitPercent || 0}%`">
            <p class="text-xl font-semibold leading-6">{{ summary?.netProfitPercent || 0 }}%</p>
            <p class="text-xs text-ink-300">margin</p>
          </DualRing>
          <dl class="min-w-0 space-y-3">
            <div>
              <dt class="flex items-center gap-1.5 text-xs text-ink-300"><span class="h-2 w-2 rounded-full bg-emerald-400"></span>{{ (summary?.netProfit || 0) < 0 ? 'Rugi bersih' : 'Laba bersih' }}</dt>
              <dd class="font-semibold" :class="(summary?.netProfit || 0) < 0 ? 'text-red-400' : ''">{{ formatIDR(summary?.netProfit) }}</dd>
            </div>
            <div>
              <dt class="flex items-center gap-1.5 text-xs text-ink-300"><span class="h-2 w-2 rounded-full bg-accent-400"></span>Sudah diterima</dt>
              <dd class="font-semibold">{{ formatIDR(summary?.received) }}</dd>
              <dd class="text-xs text-ink-300">{{ receivedPercent }}% dari pendapatan</dd>
            </div>
          </dl>
        </section>

        <section class="panel p-5">
          <div class="flex items-baseline justify-between gap-3">
            <h2 class="panel-title">Kas keluar</h2>
            <button type="button" class="link-action" aria-label="Lihat rincian pengeluaran" @click="setTab('pengeluaran')">{{ formatIDR(byExpense?.total) }}</button>
          </div>
          <CategoryBars v-if="byExpense?.categories?.length" :items="byExpense.categories" class="mt-4" />
          <p v-else class="mt-2 text-sm text-ink-500">Belum ada pengeluaran.</p>
          <p v-if="cashOnly.length" class="mt-4 text-xs text-ink-500">{{ cashOnly.map((c) => c.name).join(', ') }} memotong kas, tapi tidak dihitung sebagai biaya di laba rugi. Modal barang sudah masuk lewat penjualannya.</p>
        </section>
      </aside>
    </div>

    <!-- Grafik -->
    <template v-else-if="tab === 'grafik'">
      <section class="panel p-5">
        <h2 class="panel-title mb-2">Pendapatan dan laba bersih<span class="hidden sm:inline">, juta rupiah</span></h2>
        <ReportYearChart :months="months" />
      </section>
      <StatStrip :cards="yearCards" />
    </template>

    <!-- Per proyek -->
    <template v-else-if="tab === 'proyek'">
      <p v-if="!projects.length" class="panel px-4 py-10 text-center text-sm text-ink-500">Tidak ada penjualan pada tanggal ini.</p>
      <div v-else class="panel overflow-hidden">
        <div class="hidden md:block overflow-x-auto">
          <table class="table-std table-roomy">
            <thead>
              <tr><th>Proyek</th><th class="text-right">Pendapatan</th><th class="text-right">Modal</th><th class="text-right">Margin</th><th class="text-right">Laba</th></tr>
            </thead>
            <tbody>
              <tr v-for="r in productPager.paged.value" :key="`${r.customOrderId}-${r.productId}`">
                <td class="min-w-[12rem]">
                  <NuxtLink v-if="projectLink(r)" :to="projectLink(r)" class="font-medium break-words hover:text-accent-500">{{ plainText(r.productName) }}</NuxtLink>
                  <p v-else class="font-medium break-words">{{ plainText(r.productName) }}</p>
                  <p class="text-xs text-ink-500">{{ projectNote(r) }}</p>
                </td>
                <td class="num">{{ formatIDR(r.netRevenue) }}</td>
                <td class="num">{{ formatIDR(r.totalHpp) }}</td>
                <td class="num" :class="loss(r.netMargin)">{{ r.netMarginPercent }}%</td>
                <td class="num font-medium" :class="loss(r.netMargin)">{{ formatIDR(r.netMargin) }}</td>
              </tr>
            </tbody>
          </table>
        </div>
        <ul class="md:hidden divide-y divide-ink-200 px-4">
          <li v-for="r in productPager.paged.value" :key="`${r.customOrderId}-${r.productId}`" class="relative py-3.5">
            <div class="flex items-start justify-between gap-3">
              <NuxtLink v-if="projectLink(r)" :to="projectLink(r)" class="min-w-0 text-sm font-semibold break-words after:absolute after:inset-0">{{ plainText(r.productName) }}</NuxtLink>
              <p v-else class="min-w-0 text-sm font-semibold break-words">{{ plainText(r.productName) }}</p>
              <p class="shrink-0 text-sm font-semibold" :class="loss(r.netMargin)">{{ formatIDR(r.netMargin) }}</p>
            </div>
            <p v-if="projectNote(r)" class="text-xs text-ink-500">{{ projectNote(r) }}</p>
            <p class="mt-1 text-xs text-ink-600">{{ `Pendapatan ${formatIDR(r.netRevenue)} / Modal ${formatIDR(r.totalHpp)} / Margin ${r.netMarginPercent}%` }}</p>
          </li>
        </ul>
        <AppPagination v-model:page="productPager.page.value" v-model:page-size="productPager.pageSize.value" class="print:!hidden" :total-pages="productPager.totalPages.value" :total="productPager.total.value" :range-start="productPager.rangeStart.value" :range-end="productPager.rangeEnd.value" />
      </div>
      <p v-if="serviceRevenue > 0" class="px-1 text-sm text-ink-500">Termin Proyek Sistem, langganan, dan hasil investasi {{ formatIDR(serviceRevenue) }} tidak masuk daftar ini.</p>
    </template>

    <!-- Pengeluaran -->
    <div v-else-if="tab === 'pengeluaran'" class="grid grid-cols-1 items-start gap-3 md:gap-4 xl:grid-cols-[minmax(0,1fr)_22.5rem] print:!block print:space-y-4">
      <p v-if="!expenses.length" class="panel px-4 py-10 text-center text-sm text-ink-500">Tidak ada pengeluaran pada tanggal ini.</p>
      <div v-else class="panel min-w-0 overflow-hidden">
        <div class="hidden md:block overflow-x-auto">
          <table class="table-std table-roomy">
            <thead>
              <tr><th>Pengeluaran</th><th>Tanggal</th><th>Kategori</th><th class="text-right">Jumlah</th></tr>
            </thead>
            <tbody>
              <tr v-for="e in expensePager.paged.value" :key="e.id">
                <td class="min-w-[12rem] font-medium break-words">{{ plainText(e.description) }}</td>
                <td class="whitespace-nowrap">{{ shortDate(e.date, today) }}</td>
                <td>{{ e.categoryName }}</td>
                <td class="num font-medium">{{ formatIDR(e.amount) }}</td>
              </tr>
            </tbody>
          </table>
        </div>
        <ul class="md:hidden divide-y divide-ink-200 px-4">
          <li v-for="e in expensePager.paged.value" :key="e.id" class="py-3.5">
            <div class="flex items-start justify-between gap-3">
              <p class="min-w-0 text-sm font-semibold break-words">{{ plainText(e.description) }}</p>
              <p class="shrink-0 text-sm font-semibold">{{ formatIDR(e.amount) }}</p>
            </div>
            <p class="mt-1 text-xs text-ink-600">{{ shortDate(e.date, today) }} / {{ e.categoryName }}</p>
          </li>
        </ul>
        <AppPagination v-model:page="expensePager.page.value" v-model:page-size="expensePager.pageSize.value" class="print:!hidden" :total-pages="expensePager.totalPages.value" :total="expensePager.total.value" :range-start="expensePager.rangeStart.value" :range-end="expensePager.rangeEnd.value" />
      </div>
      <section class="panel p-5 break-inside-avoid" aria-label="Total pengeluaran">
        <p class="text-2xl font-semibold tracking-[-0.02em]">{{ formatIDR(byExpense?.total) }}</p>
        <p class="text-xs text-ink-500">Total {{ periodNote(period) }}, {{ byExpense?.entryCount || 0 }} catatan</p>
        <CategoryBars v-if="byExpense?.categories?.length" :items="byExpense.categories" class="mt-4" />
      </section>
    </div>

    <!-- Tren bulanan -->
    <div v-else class="panel overflow-hidden">
      <div class="hidden md:block overflow-x-auto">
        <table class="table-std table-roomy">
          <thead>
            <tr><th>Bulan</th><th class="text-right">Pendapatan</th><th class="text-right">Modal</th><th class="text-right">Operasional</th><th class="text-right">Margin</th><th class="text-right">Laba bersih</th></tr>
          </thead>
          <tbody>
            <tr v-for="m in monthsNewestFirst" :key="m.key">
              <td class="whitespace-nowrap font-medium">{{ m.name }}</td>
              <td class="num">{{ formatIDR(m.revenue) }}</td>
              <td class="num">{{ formatIDR(m.cogs) }}</td>
              <td class="num">{{ formatIDR(m.operatingExpenses) }}</td>
              <td class="num" :class="m.revenue ? loss(m.profit) : 'text-ink-500'">{{ m.revenue ? `${m.netProfitPercent}%` : '–' }}</td>
              <td class="num font-medium" :class="loss(m.profit)">{{ formatIDR(m.profit) }}</td>
            </tr>
          </tbody>
        </table>
      </div>
      <ul class="md:hidden divide-y divide-ink-200 px-4">
        <li v-for="m in monthsNewestFirst" :key="m.key" class="py-3.5">
          <div class="flex items-start justify-between gap-3 text-sm font-semibold"><p>{{ m.name }}</p><p class="shrink-0" :class="loss(m.profit)">{{ formatIDR(m.profit) }}</p></div>
          <p class="mt-1 text-xs text-ink-600">{{ [`Pendapatan ${formatIDR(m.revenue)}`, m.cogs ? `Modal ${formatIDR(m.cogs)}` : '', m.operatingExpenses ? `Operasional ${formatIDR(m.operatingExpenses)}` : '', m.revenue ? `Margin ${m.netProfitPercent}%` : ''].filter(Boolean).join(' / ') }}</p>
        </li>
      </ul>
    </div>
  </div>
</template>

<style scoped>
/* Warna panel dan batang tetap ikut tercetak. */
.report {
  print-color-adjust: exact;
  -webkit-print-color-adjust: exact;
}
</style>
