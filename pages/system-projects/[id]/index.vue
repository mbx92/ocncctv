<script setup>
import {
  PencilSquareIcon, TrashIcon, CheckIcon, XMarkIcon, ArrowRightIcon, DocumentCheckIcon,
  EllipsisHorizontalIcon, ShareIcon, DocumentTextIcon, ArrowUturnLeftIcon, PlusIcon
} from '@heroicons/vue/24/outline'
import { SYSTEM_PROJECT_STAGES, systemStageLabel, systemStageBadge, systemQuoteStatusLabel, systemQuoteStatusBadge } from '~/utils/systemQuote.js'
import { BUSINESS_MODELS, INVESTMENT_STAGES, isInvestment } from '~/utils/systemInvestment.js'

const route = useRoute()
const id = computed(() => route.params.id)
const { data: project, refresh, error } = await useFetch(() => `/api/system-projects/${id.value}`)
if (error.value) throw createError({ statusCode: error.value.statusCode || 404, statusMessage: 'Proyek tidak ditemukan', fatal: true })

useHead({ title: () => project.value?.name || 'Proyek Sistem' })

const isAdmin = computed(() => useState('authUser').value?.role === 'admin')
// Proyek investasi (dibangun sendiri, diserahkan ke partner) tidak punya tahap penawaran & deal.
const investment = computed(() => isInvestment(project.value))
const stages = computed(() => (investment.value ? INVESTMENT_STAGES : SYSTEM_PROJECT_STAGES))
function stageLabel(value) {
  return stages.value.find((s) => s.value === value)?.label || systemStageLabel(value)
}
const stageIndex = computed(() => stages.value.findIndex((s) => s.value === project.value?.stage))
const isClosed = computed(() => ['lost', 'cancelled'].includes(project.value?.stage))
const nextStage = computed(() => (stageIndex.value >= 0 ? stages.value[stageIndex.value + 1] : null))
const investmentRef = ref(null)

async function setStage(stage, message, opts = { title: 'Ubah tahap', confirmText: 'Ya, ubah', variant: 'primary' }) {
  if (message && !(await useConfirm().confirm(message, opts))) return
  try {
    await $fetch(`/api/system-projects/${id.value}`, { method: 'PUT', body: { stage } })
    await refresh()
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal mengubah tahap')
  }
}

// ---------- Edit info ----------
const editing = ref(null)
const saving = ref(false)
const FIELDS = ['name', 'customerName', 'customerContact', 'customerAddress', 'picName', 'kind', 'description', 'estimatedValue',
  'nextAction', 'nextActionDate', 'contractNumber', 'startedAt', 'targetHandoverAt', 'handoverAt', 'team', 'notes',
  'businessModel', 'partnerTerms', 'laborValue']
const NULLABLE_NUM = ['estimatedValue', 'laborValue']

function openEdit() {
  const p = project.value
  editing.value = Object.fromEntries(FIELDS.map((k) => [k, p[k] ?? (NULLABLE_NUM.includes(k) ? null : '')]))
}

async function saveInfo() {
  saving.value = true
  try {
    await $fetch(`/api/system-projects/${id.value}`, { method: 'PUT', body: editing.value })
    editing.value = null
    await refresh()
    useToast().success('Proyek tersimpan.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyimpan')
  } finally {
    saving.value = false
  }
}

async function removeProject() {
  if (!(await useConfirm().confirm(`Hapus proyek "${project.value.name}" beserta semua penawarannya?`))) return
  try {
    await $fetch(`/api/system-projects/${id.value}`, { method: 'DELETE' })
    await navigateTo('/system-projects')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus')
  }
}

// ---------- Penawaran ----------
const creating = ref(false)
async function createQuote(fromQuoteId = null) {
  creating.value = true
  try {
    const q = await $fetch(`/api/system-projects/${id.value}/quotes`, { method: 'POST', body: { fromQuoteId } })
    await navigateTo(`/system-projects/quotes/${q.id}`)
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal membuat penawaran')
  } finally {
    creating.value = false
  }
}

