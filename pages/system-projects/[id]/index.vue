<script setup>
import {
  PencilSquareIcon, TrashIcon, CheckIcon, DocumentTextIcon, ShareIcon, ArrowUturnLeftIcon, PlusIcon,
  XCircleIcon, NoSymbolIcon, ArrowsRightLeftIcon
} from '@heroicons/vue/24/outline'
import { SYSTEM_PROJECT_STAGES, systemStageLabel, systemStageBadge } from '~/utils/systemQuote.js'
import { BUSINESS_MODELS, INVESTMENT_STAGES, isInvestment } from '~/utils/systemInvestment.js'

const route = useRoute()
const id = computed(() => route.params.id)
const today = todayStr()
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
const FIELDS = ['name', 'customerId', 'customerName', 'customerContact', 'customerAddress', 'picName', 'kind', 'description', 'estimatedValue',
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

const tabBar = ref(null)
function showActiveTab() {
  const bar = tabBar.value
  const el = bar?.querySelector('.tab--active')
  if (el) bar.scrollLeft = el.offsetLeft - (bar.clientWidth - el.clientWidth) / 2
}
onMounted(showActiveTab)
watch(tab, () => nextTick(showActiveTab))

const stagePicker = ref(false)
function moveStage(st) {
  stagePicker.value = false
  setStage(st.value, `Pindahkan proyek ke tahap ${st.label}?`)
}

// ---------- Kontrak ----------
const exec = computed(() => project.value?.execution)
const needsContract = computed(() => exec.value?.approvedQuote && !exec.value.contractCreated && !isClosed.value)
const contractForm = ref(null)
function openContract() {
  const p = project.value
  contractForm.value = {
    contractNumber: p.contractNumber || '',
    startedAt: p.startedAt || todayStr(),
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
    useToast().success('Kontrak dibuat. Termin dan modul disalin dari penawaran.')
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
  const today = todayStr()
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
    if (['uat', 'handover'].includes(p.stage) && !p.handoverAt) return { label: 'Catat serah terima', short: 'Serah terima', icon: DocumentTextIcon, run: openHandover }
    if (p.stage === 'maintenance' || p.handoverAt) {
      return { label: 'Catat hasil', short: 'Hasil', icon: PlusIcon, run: () => { tab.value = 'ringkasan'; nextTick(() => investmentRef.value?.openAdd()) } }
    }
    if (nextStage.value) return { label: `Lanjut ke ${nextStage.value.label.toLowerCase().replace('uat', 'UAT')}`, short: 'Lanjut', icon: CheckIcon, run: () => setStage(nextStage.value.value) }
    return null
  }
  if (needsContract.value) return { label: 'Buat kontrak', icon: DocumentTextIcon, run: openContract }
  if (!p.quotes.length) return { label: 'Penawaran baru', short: 'Penawaran', icon: PlusIcon, run: () => createQuote() }
  if (needsHandover.value && ['uat', 'handover'].includes(p.stage)) return { label: 'Catat BAST', icon: DocumentTextIcon, run: openHandover }
  if (nextStage.value && !(p.stage === 'handover' && !p.handoverAt)) {
    return { label: `Lanjut ke ${nextStage.value.label.toLowerCase().replace('uat', 'UAT')}`, short: 'Lanjut', icon: CheckIcon, run: () => setStage(nextStage.value.value) }
  }
  return null
})

const approvedQuoteRow = computed(() => (project.value?.quotes || []).find((q) => q.status === 'approved') || null)

