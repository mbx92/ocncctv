<script setup>
import { CheckIcon, CodeBracketSquareIcon, MagnifyingGlassIcon, PlusIcon, Squares2X2Icon } from '@heroicons/vue/24/outline'
import { SYSTEM_PROJECT_STAGES, SYSTEM_PROJECT_CLOSED_STAGES, systemStageLabel, systemStageBadge } from '~/utils/systemQuote.js'
import { monthlyEquivalent } from '~/utils/subscriptions.js'
import { BUSINESS_MODELS, INVESTMENT_STAGES } from '~/utils/systemInvestment.js'
import { plainText, shortDate } from '~/utils/dateText.js'

useHead({ title: 'Proyek Sistem' })

const route = useRoute()
const router = useRouter()
const { data: projects } = await useFetch('/api/system-projects', { default: () => [] })
const { data: subscriptions } = await useFetch('/api/subscriptions', { default: () => [] })

const today = todayStr()
const stageFilter = ref('all')
const clientFilter = ref('')
const search = ref('')
const view = computed({
  get: () => (route.query.view === 'daftar' ? 'daftar' : 'papan'),
  set: (v) => router.replace({ query: { ...route.query, view: v === 'daftar' ? 'daftar' : undefined } })
})

const OPEN_PIPELINE = ['prospect', 'quote']
const RUNNING = ['deal', 'development', 'uat', 'handover']

function stageLabelOf(p) {
  if (p.investment) return INVESTMENT_STAGES.find((s) => s.value === p.stage)?.label || systemStageLabel(p.stage)
  return systemStageLabel(p.stage)
}

function projectValue(p) {
  if (p.investment) return p.investment.cashInvested
  if (p.contract) return p.contract.value
  return p.latestQuote?.total ?? p.estimatedValue ?? 0
}

function valueNote(p) {
  if (p.investment) return 'modal kas'
  if (p.contract) return p.contract.crTotal ? `kontrak, termasuk CR ${formatIDR(p.contract.crTotal)}` : 'kontrak'
  if (p.latestQuote) return `penawaran versi ${p.latestQuote.version}`
  return p.estimatedValue ? 'perkiraan' : ''
}

function monthlyOf(p) {
  if (p.subscription) return p.subscription.monthlyRecurring
  const q = p.latestQuote
  if (!q?.recurringTotal) return 0
  return monthlyEquivalent(q.recurringTotal, q.recurringCycle)
}

// Bagian yang sudah dibayar klien, atau sudah kembali dari partner.
function progressOf(p) {
  if (p.investment) return { percent: p.investment.paybackPercent, amount: p.investment.returned, done: p.investment.paidBack, doneText: 'Balik modal', word: 'kembali' }
  if (p.contract) return { percent: p.contract.paidPercent, amount: p.contract.paid, done: p.contract.paidPercent >= 100, doneText: 'Lunas', word: 'terbayar' }
  return null
}

const kpis = computed(() => {
  const list = (projects.value || []).filter((p) => !p.investment)
  const pipeline = list.filter((p) => OPEN_PIPELINE.includes(p.stage))
  const running = list.filter((p) => RUNNING.includes(p.stage))
  const withContract = list.filter((p) => p.contract)
  const activeSubs = (subscriptions.value || []).filter((s) => s.status === 'active')
  const sum = (rows, fn) => rows.reduce((s, x) => s + fn(x), 0)
  return {
    pipelineCount: pipeline.length,
    pipelineValue: sum(pipeline, projectValue),
    runningCount: running.length,
    runningValue: sum(running, projectValue),
    receivable: sum(withContract, (p) => p.contract.invoicedOutstanding),
    overdueCount: withContract.filter((p) => p.contract.overdue > 0).length,
    remaining: sum(withContract.filter((p) => !['lost', 'cancelled'].includes(p.stage)), (p) => p.contract.remaining),
    mrr: sum(activeSubs, (x) => monthlyEquivalent(x.amount, x.cycle)),
    subCount: activeSubs.length
  }
})
const cards = computed(() => {
  const k = kpis.value
  return [
    { label: 'Nilai pipeline', value: formatIDR(k.pipelineValue), note: k.pipelineCount ? `${k.pipelineCount} proyek belum deal` : 'tidak ada prospek' },
    { label: 'Kontrak berjalan', value: formatIDR(k.runningValue), note: `${k.runningCount} proyek` },
    { label: 'Piutang termin', value: formatIDR(k.receivable), note: k.overdueCount ? `${k.overdueCount} proyek terlambat` : 'tidak ada yang terlambat', tone: k.overdueCount ? 'text-red-600' : '' },
    { label: 'Pendapatan berulang', value: formatIDR(k.mrr), note: `per bulan, ${k.subCount} langganan`, tone: 'text-emerald-700', onClick: () => navigateTo('/subscriptions') }
  ]
})

