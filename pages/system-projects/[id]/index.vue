<script setup>
import {
  ArrowLeftIcon, PencilSquareIcon, TrashIcon, PlusIcon, DocumentDuplicateIcon,
  ChevronRightIcon, CheckIcon, XMarkIcon, ArrowRightIcon, ShareIcon, DocumentCheckIcon, ArrowPathRoundedSquareIcon
} from '@heroicons/vue/24/outline'
import {
  SYSTEM_PROJECT_STAGES, systemStageLabel, systemStageBadge,
  systemQuoteStatusLabel, systemQuoteStatusBadge
} from '~/utils/systemQuote.js'

const route = useRoute()
const id = computed(() => route.params.id)
const { data: project, refresh, error } = await useFetch(() => `/api/system-projects/${id.value}`)
if (error.value) throw createError({ statusCode: error.value.statusCode || 404, statusMessage: 'Proyek tidak ditemukan', fatal: true })

useHead({ title: () => project.value?.name || 'Proyek Sistem' })

const isAdmin = computed(() => useState('authUser').value?.role === 'admin')
const stageIndex = computed(() => SYSTEM_PROJECT_STAGES.findIndex((s) => s.value === project.value?.stage))
const isClosed = computed(() => ['lost', 'cancelled'].includes(project.value?.stage))
const nextStage = computed(() => (stageIndex.value >= 0 ? SYSTEM_PROJECT_STAGES[stageIndex.value + 1] : null))

const activeQuote = computed(() => {
  const qs = project.value?.quotes || []
  return qs.find((q) => q.status === 'approved') || qs.find((q) => q.status !== 'replaced') || null
})

async function setStage(stage, message) {
  if (message && !(await useConfirm().confirm(message))) return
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
  'nextAction', 'nextActionDate', 'contractNumber', 'startedAt', 'targetHandoverAt', 'handoverAt', 'team', 'notes']

function openEdit() {
  const p = project.value
  editing.value = Object.fromEntries(FIELDS.map((k) => [k, p[k] ?? (k === 'estimatedValue' ? null : '')]))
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
  return [
    { id: 'ringkasan', label: 'Ringkasan' },
    { id: 'penawaran', label: 'Penawaran', count: project.value?.quotes?.length },
    { id: 'modul', label: 'Modul & progres', count: ex?.modules.length },
    { id: 'termin', label: 'Termin & tagihan', count: ex?.payments.length },
    { id: 'cr', label: 'Change request', count: ex?.changeRequests.length },
    { id: 'biaya', label: 'Biaya', count: ex?.expenses.length },
    { id: 'dokumen', label: 'Dokumen', count: ex?.documents.length }
  ]
})
const tab = computed({
  get: () => (tabs.value.some((t) => t.id === route.query.tab) ? route.query.tab : 'ringkasan'),
  set: (v) => router.replace({ query: { ...route.query, tab: v } })
})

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

const info = computed(() => {
  const p = project.value || {}
  return [
    ['Klien', p.customerName],
    ['Kontak', p.customerContact],
    ['Alamat', p.customerAddress],
    ['Jenis sistem', p.kind],
    ['PIC internal', p.picName],
    ['Tim', p.team],
    ['No. kontrak', p.contractNumber],
    ['Mulai', p.startedAt && formatDate(p.startedAt)],
    ['Target serah terima', p.targetHandoverAt && formatDate(p.targetHandoverAt)],
    ['Serah terima (BAST)', p.handoverAt && formatDate(p.handoverAt)]
  ].filter(([, v]) => v)
})
</script>