const overdue = computed(() => !investment.value && (exec.value?.summary?.overdue || 0) > 0)
const menu = computed(() => {
  const p = project.value
  if (!p) return []
  return [
    approvedQuoteRow.value && { label: 'Bagikan penawaran', icon: ShareIcon, disabled: shareBusy.value, onClick: () => shareQuote(approvedQuoteRow.value) },
    { label: 'Ubah proyek', icon: PencilSquareIcon, onClick: openEdit },
    !isClosed.value && { label: 'Pindah tahap', icon: ArrowsRightLeftIcon, onClick: () => { stagePicker.value = true } },
    !isClosed.value && ['prospect', 'quote'].includes(p.stage) && { label: 'Tandai kalah', icon: XCircleIcon, onClick: () => setStage('lost', 'Tandai proyek kalah atau tidak jadi?', { title: 'Tandai kalah', confirmText: 'Ya, kalah', variant: 'warning' }) },
    !isClosed.value && { label: 'Batalkan proyek', icon: NoSymbolIcon, onClick: () => setStage('cancelled', 'Batalkan proyek ini?', { title: 'Batalkan proyek', confirmText: 'Ya, batalkan', variant: 'warning' }) },
    isAdmin.value && { label: 'Hapus proyek', icon: TrashIcon, danger: true, onClick: removeProject }
  ]
})
const dialogSubtitle = computed(() => `${project.value.name}, ${project.value.customerName}`)
</script>