const stageOptions = computed(() => {
  const list = projects.value || []
  const count = (v) => list.filter((p) => p.stage === v).length
  const investments = list.filter((p) => p.investment).length
  return [
    { value: 'all', label: 'Semua tahap' },
    ...SYSTEM_PROJECT_STAGES.map((s) => ({ ...s, hint: `${count(s.value)} proyek` })),
    ...SYSTEM_PROJECT_CLOSED_STAGES.filter((s) => count(s.value)).map((s) => ({ ...s, hint: `${count(s.value)} proyek` })),
    ...(investments ? [{ value: 'investment', label: 'Investasi', hint: `${investments} proyek` }] : [])
  ]
})
const clientOptions = computed(() => [
  { value: '', label: 'Semua klien' },
  ...[...new Set((projects.value || []).filter((p) => !p.investment).map((p) => p.customerName))].sort((a, b) => a.localeCompare(b)).map((c) => ({ value: c, label: c }))
])

const searched = computed(() => {
  const q = search.value.trim().toLowerCase()
  if (!q) return projects.value || []
  return (projects.value || []).filter((p) => `${p.name} ${p.customerName} ${p.kind || ''} ${p.latestQuote?.number || ''} ${p.contractNumber || ''}`.toLowerCase().includes(q))
})

const filtered = computed(() => searched.value.filter((p) => {
  if (stageFilter.value === 'all') return true
  if (stageFilter.value === 'investment') return !!p.investment
  return p.stage === stageFilter.value
}))

// Papan: UAT dan Pemeliharaan baru muncul kalau ada isinya.
const BOARD_LIMIT = 5
const OPTIONAL_COLUMNS = ['uat', 'maintenance']
const boardItems = computed(() => searched.value.filter((p) => !p.investment && (!clientFilter.value || p.customerName === clientFilter.value)))
const board = computed(() => SYSTEM_PROJECT_STAGES.map((s) => {
  const items = boardItems.value.filter((p) => p.stage === s.value)
  return { stage: s.value, label: s.label, items, sum: items.reduce((sum, p) => sum + projectValue(p), 0) }
}).filter((c) => c.items.length || !OPTIONAL_COLUMNS.includes(c.stage)))
const investments = computed(() => (clientFilter.value ? [] : searched.value.filter((p) => p.investment && !['lost', 'cancelled'].includes(p.stage))))

const { page, pageSize, paged, total, totalPages, rangeStart, rangeEnd } = usePagination(filtered)
function openStage(stage) {
  stageFilter.value = stage
  page.value = 1
  view.value = 'daftar'
}

const NEXT_TONE = { red: 'text-red-600', amber: 'text-amber-700', ink: 'text-ink-500' }

function nextSub(n) {
  if (!n) return ''
  const parts = []
  if (n.sub) parts.push(n.sub.replace(/jatuh tempo (\d{4}-\d{2}-\d{2})/, (_, d) => `tempo ${shortDate(d, today)}`).replaceAll(' · ', ', ').replace(/^[A-Z](?=[a-z])/, (c) => c.toLowerCase()))
  if (n.dueDate && !n.sub?.includes('jatuh tempo')) parts.push(shortDate(n.dueDate, today))
  return parts.join(', ')
}
const nextLine = (n) => [plainText(n?.title), nextSub(n)].filter(Boolean).join(', ')
function mobileMeta(p) {
  const g = progressOf(p)
  return [g && (g.done ? g.doneText : `${g.word === 'kembali' ? 'Kembali' : 'Terbayar'} ${formatNumber(g.percent)}%`), nextLine(p.next)].filter(Boolean).join('  /  ')
}

const showForm = ref(false)
const saving = ref(false)
const errorMsg = ref('')
const form = ref({})

function openAdd(businessModel = 'sale') {
  form.value = { businessModel, name: '', customerId: null, customerName: '', customerContact: '', picName: '', kind: '', estimatedValue: null, nextAction: '', nextActionDate: '' }
  errorMsg.value = ''
  showForm.value = true
}