// ---------- Tab ----------
const router = useRouter()
const tabs = computed(() => {
  const ex = project.value?.execution
  if (investment.value) {
    return [
      { id: 'ringkasan', label: 'Investasi', count: project.value?.investment?.returns?.length },
      { id: 'lingkup', label: 'Ruang lingkup', count: ex?.modules.length || 0 },
      { id: 'biaya', label: 'Biaya / modal', count: ex?.expenses.length },
      { id: 'dokumen', label: 'Dokumen', count: ex?.documents.length }
    ]
  }
  return [
    { id: 'ringkasan', label: 'Ringkasan' },
    { id: 'penawaran', label: 'Penawaran', count: project.value?.quotes?.length },
    { id: 'lingkup', label: 'Ruang lingkup', count: (ex?.modules.length || 0) + (ex?.changeRequests.length || 0) },
    { id: 'termin', label: 'Termin & invoice', count: ex?.payments.length },
    { id: 'langganan', label: 'Langganan', count: project.value?.subscriptions?.length },
    { id: 'biaya', label: 'Biaya', count: ex?.expenses.length },
    { id: 'bagi-hasil', label: 'Bagi hasil' },
    { id: 'dokumen', label: 'Dokumen', count: ex?.documents.length }
  ]
})
const LEGACY_TABS = { modul: 'lingkup', cr: 'lingkup' }
const tab = computed({
  get: () => {
    const q = LEGACY_TABS[route.query.tab] || route.query.tab
    return tabs.value.some((t) => t.id === q) ? q : 'ringkasan'
  },
  set: (v) => router.replace({ query: { ...route.query, tab: v, aksi: undefined } })
})
// Pindah tab, opsional dengan aksi (mis. pay-12) yang dibuka komponen tab.
function go(id, aksi) {
  router.replace({ query: { ...route.query, tab: id, aksi: aksi || undefined } })
  if (import.meta.client) window.scrollTo({ top: 0, behavior: 'smooth' })
}
const showAside = computed(() => !['dokumen', 'bagi-hasil'].includes(tab.value) && !investment.value)

// ---------- Menu lainnya ----------
const { open: moreOpen, trigger: moreTrigger, panel: morePanel, panelStyle: morePanelStyle, toggle: toggleMore, close: closeMore } = useAnchoredPanel()
function moreAction(fn) {
  closeMore()
  fn()
}

// ---------- Kontrak ----------
const exec = computed(() => project.value?.execution)
const needsContract = computed(() => exec.value?.approvedQuote && !exec.value.contractCreated && !isClosed.value)
const contractForm = ref(null)
function openContract() {
  const p = project.value
  contractForm.value = {
    contractNumber: p.contractNumber || '',
    startedAt: p.startedAt || new Date().toISOString().slice(0, 10),
    targetHandoverAt: p.targetHandoverAt || ''
  }
}
async function saveContract() {
  saving.value = true
  try {
    await $fetch(`/api/system-projects/${id.value}/contract`, { method: 'POST', body: contractForm.value })
    contractForm.value = null
    await refresh()
    tab.value = 'termin'
    useToast().success('Kontrak dibuat. Termin & modul disalin dari penawaran.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal membuat kontrak')
  } finally {
    saving.value = false
  }
}

// ---------- Serah terima (BAST) → Langganan ----------
const needsHandover = computed(() => exec.value?.contractCreated && !project.value?.handoverAt && !isClosed.value)
const recurringTotal = computed(() => exec.value?.summary?.recurringTotal || 0)
const recurringCycleWord = computed(() => (exec.value?.approvedQuote?.recurringCycle === 'yearly' ? 'tahun' : 'bulan'))
const handoverForm = ref(null)
function openHandover() {
  const today = new Date().toISOString().slice(0, 10)
  handoverForm.value = { handoverAt: today, anchorDate: today, createSubscription: recurringTotal.value > 0, anchorTouched: false }
}
watch(() => handoverForm.value?.handoverAt, (v) => {
  if (handoverForm.value && !handoverForm.value.anchorTouched) handoverForm.value.anchorDate = v
})
async function saveHandover() {
  saving.value = true
  try {
    const { anchorTouched: _a, ...body } = handoverForm.value
    const r = await $fetch(`/api/system-projects/${id.value}/handover`, { method: 'POST', body })
    handoverForm.value = null
    await refresh()
    useToast().success(r.subscription ? 'BAST dicatat. Langganan pemeliharaan dibuat.' : 'BAST dicatat.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal mencatat BAST')
  } finally {
    saving.value = false
  }
}