<template>
  <div v-if="project" class="space-y-3 md:space-y-4">
    <div>
      <NuxtLink to="/system-projects" class="link-action">‹ Proyek Sistem</NuxtLink>
      <div class="mt-0.5 flex items-start justify-between gap-3">
        <h1 class="page-title min-w-0 break-words">{{ project.name }}</h1>
        <div class="flex shrink-0 items-center gap-2">
          <button v-if="investment" type="button" class="btn-secondary hidden md:inline-flex" @click="openEdit">Ubah</button>
          <button v-else-if="approvedQuoteRow" type="button" class="btn-secondary hidden md:inline-flex" :disabled="shareBusy" @click="shareQuote(approvedQuoteRow)">Bagikan penawaran</button>
          <button v-if="primary" type="button" class="btn-primary" @click="primary.run()">
            <component :is="primary.icon" /><span class="hidden sm:inline">{{ primary.label }}</span><span class="sm:hidden">{{ primary.short || primary.label }}</span>
          </button>
          <RowMenu :items="menu" label="Aksi proyek" />
        </div>
      </div>
      <div class="mt-1 flex flex-wrap items-center gap-2 text-sm text-ink-500">
        <span>{{ investment ? 'Partner ' : '' }}{{ project.customerName }}</span>
        <span v-if="investment" class="badge bg-violet-100 text-violet-700">Investasi</span>
        <span class="badge" :class="systemStageBadge(project.stage)">{{ stageLabel(project.stage) }}</span>
        <span v-if="overdue" class="badge bg-red-100 text-red-700">Termin terlambat</span>
      </div>
    </div>

    <p v-if="isClosed" class="note-box bg-red-100 text-red-700">Proyek ditandai {{ stageLabel(project.stage).toLowerCase() }}. Buka kembali kalau klien melanjutkan.</p>
    <SystemProjectProgress :project="project" :stages="stages" :investment="investment" :today="today" @stage="moveStage" />

    <div ref="tabBar" class="tab-bar relative" role="group" aria-label="Bagian proyek">
      <button v-for="t in tabs" :key="t.id" type="button" class="tab" :class="tab === t.id ? 'tab--active' : ''" :aria-pressed="tab === t.id" @click="tab = t.id">
        {{ t.label }}<span v-if="t.count" class="text-xs font-medium" :class="tab === t.id ? 'text-accent-500' : 'text-ink-500'">{{ t.count }}</span>
      </button>
    </div>

    <SystemProjectInvestment v-if="tab === 'ringkasan' && investment" ref="investmentRef" :project="project" :today="today" @changed="refresh" @edit="openEdit" @go="go" />
    <SystemProjectOverview
      v-else-if="tab === 'ringkasan'" :project="project" :today="today" :creating="creating"
      @go="go" @contract="openContract" @handover="openHandover" @edit="openEdit" @create-quote="createQuote" @share-quote="shareQuote"
    />
    <SystemProjectQuotes v-else-if="tab === 'penawaran'" :project="project" :today="today" :creating="creating" :share-busy="shareBusy" @create="createQuote" @share="shareQuote" />
    <SystemProjectModules v-else-if="tab === 'lingkup'" :project="project" @changed="refresh">
      <SystemProjectChangeRequests v-if="!investment" :project="project" :today="today" @changed="refresh" />
    </SystemProjectModules>
    <SystemProjectPayments v-else-if="tab === 'termin'" :project="project" :today="today" @changed="refresh" />
    <SystemProjectSubscription v-else-if="tab === 'langganan'" :project="project" :today="today" @handover="openHandover" />
    <SystemProjectCosts v-else-if="tab === 'biaya'" :project="project" :today="today" :investment="investment" @changed="refresh" />
    <SystemProjectRevenueShare v-else-if="tab === 'bagi-hasil'" :project="project" :today="today" @changed="refresh" @go="go" />
    <SystemProjectDocuments v-else :project="project" :today="today" @changed="refresh" />

    <AppModal v-if="stagePicker" title="Pindah tahap" :subtitle="dialogSubtitle" @close="stagePicker = false">
      <ul class="divide-y divide-ink-200">
        <li v-for="st in stages" :key="st.value">
          <button type="button" class="flex w-full items-center justify-between gap-3 py-3 text-left text-sm font-medium enabled:hover:text-accent-600" :disabled="st.value === project.stage" @click="moveStage(st)">
            {{ st.label }}<span v-if="st.value === project.stage" class="badge bg-accent-100 text-accent-700">Sekarang</span>
          </button>
        </li>
      </ul>
    </AppModal>

    <AppModal v-if="contractForm" title="Buat kontrak" :subtitle="`Dari ${exec.approvedQuote.number} versi ${exec.approvedQuote.version}, ${dialogSubtitle}`" @close="contractForm = null">
      <form class="space-y-4" @submit.prevent="saveContract">
        <label class="block"><span class="label">Nomor kontrak atau SPK</span><input v-model="contractForm.contractNumber" class="input" :placeholder="`KTR/${exec.approvedQuote.number}`" /></label>
        <div class="grid grid-cols-2 gap-4">
          <div class="date-field min-w-0"><span class="label">Mulai pengerjaan</span><DateInput v-model="contractForm.startedAt" /></div>
          <div class="date-field min-w-0"><span class="label">Target serah terima</span><DateInput v-model="contractForm.targetHandoverAt" /></div>
        </div>
        <p class="note-box bg-accent-100 text-accent-700">Termin pembayaran dan modul disalin dari penawaran. Proyek pindah ke tahap Pengembangan.</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="contractForm = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving"><DocumentTextIcon />Buat kontrak</button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="handoverForm" :title="investment ? 'Serah terima ke partner' : 'Serah terima (BAST)'" :subtitle="dialogSubtitle" @close="handoverForm = null">
      <form class="space-y-4" @submit.prevent="saveHandover">
        <div class="date-field"><span class="label">Tanggal BAST</span><DateInput v-model="handoverForm.handoverAt" required /></div>
        <p v-if="investment" class="note-box bg-accent-100 text-accent-700">Proyek pindah ke tahap Berjalan di partner. Setelah itu, catat setiap hasil lewat tombol Catat hasil.</p>
        <label v-else-if="recurringTotal" class="flex cursor-pointer items-start gap-3">
          <input v-model="handoverForm.createSubscription" type="checkbox" class="mt-0.5 h-5 w-5 shrink-0 accent-accent-500" />
          <span><span class="block text-sm font-medium">Buat langganan pemeliharaan {{ formatIDR(recurringTotal) }} per {{ recurringCycleWord }}</span><span class="block text-xs text-ink-500">Dari biaya berulang di penawaran yang disetujui</span></span>
        </label>
        <p v-else class="note-box bg-ink-50 text-ink-600">Penawaran yang disetujui tidak punya biaya berulang, jadi tidak ada langganan yang dibuat.</p>
        <div v-if="!investment && recurringTotal && handoverForm.createSubscription" class="date-field">
          <span class="label">Jatuh tempo pertama</span>
          <DateInput v-model="handoverForm.anchorDate" required @update:model-value="handoverForm.anchorTouched = true" />
          <p class="mt-1 text-xs text-ink-500">Tagihan dibuat otomatis 7 hari sebelum jatuh tempo dan digabung per klien.</p>
        </div>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="handoverForm = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving"><DocumentTextIcon />Catat BAST</button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="editing" title="Ubah proyek" size="lg" @close="editing = null">
      <form class="space-y-4" @submit.prevent="saveInfo">
        <div class="grid grid-cols-2 gap-4">
          <label class="col-span-2 sm:col-span-1 block min-w-0"><span class="label">Nama proyek</span><input v-model="editing.name" class="input" required /></label>
          <div class="col-span-2 sm:col-span-1 min-w-0"><span class="label">Jenis proyek</span><AppSelect v-model="editing.businessModel" :options="BUSINESS_MODELS" required aria-label="Jenis proyek" /></div>
          <div class="min-w-0"><span class="label">{{ editing.businessModel === 'investment' ? 'Partner' : 'Klien' }}</span><CustomerPicker v-model:name="editing.customerName" v-model:id="editing.customerId" required /></div>
          <label class="block min-w-0"><span class="label">{{ editing.businessModel === 'investment' ? 'Kontak partner' : 'Kontak klien' }}</span><input v-model="editing.customerContact" class="input" /></label>
          <label class="col-span-2 block"><span class="label">{{ editing.businessModel === 'investment' ? 'Alamat partner' : 'Alamat klien' }}</span><input v-model="editing.customerAddress" class="input" /></label>
          <template v-if="editing.businessModel === 'investment'">
            <label class="col-span-2 block"><span class="label">Skema dengan partner</span><textarea v-model="editing.partnerTerms" class="input" rows="3" placeholder="Bagi hasil 5% omzet, minimal Rp 1.000.000 per bulan" /></label>
            <label class="col-span-2 block">
              <span class="label">Nilai kerja tim</span>
              <IdrInput :model-value="editing.laborValue ?? 0" @update:model-value="(v) => (editing.laborValue = v || null)" />
              <span class="mt-1 block text-xs text-ink-500">Perkiraan nilai waktu tim sendiri. Tidak memotong kas.</span>
            </label>
          </template>
          <label class="block min-w-0"><span class="label">Jenis sistem</span><input v-model="editing.kind" class="input" /></label>
          <label class="block min-w-0"><span class="label">PIC internal</span><input v-model="editing.picName" class="input" /></label>
          <label class="col-span-2 block"><span class="label">Tim</span><input v-model="editing.team" class="input" placeholder="Nama pengembang, desainer" /></label>
          <label v-if="editing.businessModel !== 'investment'" class="block min-w-0"><span class="label">Perkiraan nilai</span><IdrInput :model-value="editing.estimatedValue ?? 0" @update:model-value="(v) => (editing.estimatedValue = v || null)" /></label>
          <label class="block min-w-0" :class="editing.businessModel === 'investment' ? 'col-span-2' : ''"><span class="label">{{ editing.businessModel === 'investment' ? 'Nomor perjanjian' : 'Nomor kontrak' }}</span><input v-model="editing.contractNumber" class="input" /></label>
          <label class="block min-w-0"><span class="label">Langkah berikutnya</span><input v-model="editing.nextAction" class="input" /></label>
          <div class="date-field min-w-0"><span class="label">Tanggal</span><DateInput v-model="editing.nextActionDate" /></div>
          <div class="date-field min-w-0"><span class="label">Mulai pengerjaan</span><DateInput v-model="editing.startedAt" /></div>
          <div class="date-field min-w-0"><span class="label">Target serah terima</span><DateInput v-model="editing.targetHandoverAt" /></div>
          <div class="date-field col-span-2"><span class="label">Tanggal serah terima (BAST)</span><DateInput v-model="editing.handoverAt" placeholder="Belum ada" /></div>
          <label class="col-span-2 block"><span class="label">Kebutuhan</span><textarea v-model="editing.description" class="input" rows="3" /></label>
          <label class="col-span-2 block"><span class="label">Catatan internal</span><textarea v-model="editing.notes" class="input" rows="2" placeholder="Hanya terlihat oleh tim" /></label>
        </div>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="editing = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving"><CheckIcon />Simpan</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