async function save() {
  saving.value = true
  errorMsg.value = ''
  try {
    const created = await $fetch('/api/system-projects', { method: 'POST', body: form.value })
    showForm.value = false
    await navigateTo(`/system-projects/${created.id}`)
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal menyimpan'
  } finally {
    saving.value = false
  }
}

function clearFilters() {
  search.value = clientFilter.value = ''
  stageFilter.value = 'all'
}
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <div class="flex items-start justify-between gap-3">
      <div class="min-w-0">
        <h1 class="page-title">Proyek Sistem</h1>
        <p class="mt-0.5 text-sm text-ink-500">Dari prospek sampai pemeliharaan</p>
      </div>
      <div class="flex shrink-0 items-center gap-2">
        <NuxtLink to="/system-projects/templates" class="btn-secondary hidden md:inline-flex"><Squares2X2Icon />Template modul</NuxtLink>
        <button type="button" class="btn-primary" @click="openAdd()"><PlusIcon />Buat<span class="hidden sm:inline -ml-1">proyek</span></button>
        <RowMenu class="md:hidden" :items="[{ label: 'Template modul', icon: Squares2X2Icon, to: '/system-projects/templates' }]" label="Aksi proyek sistem" />
      </div>
    </div>

    <StatStrip :cards="cards" />

    <div class="flex flex-col gap-2 lg:flex-row lg:items-center lg:justify-between">
      <div class="tab-bar order-last lg:order-first self-start" role="group" aria-label="Tampilan">
        <button v-for="v in [{ id: 'papan', label: 'Papan' }, { id: 'daftar', label: 'Daftar' }]" :key="v.id" type="button" class="tab" :class="view === v.id ? 'tab--active' : ''" :aria-pressed="view === v.id" @click="view = v.id">
          {{ v.label }}<span v-if="v.id === 'daftar' && projects.length" class="text-xs font-medium" :class="view === v.id ? 'text-accent-500' : 'text-ink-500'">{{ projects.length }}</span>
        </button>
      </div>
      <div class="flex gap-2">
        <div class="relative flex-1 min-w-0 md:order-last lg:w-56 lg:flex-none">
          <MagnifyingGlassIcon class="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-ink-400 pointer-events-none" />
          <input v-model="search" class="input pl-9" type="search" enterkeyhint="search" autocomplete="off" placeholder="Proyek atau klien" aria-label="Cari proyek sistem" @input="page = 1" />
        </div>
        <AppSelect v-if="view === 'papan'" v-model="clientFilter" class="w-40 shrink-0" :options="clientOptions" aria-label="Filter klien" />
        <AppSelect v-else v-model="stageFilter" class="w-40 shrink-0" :options="stageOptions" aria-label="Filter tahap" @change="page = 1" />
      </div>
    </div>

    <EmptyState v-if="!projects.length" :icon="CodeBracketSquareIcon" :filtered="false" title="Belum ada proyek sistem" none="" text="Catat prospek pertama untuk mulai membuat penawaran." action="Buat proyek" @action="openAdd()" />

    <!-- Papan per tahap; di HP kolom yang kosong disembunyikan -->
    <template v-else-if="view === 'papan'">
      <EmptyState v-if="!boardItems.length && !investments.length" :icon="CodeBracketSquareIcon" :filtered="true" title="" none="Tidak ada proyek yang cocok" @reset="clearFilters" />
      <div v-if="boardItems.length" class="md:-mx-1 md:overflow-x-auto md:px-1 md:pb-1">
        <div class="space-y-4 md:grid md:grid-flow-col md:auto-cols-[minmax(11rem,1fr)] md:gap-3 md:space-y-0">
          <section v-for="col in board" :key="col.stage" :class="col.items.length ? '' : 'hidden md:block'">
            <div class="flex items-baseline justify-between gap-2 px-1 md:block">
              <h2 class="text-sm font-semibold">{{ col.label }}</h2>
              <span class="text-xs text-ink-500 md:block md:min-h-4">{{ col.sum ? formatIDR(col.sum) : '' }}</span>
            </div>
            <ul class="mt-2 space-y-2">
              <li v-for="p in col.items.slice(0, BOARD_LIMIT)" :key="p.id">
                <NuxtLink :to="`/system-projects/${p.id}`" class="panel block p-4 hover:ring-1 hover:ring-ink-300">
                  <span class="block text-sm font-semibold leading-snug break-words">{{ p.name }}</span>
                  <span class="block text-xs text-ink-500">{{ p.customerName }}</span>
                  <span class="mt-2.5 block text-sm font-medium">{{ projectValue(p) ? formatIDR(projectValue(p)) : 'Belum ada nilai' }}</span>
                  <span v-if="p.next" class="mt-2.5 block text-xs" :class="NEXT_TONE[p.next.tone]">{{ nextLine(p.next) }}</span>
                </NuxtLink>
              </li>
              <li v-if="col.items.length > BOARD_LIMIT"><button type="button" class="link-action px-1" @click="openStage(col.stage)">{{ col.items.length - BOARD_LIMIT }} proyek lagi</button></li>
              <li v-if="!col.items.length" class="rounded-card border border-dashed border-ink-300 p-4 text-center text-xs text-ink-500">Kosong</li>
            </ul>
          </section>
        </div>
      </div>

      <section v-if="investments.length" class="panel p-4 md:p-6">
        <div class="flex items-center justify-between gap-3">
          <h2 class="panel-title">Investasi sendiri</h2>
          <button type="button" class="link-action" @click="openAdd('investment')">Tambah</button>
        </div>
        <ul class="mt-1 divide-y divide-ink-200">
          <li v-for="p in investments" :key="p.id">
            <NuxtLink :to="`/system-projects/${p.id}`" class="group flex items-center gap-3 py-3">
              <span class="min-w-0 flex-1">
                <span class="block text-sm font-semibold group-hover:text-accent-600">{{ p.name }}</span>
                <span class="block text-xs text-ink-500">Partner {{ p.customerName }}, {{ p.investment.paidBack ? 'sudah balik modal' : `${formatNumber(p.investment.paybackPercent)}% kembali` }}</span>
              </span>
              <span class="shrink-0 text-right">
                <span class="block text-sm font-medium">{{ formatIDR(p.investment.cashInvested) }}</span>
                <span class="badge mt-1" :class="systemStageBadge(p.stage)">{{ stageLabelOf(p) }}</span>
              </span>
            </NuxtLink>
          </li>
        </ul>
      </section>
    </template>

    <EmptyState v-else-if="!total" :icon="CodeBracketSquareIcon" :filtered="true" title="" none="Tidak ada proyek yang cocok" @reset="clearFilters" />

    <template v-else>
      <div class="panel overflow-hidden">
        <div class="hidden md:block overflow-x-auto">
          <table class="table-std table-roomy">
            <thead>
              <tr>
                <th>Proyek</th>
                <th>Tahap</th>
                <th>Nilai atau modal</th>
                <th>Terbayar atau kembali</th>
                <th>Berikutnya</th>
                <th class="text-right !pr-6">Per bulan</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="p in paged" :key="p.id" class="cursor-pointer hover:bg-ink-50/60" @click="navigateTo(`/system-projects/${p.id}`)">
                <td>
                  <NuxtLink :to="`/system-projects/${p.id}`" class="font-medium hover:text-accent-600" @click.stop>{{ p.name }}</NuxtLink>
                  <p class="text-xs text-ink-500">{{ p.investment ? `Investasi, partner ${p.customerName}` : p.customerName }}</p>
                </td>
                <td><span class="badge whitespace-nowrap" :class="systemStageBadge(p.stage)">{{ stageLabelOf(p) }}</span></td>
                <td class="whitespace-nowrap">
                  {{ projectValue(p) || p.investment ? formatIDR(projectValue(p)) : '–' }}
                  <p v-if="valueNote(p)" class="text-xs text-ink-500">{{ valueNote(p) }}</p>
                </td>
                <td>
                  <div v-if="progressOf(p)" class="flex items-center gap-3 whitespace-nowrap">
                    <ProgressRing :percent="progressOf(p).percent" :size="36" :label="`${formatNumber(progressOf(p).percent)}% ${progressOf(p).word}`" />
                    <div>
                      {{ progressOf(p).done ? progressOf(p).doneText : formatIDR(progressOf(p).amount) }}
                      <p class="text-xs text-ink-500">{{ formatNumber(progressOf(p).percent) }}%<template v-if="p.investment"> kembali</template></p>
                    </div>
                  </div>
                  <template v-else>–<p class="text-xs text-ink-500">belum kontrak</p></template>
                </td>
                <td>
                  <template v-if="p.next">{{ plainText(p.next.title) }}<p v-if="nextSub(p.next)" class="text-xs" :class="NEXT_TONE[p.next.tone]">{{ nextSub(p.next) }}</p></template>
                  <template v-else>–</template>
                </td>
                <td class="num !pr-6 font-medium">{{ monthlyOf(p) ? formatIDR(monthlyOf(p)) : '–' }}</td>
              </tr>
            </tbody>
          </table>
        </div>
        <ul class="md:hidden divide-y divide-ink-200 px-4">
          <li v-for="p in paged" :key="p.id">
            <NuxtLink :to="`/system-projects/${p.id}`" class="block py-3.5">
              <span class="flex items-start justify-between gap-3">
                <span class="min-w-0">
                  <span class="block text-sm font-semibold break-words">{{ p.name }}</span>
                  <span class="block text-xs text-ink-500">{{ p.investment ? `Investasi, partner ${p.customerName}` : p.customerName }}</span>
                </span>
                <span class="shrink-0 text-right">
                  <span class="block text-sm font-medium">{{ projectValue(p) || p.investment ? formatIDR(projectValue(p)) : '–' }}</span>
                  <span class="badge mt-1" :class="systemStageBadge(p.stage)">{{ stageLabelOf(p) }}</span>
                </span>
              </span>
              <span v-if="mobileMeta(p)" class="mt-1.5 block text-xs" :class="p.next?.tone === 'red' ? 'text-red-600' : 'text-ink-600'">{{ mobileMeta(p) }}</span>
            </NuxtLink>
          </li>
        </ul>
        <AppPagination v-model:page="page" v-model:pageSize="pageSize" :total-pages="totalPages" :total="total" :range-start="rangeStart" :range-end="rangeEnd" />
      </div>
      <p v-if="kpis.remaining" class="text-xs text-ink-500">Yang belum dibayar dari semua kontrak: {{ formatIDR(kpis.remaining) }}.</p>
    </template>

    <AppModal v-if="showForm" title="Proyek sistem baru" @close="showForm = false">
      <form class="space-y-4" @submit.prevent="save">
        <div class="space-y-2" role="radiogroup" aria-label="Jenis proyek">
          <label v-for="m in BUSINESS_MODELS" :key="m.value" class="flex cursor-pointer items-start gap-3 rounded-panel border p-3" :class="form.businessModel === m.value ? 'border-accent-500 bg-accent-50' : 'border-ink-200 hover:border-ink-300'">
            <input v-model="form.businessModel" type="radio" name="business-model" :value="m.value" class="mt-0.5 h-5 w-5 shrink-0 accent-accent-500" />
            <span><span class="block text-sm font-medium">{{ m.label }}</span><span class="block text-xs text-ink-500">{{ m.hint }}</span></span>
          </label>
        </div>
        <label class="block"><span class="label">Nama proyek</span><input v-model="form.name" class="input" required :placeholder="form.businessModel === 'investment' ? 'Aplikasi reservasi' : 'Sistem kasir dan stok'" /></label>
        <div class="grid grid-cols-2 gap-4">
          <div class="min-w-0"><span class="label">{{ form.businessModel === 'investment' ? 'Partner' : 'Klien' }}</span><CustomerPicker v-model:name="form.customerName" v-model:id="form.customerId" required /></div>
          <label class="block min-w-0"><span class="label">{{ form.businessModel === 'investment' ? 'Kontak partner' : 'Kontak klien' }}</span><input v-model="form.customerContact" class="input" placeholder="Nama atau nomor HP" /></label>
          <label class="block min-w-0"><span class="label">Jenis sistem</span><input v-model="form.kind" class="input" placeholder="Aplikasi web" /></label>
          <label class="block min-w-0"><span class="label">PIC internal</span><input v-model="form.picName" class="input" /></label>
        </div>
        <label v-if="form.businessModel !== 'investment'" class="block">
          <span class="label">Perkiraan nilai</span>
          <IdrInput :model-value="form.estimatedValue ?? 0" @update:model-value="(v) => (form.estimatedValue = v || null)" />
          <span class="mt-1 block text-xs text-ink-500">Opsional</span>
        </label>
        <div class="grid grid-cols-2 gap-4">
          <label class="block min-w-0"><span class="label">Langkah berikutnya</span><input v-model="form.nextAction" class="input" placeholder="Bahas kebutuhan" /></label>
          <div class="date-field min-w-0"><span class="label">Tanggal</span><DateInput v-model="form.nextActionDate" /></div>
        </div>
        <p v-if="errorMsg" class="text-sm text-red-600" role="alert">{{ errorMsg }}</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="showForm = false">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving"><CheckIcon />{{ saving ? 'Menyimpan…' : 'Buat proyek' }}</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