// ---------- Bagikan penawaran ----------
const { busy: shareBusy, share } = useSystemShare()
function shareQuote(q, mode = 'share') {
  return share(`/api/system-quotes/${q.id}/share`, { title: `Penawaran ${q.number}`, mode })
}

// Aksi utama di header, sesuai tahap & status kontrak.
const primary = computed(() => {
  const p = project.value
  if (!p) return null
  if (isClosed.value) return { label: 'Buka kembali', icon: ArrowUturnLeftIcon, run: () => setStage('prospect', 'Buka kembali proyek sebagai prospek?', { title: 'Buka kembali', confirmText: 'Buka kembali', variant: 'primary' }) }
  if (investment.value) {
    if (['uat', 'handover'].includes(p.stage) && !p.handoverAt) return { label: 'Catat serah terima', icon: DocumentCheckIcon, run: openHandover }
    if (p.stage === 'maintenance' || p.handoverAt) {
      return { label: 'Catat hasil', icon: PlusIcon, run: () => { tab.value = 'ringkasan'; nextTick(() => investmentRef.value?.openAdd()) } }
    }
    if (nextStage.value) return { label: `Lanjut ke ${nextStage.value.label}`, icon: ArrowRightIcon, run: () => setStage(nextStage.value.value) }
    return null
  }
  if (needsContract.value) return { label: 'Buat kontrak', icon: DocumentCheckIcon, run: openContract }
  if (!p.quotes.length) return { label: 'Penawaran baru', icon: PlusIcon, run: () => createQuote() }
  if (needsHandover.value && ['uat', 'handover'].includes(p.stage)) return { label: 'Catat BAST', icon: DocumentCheckIcon, run: openHandover }
  if (nextStage.value && !(p.stage === 'handover' && !p.handoverAt)) {
    return { label: `Lanjut ke ${nextStage.value.label}`, icon: ArrowRightIcon, run: () => setStage(nextStage.value.value) }
  }
  return null
})

const metaLine = computed(() => {
  const p = project.value || {}
  return [
    investment.value ? `Partner ${p.customerName}` : p.customerName,
    p.picName && `PIC ${p.picName}`,
    p.contractNumber && `Kontrak ${p.contractNumber}`,
    p.startedAt && `Mulai ${formatDate(p.startedAt)}`,
    p.handoverAt ? `BAST ${formatDate(p.handoverAt)}` : p.targetHandoverAt && `Target serah terima ${formatDate(p.targetHandoverAt)}`
  ].filter(Boolean)
})

const approvedQuoteRow = computed(() => (project.value?.quotes || []).find((q) => q.status === 'approved') || null)
</script>