<template>
  <div v-if="project" class="space-y-4">
    <NuxtLink to="/system-projects" class="text-sm text-ink-500 hover:text-ink-800 inline-flex items-center gap-1">
      <ArrowLeftIcon class="w-4 h-4" />Proyek Sistem
    </NuxtLink>

    <div class="flex items-start justify-between gap-3 flex-wrap">
      <div class="min-w-0">
        <div class="flex items-center gap-2 flex-wrap">
          <h1 class="text-xl font-bold">{{ project.name }}</h1>
          <span class="badge" :class="systemStageBadge(project.stage)">{{ systemStageLabel(project.stage) }}</span>
        </div>
        <p class="text-sm text-ink-500">{{ project.customerName }}<span v-if="project.kind"> · {{ project.kind }}</span></p>
      </div>
      <div class="flex gap-2 flex-wrap">
        <button type="button" class="btn-secondary" @click="openEdit"><PencilSquareIcon class="w-4 h-4" />Ubah</button>
        <button v-if="isAdmin" type="button" class="btn-secondary text-red-600" @click="removeProject"><TrashIcon class="w-4 h-4" /></button>
      </div>
    </div>

    <!-- Stepper tahap dengan panah -->
    <div class="panel p-3 overflow-x-auto">
      <div class="flex items-center min-w-max">
        <template v-for="(s, i) in SYSTEM_PROJECT_STAGES" :key="s.value">
          <button
            type="button"
            class="flex items-center gap-2 px-3 py-1.5 rounded-full text-xs font-medium border transition"
            :class="[
              i < stageIndex ? 'bg-teal-50 border-teal-200 text-teal-700' : '',
              i === stageIndex ? 'bg-ink-900 border-ink-900 text-white' : '',
              i > stageIndex || isClosed ? 'bg-white border-ink-200 text-ink-500 hover:border-ink-400' : ''
            ]"
            :title="`Pindah ke ${s.label}`"
            @click="i !== stageIndex && setStage(s.value, `Pindahkan proyek ke tahap ${s.label}?`)"
          >
            <span
              class="w-5 h-5 rounded-full grid place-items-center text-[10px]"
              :class="i < stageIndex && !isClosed ? 'bg-teal-600 text-white' : i === stageIndex ? 'bg-white text-ink-900' : 'bg-ink-100'"
            >
              <CheckIcon v-if="i < stageIndex && !isClosed" class="w-3 h-3" />
              <template v-else>{{ i + 1 }}</template>
            </span>
            {{ s.label }}
          </button>
          <ChevronRightIcon v-if="i < SYSTEM_PROJECT_STAGES.length - 1" class="w-4 h-4 mx-1 shrink-0" :class="i < stageIndex ? 'text-teal-500' : 'text-ink-300'" />
        </template>
      </div>
      <div class="flex flex-wrap items-center gap-2 mt-3 pt-3 border-t border-ink-100">
        <template v-if="!isClosed">
          <button v-if="nextStage" type="button" class="btn-primary" @click="setStage(nextStage.value)">
            Lanjut ke {{ nextStage.label }}<ArrowRightIcon class="w-4 h-4" />
          </button>
          <button v-if="['prospect', 'quote'].includes(project.stage)" type="button" class="btn-secondary" @click="setStage('lost', 'Tandai proyek kalah / tidak jadi?')">Kalah</button>
          <button type="button" class="btn-secondary" @click="setStage('cancelled', 'Batalkan proyek ini?')">Batal</button>
        </template>
        <button v-else type="button" class="btn-secondary" @click="setStage('prospect', 'Buka kembali proyek sebagai prospek?')">Buka kembali</button>
        <span v-if="project.nextAction" class="text-sm text-ink-600 ml-auto">
          Berikutnya: <b>{{ project.nextAction }}</b><span v-if="project.nextActionDate"> · {{ formatDate(project.nextActionDate) }}</span>
        </span>
      </div>
    </div>

    <div v-if="needsContract" class="panel p-3 flex flex-wrap items-center justify-between gap-3 bg-teal-50 border-teal-200">
      <div class="text-sm text-teal-800">
        <b>{{ exec.approvedQuote.number }} v{{ exec.approvedQuote.version }}</b> sudah disetujui. Buat kontrak untuk menyalin termin pembayaran & modul pengerjaan.
      </div>
      <button type="button" class="btn-primary" @click="openContract"><DocumentCheckIcon class="w-4 h-4" />Buat kontrak</button>
    </div>

    <div v-if="needsHandover" class="panel p-3 flex flex-wrap items-center justify-between gap-3 bg-emerald-50 border-emerald-200">
      <div class="text-sm text-emerald-800">
        Sudah siap diserahkan? Catat <b>BAST</b> — proyek pindah ke Pemeliharaan<span v-if="recurringTotal"> dan langganan {{ formatIDR(recurringTotal) }}/{{ recurringCycleWord }} mulai ditagih mengikuti tanggal BAST</span>.
      </div>
      <button type="button" class="btn-primary" @click="openHandover"><DocumentCheckIcon class="w-4 h-4" />Catat BAST</button>
    </div>
    <div v-if="project.subscriptions?.length" class="panel p-3 flex flex-wrap items-center gap-2 text-sm">
      <ArrowPathRoundedSquareIcon class="w-4 h-4 text-teal-600" />
      <span class="text-ink-600">Langganan:</span>
      <NuxtLink v-for="s in project.subscriptions" :key="s.id" :to="`/subscriptions/${s.id}`" class="text-accent-700 hover:underline font-medium">
        {{ s.name }}
      </NuxtLink>
    </div>

    <div class="flex gap-1 overflow-x-auto border-b border-ink-200 -mb-1">
      <button
        v-for="t in tabs"
        :key="t.id"
        type="button"
        class="px-3 py-2 text-sm whitespace-nowrap border-b-2 -mb-px"
        :class="tab === t.id ? 'border-accent-600 text-accent-700 font-medium' : 'border-transparent text-ink-500 hover:text-ink-800'"
        @click="tab = t.id"
      >
        {{ t.label }}<span v-if="t.count" class="ml-1 text-xs text-ink-400">{{ t.count }}</span>
      </button>
    </div>

    <SystemProjectModules v-if="tab === 'modul'" :project="project" @changed="refresh" />
    <SystemProjectPayments v-else-if="tab === 'termin'" :project="project" @changed="refresh" />
    <SystemProjectChangeRequests v-else-if="tab === 'cr'" :project="project" @changed="refresh" />
    <SystemProjectCosts v-else-if="tab === 'biaya'" :project="project" @changed="refresh" />
    <SystemProjectDocuments v-else-if="tab === 'dokumen'" :project="project" @changed="refresh" />

    <div v-else class="grid grid-cols-1 lg:grid-cols-3 gap-4">
      <div class="lg:col-span-2 space-y-4">
        <div v-if="tab === 'ringkasan' && exec?.contractCreated" class="grid grid-cols-2 gap-3">
          <button type="button" class="panel p-3 text-left hover:border-ink-400" @click="tab = 'modul'">
            <div class="text-xs text-ink-500">Progres pengerjaan</div>
            <div class="text-lg font-bold font-mono tabular-nums">{{ exec.summary.progress }}%</div>
            <div class="h-1.5 rounded-full bg-ink-100 mt-1 overflow-hidden"><div class="h-full bg-teal-500" :style="{ width: `${exec.summary.progress}%` }" /></div>
          </button>
          <button type="button" class="panel p-3 text-left hover:border-ink-400" @click="tab = 'termin'">
            <div class="text-xs text-ink-500">Pembayaran</div>
            <div class="text-lg font-bold font-mono tabular-nums">{{ formatIDR(exec.summary.paid) }}</div>
            <div class="text-xs" :class="exec.summary.overdue ? 'text-red-600' : 'text-ink-400'">
              {{ exec.summary.paidPercent }}% · sisa {{ formatIDR(exec.summary.remaining) }}<span v-if="exec.summary.overdue"> · ada yang lewat jatuh tempo</span>
            </div>
          </button>
        </div>
        <div v-if="tab === 'penawaran' || !exec?.contractCreated" class="panel">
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
                        <DocumentDuplicateIcon class="w-3.5 h-3.5" />Versi baru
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

        <div v-if="tab === 'ringkasan' && (project.description || project.notes)" class="panel p-4 space-y-3 text-sm">
          <div v-if="project.description">
            <div class="text-xs font-semibold text-ink-500 uppercase tracking-wide mb-1">Kebutuhan</div>
            <p class="whitespace-pre-line">{{ project.description }}</p>
          </div>
          <div v-if="project.notes">
            <div class="text-xs font-semibold text-ink-500 uppercase tracking-wide mb-1">Catatan internal</div>
            <p class="whitespace-pre-line text-ink-600">{{ project.notes }}</p>
          </div>
        </div>
      </div>

      <div class="space-y-4">
        <div class="panel p-4 space-y-1">
          <div class="text-xs text-ink-500">{{ exec?.contractCreated ? 'Nilai kontrak' : 'Nilai proyek' }}</div>
          <div class="text-2xl font-bold font-mono tabular-nums">{{ formatIDR(exec?.contractCreated ? exec.summary.contractValue : activeQuote?.total ?? project.estimatedValue ?? 0) }}</div>
          <div v-if="activeQuote" class="text-xs text-ink-500">
            {{ activeQuote.number }} v{{ activeQuote.version }} · {{ systemQuoteStatusLabel(activeQuote.status) }}
          </div>
          <div v-else-if="project.estimatedValue" class="text-xs text-ink-500">Perkiraan awal</div>
          <div v-if="activeQuote?.recurringTotal" class="text-sm pt-2">
            + <span class="num">{{ formatIDR(activeQuote.recurringTotal) }}</span> / {{ activeQuote.recurringCycle === 'yearly' ? 'tahun' : 'bulan' }} pemeliharaan
          </div>
        </div>
        <div class="panel">
          <div class="panel-header"><span class="panel-title">Info proyek</span></div>
          <dl class="p-4 space-y-2 text-sm">
            <div v-for="[label, value] in info" :key="label" class="flex justify-between gap-3">
              <dt class="text-ink-500 shrink-0">{{ label }}</dt>
              <dd class="text-right">{{ value }}</dd>
            </div>
          </dl>
        </div>
      </div>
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

    <AppModal v-if="handoverForm" title="Serah terima (BAST)" @close="handoverForm = null">
      <form class="space-y-3" @submit.prevent="saveHandover">
        <div><label class="label">Tanggal BAST</label><DateInput v-model="handoverForm.handoverAt" /></div>
        <label v-if="recurringTotal" class="flex items-start gap-2 text-sm">
          <input v-model="handoverForm.createSubscription" type="checkbox" class="mt-0.5" />
          <span>Buat langganan pemeliharaan <b class="num">{{ formatIDR(recurringTotal) }}</b> / {{ recurringCycleWord }} dari biaya berulang di penawaran disetujui</span>
        </label>
        <p v-else class="text-sm text-ink-500">Penawaran disetujui tidak punya biaya berulang — tidak ada langganan yang dibuat.</p>
        <div v-if="recurringTotal && handoverForm.createSubscription">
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
          <div><label class="label">Klien</label><input v-model="editing.customerName" class="input" required /></div>
          <div><label class="label">Kontak klien</label><input v-model="editing.customerContact" class="input" /></div>
          <div class="sm:col-span-2"><label class="label">Alamat klien</label><input v-model="editing.customerAddress" class="input" /></div>
          <div><label class="label">Jenis sistem</label><input v-model="editing.kind" class="input" /></div>
          <div><label class="label">PIC internal</label><input v-model="editing.picName" class="input" /></div>
          <div><label class="label">Tim</label><input v-model="editing.team" class="input" placeholder="Nama developer, designer…" /></div>
          <div>
            <label class="label">Perkiraan nilai</label>
            <IdrInput :model-value="editing.estimatedValue ?? 0" @update:model-value="(v) => (editing.estimatedValue = v || null)" />
          </div>
          <div><label class="label">Langkah berikutnya</label><input v-model="editing.nextAction" class="input" /></div>
          <div><label class="label">Tanggal langkah berikutnya</label><DateInput v-model="editing.nextActionDate" /></div>
          <div><label class="label">No. kontrak</label><input v-model="editing.contractNumber" class="input" /></div>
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
