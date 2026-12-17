<script setup>
import { PlusIcon, CheckIcon, XMarkIcon, Squares2X2Icon, MagnifyingGlassIcon, ArrowRightIcon } from '@heroicons/vue/24/outline'
import { SYSTEM_PROJECT_STAGES, SYSTEM_PROJECT_CLOSED_STAGES, systemStageLabel, systemStageBadge } from '~/utils/systemQuote.js'
import { monthlyEquivalent } from '~/utils/subscriptions.js'
import { BUSINESS_MODELS, INVESTMENT_STAGES } from '~/utils/systemInvestment.js'

useHead({ title: 'Proyek Sistem' })

const route = useRoute()
const router = useRouter()
const { data: projects } = await useFetch('/api/system-projects', { default: () => [] })
const { data: subscriptions } = await useFetch('/api/subscriptions', { default: () => [] })

const stageFilter = ref('all')
const search = ref('')
const view = computed({
  get: () => (route.query.view === 'papan' ? 'papan' : 'daftar'),
  set: (v) => router.replace({ query: { ...route.query, view: v === 'papan' ? 'papan' : undefined } })
})

const OPEN_PIPELINE = ['prospect', 'quote']
const RUNNING = ['deal', 'development', 'uat', 'handover']

function compactIDR(value) {
  const n = Number(value) || 0
  if (Math.abs(n) >= 1e9) return `Rp ${(n / 1e9).toLocaleString('id-ID', { maximumFractionDigits: 2 })} M`
  if (Math.abs(n) >= 1e6) return `Rp ${(n / 1e6).toLocaleString('id-ID', { maximumFractionDigits: 2 })} jt`
  return formatIDR(n)
}

function stageLabelOf(p) {
  if (p.investment) return INVESTMENT_STAGES.find((s) => s.value === p.stage)?.label || systemStageLabel(p.stage)
  return systemStageLabel(p.stage)
}

function projectValue(p) {
  if (p.investment) return 0
  if (p.contract) return p.contract.value
  return p.latestQuote?.total ?? p.estimatedValue ?? 0
}

function monthlyOf(p) {
  if (p.subscription) return p.subscription.monthlyRecurring
  const q = p.latestQuote
  if (!q?.recurringTotal) return 0
  return monthlyEquivalent(q.recurringTotal, q.recurringCycle)
}

const kpis = computed(() => {
  const list = (projects.value || []).filter((p) => !p.investment)
  const pipeline = list.filter((p) => OPEN_PIPELINE.includes(p.stage))
  const running = list.filter((p) => RUNNING.includes(p.stage))
  const withContract = list.filter((p) => p.contract)
  const activeSubs = (subscriptions.value || []).filter((s) => s.status === 'active')
  return {
    pipelineCount: pipeline.length,
    pipelineQuotes: pipeline.filter((p) => p.latestQuote && ['draft', 'sent'].includes(p.latestQuote.status)).length,
    pipelineValue: pipeline.reduce((s, p) => s + projectValue(p), 0),
    runningCount: running.length,
    runningValue: running.reduce((s, p) => s + projectValue(p), 0),
    receivable: withContract.reduce((s, p) => s + p.contract.invoicedOutstanding, 0),
    overdueCount: withContract.filter((p) => p.contract.overdue > 0).length,
    remaining: withContract.filter((p) => !['lost', 'cancelled'].includes(p.stage)).reduce((s, p) => s + p.contract.remaining, 0),
    mrr: activeSubs.reduce((s, x) => s + monthlyEquivalent(x.amount, x.cycle), 0),
    subCount: activeSubs.length
  }
})

const stageCounts = computed(() => {
  const map = {}
  for (const p of projects.value || []) {
    map[p.stage] = (map[p.stage] || 0) + 1
    if (p.investment) map.investment = (map.investment || 0) + 1
  }
  return map
})

const filterOptions = computed(() => {
  const counts = stageCounts.value
  const closed = SYSTEM_PROJECT_CLOSED_STAGES.filter((s) => counts[s.value])
  return [
    { value: 'all', label: 'Semua', count: (projects.value || []).length },
    ...SYSTEM_PROJECT_STAGES.map((s) => ({ ...s, count: counts[s.value] || 0 })),
    ...closed.map((s) => ({ ...s, count: counts[s.value] })),
    ...(counts.investment ? [{ value: 'investment', label: 'Investasi', count: counts.investment }] : [])
  ]
})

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

