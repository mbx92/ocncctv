<script setup>
import { plainText, shortDate } from '~/utils/dateText.js'
import { REPORT_TABS as TABS, profitLossLines } from '~/utils/profitLoss.js'
import { balanceDate, longDate, monthName, periodLine, periodNote, rangeText, reportRange } from '~/utils/period.js'
import { chartMonths, chartSpanText, chartTotals } from '~/utils/reportChart.js'

// only: pilihan yang hanya ada di satu ukuran layar. Di HP tanggalnya baru terbuka lewat "Pilih".
const PERIODS = [
  { key: 'month', label: 'Bulan ini' },
  { key: 'last', label: 'Bulan lalu' },
  { key: '30', label: '30 hari', only: 'max-sm:hidden' },
  { key: 'year', label: 'Tahun ini' },
  { key: 'lastyear', label: 'Tahun lalu' },
  { key: 'range', label: 'Pilih', only: 'sm:hidden' }
]
const BALANCE_PERIODS = [
  { key: 'today', label: 'Hari ini' },
  { key: 'last', label: 'Akhir bulan lalu' },
  { key: 'lastyear', label: 'Akhir tahun lalu' }
]

const route = useRoute()
const router = useRouter()
const today = todayStr()
const tab = ref(TABS.some((t) => t.key === route.query.tab) ? route.query.tab : TABS[0].key)
const period = ref('month')
const filters = ref(reportRange('month', today))
// Grafik dan tren memakai bulan tetap, neraca memakai satu tanggal.
const yearly = computed(() => tab.value === 'grafik' || tab.value === 'bulanan')
const ranged = computed(() => !yearly.value && tab.value !== 'neraca')
const balanceOn = ref(today)
// Di bulan Januari akhir bulan lalu sama dengan akhir tahun lalu, jadi pilihannya diingat sendiri.
const balancePeriod = ref('today')
function setBalance(key, date = balanceDate(key, today)) {
  balancePeriod.value = key
  balanceOn.value = date
}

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
function setDate(key, value) {
  filters.value = { ...filters.value, [key]: value }
  period.value = 'range'
}

const query = computed(() => Object.fromEntries(Object.entries(filters.value).filter(([, v]) => v)))
const balanceQuery = computed(() => ({ date: balanceOn.value || today }))
const [{ data: summary, error: summaryError }, { data: byProduct, error: productError }, { data: byExpense, error: expenseError }, { data: monthly, error: monthlyError }, { data: balance, error: balanceError }] = await Promise.all([
  useFetch('/api/reports/summary', { query }),
  useFetch('/api/reports/products', { query }),
  useFetch('/api/reports/expenses', { query }),
  // 13 bulan: grafik melewati bulan berjalan.
  useFetch('/api/reports/monthly', { query: { months: 13 } }),
  useFetch('/api/reports/balance', { query: balanceQuery })
])
const failed = computed(() => {
  if (tab.value === 'neraca') return balanceError.value
  return yearly.value ? monthlyError.value : summaryError.value || productError.value || expenseError.value
})