<template>
  <div v-if="project" class="space-y-4">
    <nav class="text-xs text-ink-500 flex items-center gap-1.5 min-w-0">
      <NuxtLink to="/system-projects" class="hover:text-ink-800">Proyek Sistem</NuxtLink>
      <span>/</span>
      <span class="truncate text-ink-700">{{ project.name }}</span>
    </nav>

    <div class="flex flex-col lg:flex-row lg:items-start lg:justify-between gap-3">
      <div class="min-w-0 flex-1">
        <div class="flex items-center gap-2 flex-wrap">
          <h1 class="text-xl sm:text-2xl font-bold">{{ project.name }}</h1>
          <span class="badge" :class="systemStageBadge(project.stage)">{{ stageLabel(project.stage) }}</span>
          <span v-if="investment" class="badge bg-violet-50 text-violet-700">Investasi</span>
        </div>
        <p class="text-sm text-ink-500 mt-0.5">
          <template v-for="(m, i) in metaLine" :key="i"><span v-if="i" class="mx-1.5 text-ink-300">·</span>{{ m }}</template>
          <span v-if="project.kind" class="mx-1.5 text-ink-300">·</span>{{ project.kind }}
        </p>
      </div>
      <div class="flex gap-2 flex-wrap lg:flex-nowrap lg:shrink-0">
        <button v-if="approvedQuoteRow" type="button" class="btn-secondary" :disabled="shareBusy" title="Bagikan penawaran disetujui ke klien" @click="shareQuote(approvedQuoteRow)">
          <ShareIcon class="w-4 h-4" /><span class="hidden sm:inline">Bagikan</span>
        </button>
        <button type="button" class="btn-secondary" @click="openEdit"><PencilSquareIcon class="w-4 h-4" /><span class="hidden sm:inline">Ubah</span></button>
        <div ref="moreTrigger" class="relative">
          <button type="button" class="btn-secondary !px-2.5" aria-label="Lainnya" :aria-expanded="moreOpen" @click.stop="toggleMore">
            <EllipsisHorizontalIcon class="w-4 h-4" />
          </button>
          <Teleport to="body">
            <div v-if="moreOpen" ref="morePanel" class="panel p-1 shadow-lg w-52" :style="morePanelStyle" @click.stop>
              <template v-if="!isClosed">
                <button v-if="['prospect', 'quote'].includes(project.stage)" type="button" class="w-full text-left px-3 py-2 text-sm rounded hover:bg-ink-50" @click="moreAction(() => setStage('lost', 'Tandai proyek kalah / tidak jadi?', { title: 'Tandai kalah', confirmText: 'Ya, kalah', variant: 'warning' }))">Tandai kalah</button>
                <button type="button" class="w-full text-left px-3 py-2 text-sm rounded hover:bg-ink-50" @click="moreAction(() => setStage('cancelled', 'Batalkan proyek ini?', { title: 'Batalkan proyek', confirmText: 'Ya, batalkan', variant: 'warning' }))">Batalkan proyek</button>
              </template>
              <button v-if="isAdmin" type="button" class="w-full text-left px-3 py-2 text-sm rounded text-red-600 hover:bg-red-50 inline-flex items-center gap-2" @click="moreAction(removeProject)">
                <TrashIcon class="w-4 h-4" />Hapus proyek
              </button>
              <p v-if="isClosed && !isAdmin" class="px-3 py-2 text-xs text-ink-500">Tidak ada aksi lain.</p>
            </div>
          </Teleport>
        </div>
        <button v-if="primary" type="button" class="btn-primary" @click="primary.run()">
          <component :is="primary.icon" class="w-4 h-4" />{{ primary.label }}
        </button>
      </div>
    </div>

    <!-- Tahap bernomor dengan panah (HP: ringkas) -->
    <div class="panel p-3 sm:hidden">
      <div class="flex gap-1">
        <span
          v-for="(s, i) in stages"
          :key="s.value"
          class="h-1.5 flex-1 rounded-full"
          :class="isClosed ? 'bg-red-200' : i < stageIndex ? 'bg-teal-600' : i === stageIndex ? 'bg-accent-600' : 'bg-ink-200'"
        />
      </div>
      <div class="mt-2 flex items-center justify-between gap-2 text-sm">
        <span v-if="isClosed" class="text-red-700">Proyek {{ stageLabel(project.stage).toLowerCase() }}</span>
        <span v-else>Tahap {{ stageIndex + 1 }}/{{ stages.length }} · <b>{{ stageLabel(project.stage) }}</b></span>
        <span v-if="nextStage && !isClosed" class="text-xs text-ink-500">berikutnya {{ nextStage.label }}</span>
      </div>
    </div>
    <div class="panel px-3 py-3 overflow-x-auto hidden sm:block">
      <div v-if="isClosed" class="mb-2 rounded-md bg-red-50 px-3 py-2 text-sm text-red-700">
        Proyek ditandai <b>{{ stageLabel(project.stage) }}</b>. Buka kembali kalau klien melanjutkan.
      </div>
      <ol class="grid items-center" :class="[isClosed ? 'opacity-60' : '', stages.length > 5 ? 'min-w-[720px]' : 'min-w-[520px]']" :style="{ gridTemplateColumns: `repeat(${stages.length - 1}, minmax(0, 1fr) auto) minmax(0, 1fr)` }">
        <template v-for="(s, i) in stages" :key="s.value">
          <li>
            <button
              type="button"
              class="w-full flex flex-col items-center gap-1 px-1 py-1 rounded-md hover:bg-ink-50 disabled:hover:bg-transparent"
              :disabled="i === stageIndex || isClosed"
              :title="i === stageIndex ? s.label : `Pindah ke ${s.label}`"
              @click="setStage(s.value, `Pindahkan proyek ke tahap ${s.label}?`)"
            >
              <span
                class="w-7 h-7 rounded-full grid place-items-center text-xs font-semibold border-2"
                :class="i < stageIndex ? 'bg-teal-600 border-teal-600 text-white' : i === stageIndex ? 'bg-accent-600 border-accent-600 text-white' : 'bg-white border-ink-300 text-ink-500'"
              >
                <CheckIcon v-if="i < stageIndex" class="w-3.5 h-3.5" />
                <template v-else>{{ i + 1 }}</template>
              </span>
              <span class="text-xs sm:text-sm whitespace-nowrap" :class="i === stageIndex ? 'font-semibold text-ink-900' : i < stageIndex ? 'text-ink-800' : 'text-ink-500'">{{ s.label }}</span>
            </button>
          </li>
          <li v-if="i < stages.length - 1" aria-hidden="true" class="flex justify-center px-1">
            <ArrowRightIcon class="w-4 h-4" :class="i < stageIndex ? 'text-teal-600' : 'text-ink-300'" />
          </li>
        </template>
      </ol>
    </div>

    <div class="flex gap-1 overflow-x-auto border-b border-ink-200">
      <button
        v-for="t in tabs"
        :key="t.id"
        type="button"
        class="px-3 py-2 text-sm whitespace-nowrap border-b-2 -mb-px"
        :class="tab === t.id ? 'border-accent-600 text-accent-700 font-semibold' : 'border-transparent text-ink-500 hover:text-ink-800'"
        @click="tab = t.id"
      >
        {{ t.label }}<span v-if="t.count" class="ml-1 text-xs text-ink-400">({{ t.count }})</span>
      </button>
    </div>

    <div class="grid grid-cols-1 gap-4 items-start" :class="showAside ? 'lg:grid-cols-[minmax(0,1fr)_340px]' : ''">
      <div class="min-w-0 space-y-4">
        <SystemProjectInvestment
          v-if="tab === 'ringkasan' && investment"
          ref="investmentRef"
          :project="project"
          @changed="refresh"
          @edit="openEdit"
          @go="go"
        />
        <SystemProjectOverview
          v-else-if="tab === 'ringkasan'"
          :project="project"
          :creating="creating"
          @go="go"
          @contract="openContract"
          @handover="openHandover"
          @edit="openEdit"
          @create-quote="createQuote"
          @share-quote="shareQuote"
        />

        <div v-else-if="tab === 'penawaran'" class="panel">
          <div class="panel-header">
            <span class="panel-title">Penawaran</span>
            <button type="button" class="btn-secondary" :disabled="creating" @click="createQuote()">
              <PlusIcon class="w-4 h-4" />Penawaran baru
            </button>
          </div>
          <div class="overflow-x-auto">
            <table class="table-std">
              <thead>
                <tr>
                  <th>Nomor</th>
                  <th>Status</th>
                  <th class="text-right">Modul</th>
                  <th class="text-right">Nilai</th>
                  <th></th>
                </tr>
              </thead>
              <tbody>
                <tr v-for="q in project.quotes" :key="q.id" :class="q.status === 'replaced' ? 'opacity-60' : ''">
                  <td>
                    <NuxtLink :to="`/system-projects/quotes/${q.id}`" class="font-mono text-sm hover:underline">{{ q.number }} v{{ q.version }}</NuxtLink>
                    <div class="text-xs text-ink-500">{{ formatDate(q.createdAt) }}<span v-if="q.changeNote"> · {{ q.changeNote }}</span></div>
                  </td>
                  <td><span class="badge" :class="systemQuoteStatusBadge(q.status)">{{ systemQuoteStatusLabel(q.status) }}</span></td>
                  <td class="num">{{ q.moduleCount }}<span class="text-xs text-ink-400"> · {{ q.totalDays }} hr</span></td>
                  <td class="num">
                    {{ formatIDR(q.total) }}
                    <div v-if="q.recurringTotal" class="text-xs text-ink-500">+ {{ formatIDR(q.recurringTotal) }}/{{ q.recurringCycle === 'yearly' ? 'thn' : 'bln' }}</div>
                  </td>
                  <td class="text-right whitespace-nowrap">
                    <div class="btn-actions justify-end">
                      <button v-if="q.status !== 'replaced'" type="button" class="btn-action" :disabled="shareBusy" title="Bagikan ke klien (hanya per modul)" @click="shareQuote(q)">
                        <ShareIcon class="w-3.5 h-3.5" />
                      </button>
                      <button v-if="q.status !== 'replaced'" type="button" class="btn-action" :disabled="creating" title="Buat versi baru dari penawaran ini" @click="createQuote(q.id)">
                        <DocumentTextIcon class="w-3.5 h-3.5" />Versi baru
                      </button>
                    </div>
                  </td>
                </tr>
                <tr v-if="!project.quotes.length">
                  <td colspan="5" class="text-center text-ink-500 py-6">Belum ada penawaran. Buat dari template modul.</td>
                </tr>
              </tbody>
            </table>
          </div>
        </div>

        <template v-else-if="tab === 'lingkup'">
          <SystemProjectModules :project="project" @changed="refresh" />
          <SystemProjectChangeRequests v-if="!investment" :project="project" @changed="refresh" />
        </template>
        <SystemProjectPayments v-else-if="tab === 'termin'" :project="project" @changed="refresh" />
        <SystemProjectSubscription v-else-if="tab === 'langganan'" :project="project" @handover="openHandover" />
        <SystemProjectCosts v-else-if="tab === 'biaya'" :project="project" @changed="refresh" />
        <SystemProjectRevenueShare v-else-if="tab === 'bagi-hasil'" :project="project" @changed="refresh" @go="go" />
        <SystemProjectDocuments v-else-if="tab === 'dokumen'" :project="project" @changed="refresh" />
      </div>

      <aside v-if="showAside" class="lg:sticky lg:top-4">
        <SystemProjectAside :project="project" @go="go" @handover="openHandover" />
      </aside>
    </div>

    <AppModal v-if="contractForm" title="Buat kontrak" @close="contractForm = null">
      <form class="space-y-3" @submit.prevent="saveContract">
        <p class="text-sm text-ink-600">
          Dari {{ exec.approvedQuote.number }} v{{ exec.approvedQuote.version }}: termin pembayaran & modul disalin, proyek pindah ke tahap Pengembangan.
        </p>
        <div><label class="label">Nomor kontrak / SPK</label><input v-model="contractForm.contractNumber" class="input" :placeholder="`KTR/${exec.approvedQuote.number}`" /></div>
        <div class="grid grid-cols-2 gap-3">
          <div><label class="label">Mulai pengerjaan</label><DateInput v-model="contractForm.startedAt" /></div>
          <div><label class="label">Target serah terima</label><DateInput v-model="contractForm.targetHandoverAt" /></div>
        </div>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="contractForm = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving"><DocumentCheckIcon class="w-4 h-4" />Buat kontrak</button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="handoverForm" :title="investment ? 'Serah terima ke partner' : 'Serah terima (BAST)'" @close="handoverForm = null">
      <form class="space-y-3" @submit.prevent="saveHandover">
        <div><label class="label">Tanggal BAST</label><DateInput v-model="handoverForm.handoverAt" /></div>
        <p v-if="investment" class="text-sm text-ink-600">
          Sistem diserahkan ke <b>{{ project.customerName }}</b> dan proyek pindah ke tahap <b>Berjalan di partner</b>.
          Setelah itu, catat setiap hasil yang diterima lewat tombol <b>Catat hasil</b>.
        </p>
        <label v-else-if="recurringTotal" class="flex items-start gap-2 text-sm">
          <input v-model="handoverForm.createSubscription" type="checkbox" class="mt-0.5" />
          <span>Buat langganan pemeliharaan <b class="num">{{ formatIDR(recurringTotal) }}</b> / {{ recurringCycleWord }} dari biaya berulang di penawaran disetujui</span>
        </label>
        <p v-else class="text-sm text-ink-500">Penawaran disetujui tidak punya biaya berulang — tidak ada langganan yang dibuat.</p>
        <div v-if="!investment && recurringTotal && handoverForm.createSubscription">
          <label class="label">Jatuh tempo pertama</label>
          <DateInput v-model="handoverForm.anchorDate" @update:model-value="handoverForm.anchorTouched = true" />
          <p class="text-xs text-ink-500 mt-1">Default = tanggal BAST. Tagihan dibuat otomatis H-7 sebelum jatuh tempo, digabung per klien.</p>
        </div>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="handoverForm = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving"><DocumentCheckIcon class="w-4 h-4" />Catat BAST</button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="editing" title="Ubah proyek" size="lg" @close="editing = null">
      <form class="space-y-3" @submit.prevent="saveInfo">
        <div class="grid grid-cols-1 sm:grid-cols-2 gap-3">
          <div class="sm:col-span-2"><label class="label">Nama proyek</label><input v-model="editing.name" class="input" required /></div>
          <div class="sm:col-span-2">
            <label class="label">Jenis proyek</label>
            <AppSelect v-model="editing.businessModel" :options="BUSINESS_MODELS.map((m) => ({ value: m.value, label: m.label, hint: m.hint }))" />
          </div>
          <div><label class="label">{{ editing.businessModel === 'investment' ? 'Partner' : 'Klien' }}</label><input v-model="editing.customerName" class="input" required /></div>
          <div><label class="label">{{ editing.businessModel === 'investment' ? 'Kontak partner' : 'Kontak klien' }}</label><input v-model="editing.customerContact" class="input" /></div>
          <div class="sm:col-span-2"><label class="label">{{ editing.businessModel === 'investment' ? 'Alamat partner' : 'Alamat klien' }}</label><input v-model="editing.customerAddress" class="input" /></div>
          <template v-if="editing.businessModel === 'investment'">
            <div class="sm:col-span-2">
              <label class="label">Skema kesepakatan dengan partner</label>
              <textarea v-model="editing.partnerTerms" class="input" rows="3" placeholder="mis. Bagi hasil 5% omzet, minimal Rp 1 jt/bln. Server ditanggung partner. Kode tetap milik kami. Kontrak 3 tahun." />
            </div>
            <div class="sm:col-span-2">
              <label class="label">Nilai kerja tim (non-kas, opsional)</label>
              <IdrInput :model-value="editing.laborValue ?? 0" @update:model-value="(v) => (editing.laborValue = v || null)" />
              <p class="text-xs text-ink-500 mt-1">Perkiraan nilai waktu tim sendiri yang ditanam. Tidak memotong kas; hanya untuk melihat total investasi.</p>
            </div>
          </template>
          <div><label class="label">Jenis sistem</label><input v-model="editing.kind" class="input" /></div>
          <div><label class="label">PIC internal</label><input v-model="editing.picName" class="input" /></div>
          <div><label class="label">Tim</label><input v-model="editing.team" class="input" placeholder="Nama developer, designer…" /></div>
          <div v-if="editing.businessModel !== 'investment'">
            <label class="label">Perkiraan nilai</label>
            <IdrInput :model-value="editing.estimatedValue ?? 0" @update:model-value="(v) => (editing.estimatedValue = v || null)" />
          </div>
          <div><label class="label">Langkah berikutnya</label><input v-model="editing.nextAction" class="input" /></div>
          <div><label class="label">Tanggal langkah berikutnya</label><DateInput v-model="editing.nextActionDate" /></div>
          <div><label class="label">{{ editing.businessModel === 'investment' ? 'No. perjanjian' : 'No. kontrak' }}</label><input v-model="editing.contractNumber" class="input" /></div>
          <div><label class="label">Mulai pengerjaan</label><DateInput v-model="editing.startedAt" /></div>
          <div><label class="label">Target serah terima</label><DateInput v-model="editing.targetHandoverAt" /></div>
          <div><label class="label">Tanggal serah terima (BAST)</label><DateInput v-model="editing.handoverAt" /></div>
        </div>
        <div><label class="label">Kebutuhan / ringkasan</label><textarea v-model="editing.description" class="input" rows="3" /></div>
        <div><label class="label">Catatan internal</label><textarea v-model="editing.notes" class="input" rows="2" /></div>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="editing = null"><XMarkIcon class="w-4 h-4" />Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving"><CheckIcon class="w-4 h-4" />Simpan</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