const board = computed(() => SYSTEM_PROJECT_STAGES.map((s) => {
  const items = searched.value.filter((p) => p.stage === s.value)
  return { ...s, items, value: items.reduce((sum, p) => sum + projectValue(p), 0) }
}))

const { page, pageSize, paged, total, totalPages, rangeStart, rangeEnd } = usePagination(filtered)

const NEXT_TONE = { red: 'text-red-600', amber: 'text-amber-700', ink: 'text-ink-500' }

function nextSub(n) {
  if (!n) return ''
  const parts = []
  if (n.sub) parts.push(n.sub.replace(/jatuh tempo (\d{4}-\d{2}-\d{2})/, (_, d) => `jatuh tempo ${formatDate(d)}`))
  if (n.dueDate && !n.sub?.includes('jatuh tempo')) parts.push(formatDate(n.dueDate))
  if (n.amount && n.tone === 'red') parts.push(formatIDR(n.amount))
  return parts.join(' · ')
}

const showForm = ref(false)
const saving = ref(false)
const errorMsg = ref('')
const form = ref({})

function openAdd() {
  form.value = { businessModel: 'sale', name: '', customerName: '', customerContact: '', picName: '', kind: '', estimatedValue: null, nextAction: '', nextActionDate: '' }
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

</script>

<template>
  <div class="space-y-4">
    <div class="flex items-start justify-between gap-2 flex-wrap">
      <div>
        <h1 class="text-xl font-bold">Proyek Sistem</h1>
        <p class="text-sm text-ink-500">Penjualan &amp; pengembangan sistem/aplikasi untuk klien — dari penawaran sampai maintenance — serta sistem investasi yang diserahkan ke partner.</p>
      </div>
      <div class="flex gap-2">
        <NuxtLink to="/system-projects/templates" class="btn-secondary">
          <Squares2X2Icon class="w-4 h-4" /><span class="hidden sm:inline">Template modul</span>
        </NuxtLink>
        <button class="btn-primary" @click="openAdd">
          <PlusIcon class="w-4 h-4" /><span class="hidden sm:inline">Proyek baru</span><span class="sm:hidden">Tambah</span>
        </button>
      </div>
    </div>

    <div class="grid grid-cols-2 lg:grid-cols-4 gap-3">
      <div class="panel p-3 sm:p-4">
        <div class="text-[11px] font-semibold uppercase tracking-wide text-ink-500">Nilai pipeline</div>
        <div class="text-lg sm:text-2xl font-bold font-mono tabular-nums mt-1">{{ compactIDR(kpis.pipelineValue) }}</div>
        <div class="text-xs text-ink-500 mt-1">{{ kpis.pipelineCount }} prospek/penawaran · {{ kpis.pipelineQuotes }} penawaran aktif</div>
      </div>
      <div class="panel p-3 sm:p-4">
        <div class="text-[11px] font-semibold uppercase tracking-wide text-ink-500">Kontrak berjalan</div>
        <div class="text-lg sm:text-2xl font-bold font-mono tabular-nums mt-1">{{ compactIDR(kpis.runningValue) }}</div>
        <div class="text-xs text-ink-500 mt-1">{{ kpis.runningCount }} proyek deal s.d. serah terima</div>
      </div>
      <div class="panel p-3 sm:p-4">
        <div class="text-[11px] font-semibold uppercase tracking-wide text-ink-500">Piutang termin</div>
        <div class="text-lg sm:text-2xl font-bold font-mono tabular-nums mt-1">{{ compactIDR(kpis.receivable) }}</div>
        <div class="text-xs mt-1" :class="kpis.overdueCount ? 'text-red-600' : 'text-ink-500'">
          {{ kpis.overdueCount ? `${kpis.overdueCount} proyek lewat jatuh tempo` : 'sudah ditagih, belum dibayar' }}
        </div>
      </div>
      <div class="panel p-3 sm:p-4">
        <div class="text-[11px] font-semibold uppercase tracking-wide text-ink-500">Pendapatan berulang</div>
        <div class="text-lg sm:text-2xl font-bold font-mono tabular-nums mt-1">{{ compactIDR(kpis.mrr) }}<span class="text-sm font-normal text-ink-500">/bln</span></div>
        <NuxtLink to="/subscriptions" class="text-xs text-accent-700 hover:underline mt-1 inline-flex items-center gap-1">
          {{ kpis.subCount }} langganan aktif · Buka Langganan<ArrowRightIcon class="w-3 h-3" />
        </NuxtLink>
      </div>
    </div>

    <div class="flex flex-wrap items-center gap-2">
      <div v-if="view === 'daftar'" class="flex gap-1 overflow-x-auto rounded-lg bg-ink-200/70 p-1 max-w-full">
        <button
          v-for="opt in filterOptions"
          :key="opt.value"
          type="button"
          class="shrink-0 rounded-md px-2.5 py-1 text-xs font-medium whitespace-nowrap"
          :class="stageFilter === opt.value ? 'bg-white text-ink-900 shadow-sm' : 'text-ink-600 hover:text-ink-900'"
          @click="stageFilter = opt.value; page = 1"
        >
          {{ opt.label }}<span class="ml-1 font-mono text-[10px] text-ink-400">{{ opt.count }}</span>
        </button>
      </div>
      <div class="flex items-center gap-2 ml-auto w-full sm:w-auto">
        <div class="relative flex-1 sm:w-64">
          <MagnifyingGlassIcon class="w-4 h-4 absolute left-2.5 top-1/2 -translate-y-1/2 text-ink-400" />
          <input v-model="search" class="input pl-8" placeholder="Cari proyek atau klien…" @input="page = 1" />
        </div>
        <div class="hidden md:flex rounded-lg bg-ink-200/70 p-1">
          <button
            v-for="v in [{ id: 'daftar', label: 'Daftar' }, { id: 'papan', label: 'Papan' }]"
            :key="v.id"
            type="button"
            class="rounded-md px-3 py-1 text-xs font-medium"
            :class="view === v.id ? 'bg-white text-ink-900 shadow-sm' : 'text-ink-600 hover:text-ink-900'"
            @click="view = v.id"
          >
            {{ v.label }}
          </button>
        </div>
      </div>
    </div>

    <!-- Papan per tahap -->
    <div v-if="view === 'papan'" class="hidden md:flex gap-3 overflow-x-auto pb-2">
      <div v-for="col in board" :key="col.value" class="w-64 shrink-0 space-y-2">
        <div class="flex items-center justify-between px-1">
          <span class="badge" :class="systemStageBadge(col.value)">{{ col.label }}</span>
          <span class="text-[11px] text-ink-500 font-mono">{{ col.items.length }} · {{ compactIDR(col.value) }}</span>
        </div>
        <NuxtLink
          v-for="p in col.items"
          :key="p.id"
          :to="`/system-projects/${p.id}`"
          class="panel p-3 block space-y-1 hover:border-ink-300"
        >
          <div class="font-medium text-sm leading-snug">{{ p.name }}</div>
          <div class="text-xs text-ink-500">{{ p.customerName }}</div>
          <div v-if="p.investment" class="text-xs"><span class="badge bg-violet-50 text-violet-700">Investasi</span> <span class="font-mono tabular-nums">kembali {{ p.investment.paybackPercent }}%</span></div>
          <div v-else class="text-xs font-mono tabular-nums">{{ formatIDR(projectValue(p)) }}</div>
          <div v-if="p.contract" class="h-1 rounded-full bg-ink-100 overflow-hidden">
            <div class="h-full bg-teal-600" :style="{ width: `${Math.min(p.contract.paidPercent, 100)}%` }" />
          </div>
          <div v-if="p.next" class="text-xs" :class="NEXT_TONE[p.next.tone]">{{ p.next.title }}</div>
        </NuxtLink>
        <div v-if="!col.items.length" class="rounded-lg border border-dashed border-ink-200 p-3 text-center text-xs text-ink-400">Kosong</div>
      </div>
    </div>

    <div :class="view === 'papan' ? 'md:hidden' : ''">
      <div class="md:hidden space-y-2">
        <NuxtLink v-for="p in paged" :key="p.id" :to="`/system-projects/${p.id}`" class="panel p-3 block space-y-1.5">
          <div class="flex items-start justify-between gap-2">
            <div>
              <div class="font-medium">{{ p.name }}</div>
              <div class="text-xs text-ink-500">{{ p.customerName }}</div>
            </div>
            <span class="badge shrink-0" :class="systemStageBadge(p.stage)">{{ stageLabelOf(p) }}</span>
          </div>
          <div v-if="p.investment" class="flex items-center justify-between gap-2 text-xs">
            <span><span class="badge bg-violet-50 text-violet-700">Investasi</span> <span class="font-mono tabular-nums">modal {{ formatIDR(p.investment.cashInvested) }}</span></span>
            <span class="text-ink-500">kembali {{ p.investment.paybackPercent }}%</span>
          </div>
          <div v-else class="flex items-center justify-between gap-2 text-xs">
            <span class="font-mono tabular-nums">{{ formatIDR(projectValue(p)) }}</span>
            <span v-if="p.contract" class="text-ink-500">terbayar {{ p.contract.paidPercent }}%</span>
          </div>
          <div v-if="p.investment" class="h-1 rounded-full bg-ink-100 overflow-hidden">
            <div class="h-full bg-violet-500" :style="{ width: `${Math.min(p.investment.paybackPercent, 100)}%` }" />
          </div>
          <div v-if="p.contract" class="h-1 rounded-full bg-ink-100 overflow-hidden">
            <div class="h-full bg-teal-600" :style="{ width: `${Math.min(p.contract.paidPercent, 100)}%` }" />
          </div>
          <div v-if="p.next" class="text-xs">
            <span class="text-ink-800">{{ p.next.title }}</span>
            <span v-if="nextSub(p.next)" :class="NEXT_TONE[p.next.tone]"> · {{ nextSub(p.next) }}</span>
          </div>
        </NuxtLink>
        <p v-if="!total" class="panel p-6 text-center text-sm text-ink-500">Belum ada proyek sistem.</p>
      </div>

      <div class="panel hidden md:block">
        <div class="overflow-x-auto">
          <table class="table-std">
            <thead>
              <tr>
                <th>Proyek / klien</th>
                <th>Tahap</th>
                <th class="text-right">Nilai kontrak / modal</th>
                <th class="w-40">Terbayar / kembali</th>
                <th>Berikutnya</th>
                <th class="text-right">Berulang/bln</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="p in paged" :key="p.id" class="cursor-pointer hover:bg-ink-50" @click="navigateTo(`/system-projects/${p.id}`)">
                <td>
                  <NuxtLink :to="`/system-projects/${p.id}`" class="font-medium hover:underline" @click.stop>{{ p.name }}</NuxtLink>
                  <div class="text-xs text-ink-500"><template v-if="p.investment">Partner </template>{{ p.customerName }}<span v-if="p.kind"> · {{ p.kind }}</span></div>
                </td>
                <td>
                  <span class="badge" :class="systemStageBadge(p.stage)">{{ stageLabelOf(p) }}</span>
                  <span v-if="p.investment" class="badge bg-violet-50 text-violet-700 ml-1">Investasi</span>
                </td>
                <td class="num">
                  <template v-if="p.investment">
                    {{ formatIDR(p.investment.cashInvested) }}
                    <div class="text-[11px] text-ink-500">modal kas</div>
                  </template>
                  <template v-else-if="p.contract">
                    {{ formatIDR(p.contract.value) }}
                    <div v-if="p.contract.crTotal" class="text-[11px] text-ink-500">incl. CR {{ compactIDR(p.contract.crTotal) }}</div>
                  </template>
                  <template v-else-if="p.latestQuote">
                    {{ formatIDR(p.latestQuote.total) }}
                    <div class="text-[11px] text-ink-500">{{ p.latestQuote.number }} v{{ p.latestQuote.version }}</div>
                  </template>
                  <template v-else-if="p.estimatedValue">
                    <span class="text-ink-500">± {{ formatIDR(p.estimatedValue) }}</span>
                    <div class="text-[11px] text-ink-400">perkiraan</div>
                  </template>
                  <span v-else class="text-ink-400">—</span>
                </td>
                <td>
                  <template v-if="p.investment">
                    <div class="text-xs font-mono tabular-nums">
                      <template v-if="p.investment.paidBack">Balik modal</template>
                      <template v-else>{{ compactIDR(p.investment.returned) }} · {{ p.investment.paybackPercent }}%</template>
                    </div>
                    <div class="mt-1 h-1 rounded-full bg-ink-100 overflow-hidden">
                      <div class="h-full" :class="p.investment.paidBack ? 'bg-emerald-700' : 'bg-violet-500'" :style="{ width: `${Math.min(p.investment.paybackPercent, 100)}%` }" />
                    </div>
                  </template>
                  <template v-else-if="p.contract">
                    <div class="text-xs font-mono tabular-nums">
                      <template v-if="p.contract.paidPercent >= 100">Lunas</template>
                      <template v-else>{{ compactIDR(p.contract.paid) }} · {{ p.contract.paidPercent }}%</template>
                    </div>
                    <div class="mt-1 h-1 rounded-full bg-ink-100 overflow-hidden">
                      <div class="h-full" :class="p.contract.paidPercent >= 100 ? 'bg-emerald-700' : 'bg-teal-600'" :style="{ width: `${Math.min(p.contract.paidPercent, 100)}%` }" />
                    </div>
                  </template>
                  <span v-else-if="p.latestQuote" class="text-xs text-ink-500">Belum kontrak</span>
                  <span v-else class="text-ink-400">—</span>
                </td>
                <td class="text-sm">
                  <template v-if="p.next">
                    <div>{{ p.next.title }}</div>
                    <div v-if="nextSub(p.next)" class="text-xs" :class="NEXT_TONE[p.next.tone]">{{ nextSub(p.next) }}</div>
                  </template>
                  <span v-else class="text-ink-400">—</span>
                </td>
                <td class="num">
                  <span v-if="monthlyOf(p)">{{ formatIDR(monthlyOf(p)) }}</span>
                  <span v-else class="text-ink-400">—</span>
                </td>
              </tr>
              <tr v-if="!total">
                <td colspan="6" class="text-center text-ink-500 py-6">Belum ada proyek sistem.</td>
              </tr>
            </tbody>
          </table>
        </div>
        <div v-if="kpis.remaining" class="flex justify-end border-t border-ink-100 px-4 py-2 text-xs text-ink-600">
          Sisa tagihan semua proyek: <span class="ml-1 font-mono tabular-nums font-semibold">{{ formatIDR(kpis.remaining) }}</span>
        </div>
        <AppPagination
          v-model:page="page"
          v-model:pageSize="pageSize"
          :total-pages="totalPages"
          :total="total"
          :range-start="rangeStart"
          :range-end="rangeEnd"
        />
      </div>
    </div>

    <AppModal v-if="showForm" title="Proyek sistem baru" @close="showForm = false">
      <form class="space-y-3" @submit.prevent="save">
        <div>
          <label class="label">Jenis proyek</label>
          <div class="grid grid-cols-1 sm:grid-cols-2 gap-2">
            <button
              v-for="m in BUSINESS_MODELS"
              :key="m.value"
              type="button"
              class="rounded-panel border p-3 text-left transition-colors"
              :class="form.businessModel === m.value ? 'border-accent-500 bg-accent-50 ring-1 ring-accent-500' : 'border-ink-200 hover:border-ink-300'"
              :aria-pressed="form.businessModel === m.value"
              @click="form.businessModel = m.value"
            >
              <div class="text-sm font-medium">{{ m.label }}</div>
              <div class="text-xs text-ink-500">{{ m.hint }}</div>
            </button>
          </div>
        </div>
        <div>
          <label class="label">Nama proyek</label>
          <input v-model="form.name" class="input" required :placeholder="form.businessModel === 'investment' ? 'Aplikasi reservasi untuk Partner X' : 'Sistem kasir & stok Toko Maju'" />
        </div>
        <div class="grid grid-cols-1 sm:grid-cols-2 gap-3">
          <div>
            <label class="label">{{ form.businessModel === 'investment' ? 'Partner' : 'Klien' }}</label>
            <input v-model="form.customerName" class="input" required :placeholder="form.businessModel === 'investment' ? 'Nama partner / usaha' : 'CV Maju Jaya'" />
          </div>
          <div>
            <label class="label">{{ form.businessModel === 'investment' ? 'Kontak partner' : 'Kontak klien' }}</label>
            <input v-model="form.customerContact" class="input" placeholder="Nama / no. HP" />
          </div>
          <div>
            <label class="label">Jenis sistem</label>
            <input v-model="form.kind" class="input" placeholder="Web app, Android, integrasi…" />
          </div>
          <div>
            <label class="label">PIC internal</label>
            <input v-model="form.picName" class="input" />
          </div>
          <div v-if="form.businessModel !== 'investment'">
            <label class="label">Perkiraan nilai (opsional)</label>
            <IdrInput :model-value="form.estimatedValue ?? 0" @update:model-value="(v) => (form.estimatedValue = v || null)" />
          </div>
        </div>
        <div class="grid grid-cols-1 sm:grid-cols-[1fr_auto] gap-3">
          <div>
            <label class="label">Langkah berikutnya</label>
            <input v-model="form.nextAction" class="input" placeholder="Meeting kebutuhan" />
          </div>
          <div>
            <label class="label">Tanggal</label>
            <DateInput v-model="form.nextActionDate" />
          </div>
        </div>
        <p v-if="errorMsg" class="text-sm text-red-600">{{ errorMsg }}</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="showForm = false"><XMarkIcon class="w-4 h-4" />Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving">
            <CheckIcon class="w-4 h-4" />{{ saving ? 'Menyimpan…' : 'Buat proyek' }}
          </button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