const subtitle = computed(() => {
  if (tab.value === 'laba-rugi') return 'Pendapatan dikurangi modal dan biaya pada periode terpilih'
  if (tab.value === 'neraca') return 'Posisi aset, kewajiban, dan modal pada satu tanggal'
  if (tab.value === 'grafik') return chartSpanText(lineMonths.value)
  return tab.value === 'bulanan' ? '12 bulan terakhir' : rangeText(filters.value.dateFrom, filters.value.dateTo)
})
const plLines = computed(() => profitLossLines(summary.value, byExpense.value?.categories))
const plCards = computed(() => {
  const s = summary.value || {}
  const received = s.netRevenue ? Math.round((s.received / s.netRevenue) * 100) : 0
  return [
    { label: 'Pendapatan', value: formatIDR(s.netRevenue), note: [`${formatNumber(s.orderCount)} penjualan`, s.servicePaymentCount ? `${s.servicePaymentCount} ${s.subscriptionRevenue || s.investmentRevenue ? 'pembayaran sistem dan langganan' : 'termin'}` : ''].filter(Boolean).join(', ') },
    { label: s.netProfit < 0 ? 'Rugi bersih' : 'Laba bersih', value: formatIDR(s.netProfit), note: `margin ${s.netProfitPercent || 0}%`, tone: loss(s.netProfit) },
    { label: 'Sudah diterima', value: formatIDR(s.received), note: `${received}% dari pendapatan` },
    { label: 'Kas keluar', value: formatIDR(byExpense.value?.total), note: `${formatNumber(byExpense.value?.entryCount)} catatan pengeluaran`, onClick: () => setTab('pengeluaran') }
  ]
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

const months = computed(() => (monthly.value || []).slice(-12).map((m) => ({ ...m, key: m.month, name: monthName(m.month), revenue: m.netRevenue, profit: m.netProfit })))
const monthsNewestFirst = computed(() => [...months.value].reverse())
const lineMonths = computed(() => chartMonths(monthly.value, today))
const yearCards = computed(() => {
  const { average, best, profit, margin } = chartTotals(lineMonths.value)
  return [
    { label: 'Rata-rata pendapatan', value: formatIDR(average), note: lineMonths.value.length < 12 ? `per bulan, ${lineMonths.value.length} bulan tercatat` : 'per bulan' },
    { label: 'Bulan terbaik', value: best ? monthName(best.month) : '–', note: best ? formatIDR(best.netRevenue) : 'Belum ada pendapatan' },
    { label: 'Laba bersih', value: formatIDR(profit), note: `margin ${margin}%`, tone: loss(profit) }
  ]
})

const loss = (v) => ((v || 0) < 0 ? 'text-red-600' : '')

// Berkas dibuat server dari tab yang terbuka, dengan semua barisnya.
const { busy, download } = useDownload()
function downloadReport(format) {
  const params = new URLSearchParams({ tab: tab.value, ...(ranged.value ? query.value : tab.value === 'neraca' ? balanceQuery.value : {}) })
  const date = tab.value === 'neraca' ? balanceQuery.value.date : (ranged.value && filters.value.dateTo) || today
  download(`/api/reports/${format}?${params}`, `Laporan-${tab.value}-${date}.${format === 'excel' ? 'xlsx' : 'pdf'}`)
}
</script>

<template>
  <div class="report space-y-3 md:space-y-4">
    <div class="flex items-center justify-between gap-3 sm:items-start">
      <div class="min-w-0">
        <h1 class="page-title">Laporan</h1>
        <p class="mt-0.5 text-sm text-ink-500 max-sm:hidden">{{ subtitle }}</p>
      </div>
      <div class="flex shrink-0 gap-2 print:hidden">
        <button type="button" class="btn-secondary" aria-label="Unduh PDF" :disabled="busy" @click="downloadReport('pdf')">PDF</button>
        <button type="button" class="btn-secondary" aria-label="Unduh Excel" :disabled="busy" @click="downloadReport('excel')">Excel</button>
      </div>
    </div>

    <div ref="tabBar" class="tab-bar relative print:hidden" role="group" aria-label="Jenis laporan">
      <button v-for="t in TABS" :key="t.key" type="button" class="tab" :class="tab === t.key ? 'tab--active' : ''" :aria-pressed="tab === t.key" @click="setTab(t.key)">{{ t.label }}</button>
    </div>

    <div v-if="ranged" class="flex flex-col-reverse gap-3 sm:flex-row sm:flex-wrap sm:items-center print:hidden">
      <div class="grid grid-cols-1 items-center gap-2 sm:grid-cols-[13rem_auto_13rem]" :class="period === 'range' ? '' : 'max-sm:hidden'" role="group" aria-label="Tanggal">
        <DateInput :model-value="filters.dateFrom" placeholder="Dari" @update:model-value="setDate('dateFrom', $event)" />
        <span class="text-sm text-ink-500 max-sm:hidden">s/d</span>
        <DateInput :model-value="filters.dateTo" placeholder="Sampai" @update:model-value="setDate('dateTo', $event)" />
      </div>
      <div class="tab-bar" role="group" aria-label="Periode">
        <button v-for="p in PERIODS" :key="p.key" type="button" class="tab max-sm:!px-2" :class="[period === p.key ? 'tab--active' : '', p.only]" :aria-pressed="period === p.key" @click="setPeriod(p.key)">{{ p.label }}</button>
      </div>
    </div>
    <div v-else-if="tab === 'neraca'" class="flex flex-col gap-3 sm:flex-row sm:flex-wrap sm:items-center print:hidden">
      <div class="flex items-center gap-2" role="group" aria-label="Per tanggal">
        <span class="shrink-0 text-sm text-ink-500">Per tanggal</span>
        <div class="min-w-0 flex-1 sm:w-[11rem] sm:flex-none"><DateInput :model-value="balanceOn" required :max="today" @update:model-value="setBalance('', $event)" /></div>
      </div>
      <div class="tab-bar" role="group" aria-label="Pilihan tanggal">
        <button v-for="p in BALANCE_PERIODS" :key="p.key" type="button" class="tab" :class="balancePeriod === p.key ? 'tab--active' : ''" :aria-pressed="balancePeriod === p.key" @click="setBalance(p.key)">{{ p.label }}</button>
      </div>
    </div>

    <p v-if="failed" class="panel px-4 py-10 text-center text-sm text-red-600">Laporan gagal dimuat. Ubah tanggal atau muat ulang halaman.</p>

    <!-- Laba rugi -->
    <template v-else-if="tab === 'laba-rugi'">
      <ReportCards :cards="plCards" class="max-sm:hidden" />
      <ReportPaper title="Laporan Laba Rugi" :subtitle="periodLine(filters.dateFrom, filters.dateTo)">
        <StatementLines :lines="plLines" label="Laba rugi" />
      </ReportPaper>
    </template>

    <!-- Neraca -->
    <template v-else-if="tab === 'neraca'">
      <ReportPaper v-if="balance" title="Neraca" :subtitle="`Per ${longDate(balance.date)}`">
        <div class="grid grid-cols-1 items-start gap-6 lg:grid-cols-2 lg:gap-10">
          <StatementLines :lines="balance.assets" label="Aset" />
          <StatementLines :lines="balance.claims" label="Kewajiban dan modal" />
        </div>
      </ReportPaper>
      <p class="px-1 text-xs leading-5 text-ink-500">{{ balance?.notes.join(' ') }}</p>
    </template>

    <!-- Grafik -->
    <template v-else-if="tab === 'grafik'">
      <p v-if="!lineMonths.length" class="panel px-4 py-10 text-center text-sm text-ink-500">Grafik muncul setelah bulan pertama selesai.</p>
      <template v-else>
        <section class="panel p-4 sm:p-6">
          <h2 class="panel-title mb-3">Pendapatan dan laba<span class="hidden sm:inline"> bersih</span>, juta rupiah</h2>
          <ReportYearChart :months="lineMonths" />
        </section>
        <ReportCards :cards="yearCards" />
      </template>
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
        <p v-if="cashOnly.length" class="mt-4 text-xs text-ink-500">{{ cashOnly.map((c) => c.name).join(', ') }} memotong kas, tapi tidak dihitung sebagai biaya di laba rugi. Modal barang sudah masuk lewat penjualannya.</p>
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
