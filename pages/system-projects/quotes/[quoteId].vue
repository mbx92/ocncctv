<script setup>
import {
  PlusIcon, TrashIcon, XMarkIcon, CheckIcon, PaperAirplaneIcon, ArrowPathIcon, ArrowUturnLeftIcon, XCircleIcon,
  DocumentDuplicateIcon, ShareIcon, DocumentTextIcon, ArrowUpIcon, ArrowDownIcon, MagnifyingGlassIcon
} from '@heroicons/vue/24/outline'
import {
  systemQuoteTotals, systemQuoteStatusLabel, systemQuoteStatusBadge, SYSTEM_TERM_TRIGGERS
} from '~/utils/systemQuote.js'
import { CYCLE_OPTIONS } from '~/utils/subscriptions.js'

const route = useRoute()
const quoteId = computed(() => route.params.quoteId)
const { data: quote, refresh, error } = await useFetch(() => `/api/system-quotes/${quoteId.value}`)
if (error.value) throw createError({ statusCode: error.value.statusCode || 404, statusMessage: 'Penawaran tidak ditemukan', fatal: true })
const { data: roles } = await useFetch('/api/system-roles', { default: () => [] })
const { data: templates } = await useFetch('/api/system-module-templates', { default: () => [] })

useHead({ title: () => (quote.value ? `${quote.value.number} versi ${quote.value.version}` : 'Penawaran') })

const roleById = computed(() => new Map((roles.value || []).map((r) => [r.id, r])))
const activeRoles = computed(() => (roles.value || []).filter((r) => r.active))

// ---------- Form lokal ----------
const form = ref(null)
const savedSnapshot = ref('')
const dirty = computed(() => !!form.value && JSON.stringify(form.value) !== savedSnapshot.value)

function fromServer(q) {
  return {
    validUntil: q.validUntil || '',
    recurringCycle: q.recurringCycle,
    discount: q.discount || 0,
    changeNote: q.changeNote || '',
    termsText: q.termsText || '',
    modules: q.modules.map((m) => ({
      templateId: m.templateId,
      name: m.name,
      description: m.description || '',
      roles: m.roles.map((r) => ({ roleId: r.roleId, roleName: r.roleName, days: r.days, dayRate: r.dayRate, dayCost: r.dayCost }))
    })),
    fixedItems: q.fixedItems.map((f) => ({ name: f.name, amount: f.amount })),
    recurringItems: q.recurringItems.map((r) => ({ name: r.name, description: r.description || '', amount: r.amount, costAmount: r.costAmount })),
    terms: q.terms.map((t) => ({ label: t.label, trigger: t.trigger || '', percent: t.percent }))
  }
}

watch(quote, (q) => {
  if (q) {
    form.value = fromServer(q)
    savedSnapshot.value = JSON.stringify(form.value)
  }
}, { immediate: true })

const isDraft = computed(() => quote.value?.status === 'draft')
const totals = computed(() => (form.value ? systemQuoteTotals(form.value, { rounding: quote.value?.rounding || 0 }) : null))
const cycleLabel = computed(() => (form.value?.recurringCycle === 'yearly' ? 'tahun' : 'bulan'))

const staleRates = computed(() => {
  if (!isDraft.value || !form.value) return 0
  let n = 0
  for (const m of form.value.modules) {
    for (const r of m.roles) {
      const role = r.roleId ? roleById.value.get(r.roleId) : null
      if (role && (role.dayRate !== r.dayRate || role.dayCost !== r.dayCost)) n++
    }
  }
  return n
})

// ---------- Modul ----------
function roleLine(roleId, days = 1) {
  const role = roleById.value.get(roleId)
  return { roleId, roleName: role?.name || '', days, dayRate: role?.dayRate || 0, dayCost: role?.dayCost ?? null }
}

function addBlankModule() {
  const first = activeRoles.value[0]
  form.value.modules.push({ templateId: null, name: '', description: '', roles: first ? [roleLine(first.id, 1)] : [] })
}

const showPicker = ref(false)
const pickerSearch = ref('')
const pickerList = computed(() => {
  const q = pickerSearch.value.trim().toLowerCase()
  return (templates.value || []).filter((t) => !q || `${t.name} ${t.category || ''}`.toLowerCase().includes(q))
})

function addFromTemplate(t) {
  form.value.modules.push({
    templateId: t.id,
    name: t.name,
    description: t.description || '',
    roles: t.roles.map((r) => roleLine(r.roleId, r.days))
  })
  useToast().success(`Modul "${t.name}" ditambahkan.`)
}

function addRole(mod) {
  const used = new Set(mod.roles.map((r) => r.roleId))
  const next = activeRoles.value.find((r) => !used.has(r.id)) || activeRoles.value[0]
  if (next) mod.roles.push(roleLine(next.id, 1))
}

function changeRole(line, roleId) {
  Object.assign(line, roleLine(roleId, line.days))
}

function roleOptions(line) {
  return (roles.value || []).map((r) => ({
    value: r.id,
    label: r.name,
    hint: `${formatIDR(r.dayRate)} per hari${r.active ? '' : ', nonaktif'}`,
    disabled: !r.active && r.id !== line.roleId
  }))
}

async function removeModule(i) {
  const name = form.value.modules[i]?.name?.trim()
  if (name && !(await useConfirm().confirm(`Hapus modul "${name}" dari penawaran?`, { title: 'Hapus modul' }))) return
  form.value.modules.splice(i, 1)
}

function moveModule(i, dir) {
  const list = form.value.modules
  const j = i + dir
  if (j < 0 || j >= list.length) return
  ;[list[i], list[j]] = [list[j], list[i]]
}

// ---------- Aksi ----------
const busy = ref(false)
const { busy: shareBusy, share } = useSystemShare()

async function shareClient(mode) {
  if (dirty.value && isDraft.value && !(await save({ silent: true }))) return
  await share(`/api/system-quotes/${quoteId.value}/share`, { title: `Penawaran ${quote.value.number}`, mode })
}

async function save({ silent = false } = {}) {
  busy.value = true
  try {
    await $fetch(`/api/system-quotes/${quoteId.value}`, { method: 'PUT', body: form.value })
    await refresh()
    if (!silent) useToast().success('Penawaran tersimpan.')
    return true
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyimpan')
    return false
  } finally {
    busy.value = false
  }
}

async function setStatus(status, message, opts) {
  if (message && !(await useConfirm().confirm(message, opts))) return
  if (dirty.value && isDraft.value && !(await save({ silent: true }))) return
  busy.value = true
  try {
    await $fetch(`/api/system-quotes/${quoteId.value}/status`, { method: 'POST', body: { status } })
    await refresh()
    useToast().success(`Penawaran sekarang ${systemQuoteStatusLabel(status).toLowerCase()}.`)
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal mengubah status')
  } finally {
    busy.value = false
  }
}

async function refreshRates() {
  if (dirty.value && !(await save({ silent: true }))) return
  busy.value = true
  try {
    const { updated } = await $fetch(`/api/system-quotes/${quoteId.value}/refresh-rates`, { method: 'POST' })
    await refresh()
    useToast().success(updated ? `${updated} baris tarif diperbarui.` : 'Tarif sudah terbaru.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal memperbarui tarif')
  } finally {
    busy.value = false
  }
}

const versionNote = ref(null)
async function newVersion() {
  const note = versionNote.value
  busy.value = true
  try {
    const q = await $fetch(`/api/system-projects/${quote.value.projectId}/quotes`, { method: 'POST', body: { fromQuoteId: quote.value.id, changeNote: note } })
    versionNote.value = null
    await navigateTo(`/system-projects/quotes/${q.id}`)
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal membuat versi baru')
  } finally {
    busy.value = false
  }
}

async function removeDraft() {
  if (!(await useConfirm().confirm('Hapus draf penawaran ini?', { title: 'Hapus draf' }))) return
  try {
    await $fetch(`/api/system-quotes/${quoteId.value}`, { method: 'DELETE' })
    await navigateTo(`/system-projects/${quote.value.projectId}`)
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus')
  }
}

function fmtDays(d) {
  return formatNumber(d, d % 1 ? 1 : 0)
}

onBeforeRouteLeave(async () => {
  if (dirty.value && isDraft.value) {
    return await useConfirm().confirm('Perubahan belum disimpan. Tinggalkan halaman?', { title: 'Tinggalkan halaman', confirmText: 'Tinggalkan', variant: 'warning' })
  }
  return true
})

const markSent = () => setStatus('sent', 'Tandai penawaran sudah dikirim ke klien? Setelah itu isinya terkunci, perubahan dibuat sebagai versi baru.', { title: 'Tandai terkirim', confirmText: 'Ya, terkirim', variant: 'primary' })
const markApproved = () => setStatus('approved', 'Klien menyetujui penawaran ini? Proyek pindah ke tahap Deal.', { title: 'Penawaran disetujui', confirmText: 'Ya, disetujui', variant: 'primary' })
const isSent = computed(() => quote.value?.status === 'sent')
const replaced = computed(() => quote.value?.status === 'replaced')
const menu = computed(() => [
  !replaced.value && { label: 'Lihat dokumen klien', icon: DocumentTextIcon, disabled: shareBusy.value, onClick: () => shareClient('open') },
  !replaced.value && { label: 'Bagikan ke klien', icon: ShareIcon, hint: 'Klien hanya melihat harga per modul', disabled: shareBusy.value, onClick: () => shareClient('share') },
  !replaced.value && !isDraft.value && { label: 'Buat versi baru', icon: DocumentDuplicateIcon, disabled: busy.value, onClick: () => { versionNote.value = '' } },
  isSent.value && { label: 'Tandai ditolak', icon: XCircleIcon, disabled: busy.value, onClick: () => setStatus('rejected', 'Tandai penawaran ditolak?', { title: 'Penawaran ditolak', confirmText: 'Ya, ditolak', variant: 'warning' }) },
  isSent.value && { label: 'Kembalikan ke draf', icon: ArrowUturnLeftIcon, disabled: busy.value, onClick: () => setStatus('draft', 'Kembalikan ke draf untuk diubah?', { title: 'Kembali ke draf', confirmText: 'Ya, ke draf', variant: 'warning' }) },
  isDraft.value && { label: 'Hapus draf', icon: TrashIcon, danger: true, disabled: busy.value, onClick: removeDraft }
])
const moduleMenu = (i) => [
  i > 0 && { label: 'Naikkan', icon: ArrowUpIcon, onClick: () => moveModule(i, -1) },
  i < form.value.modules.length - 1 && { label: 'Turunkan', icon: ArrowDownIcon, onClick: () => moveModule(i, 1) },
  { label: 'Hapus modul', icon: TrashIcon, danger: true, onClick: () => removeModule(i) }
]
const pct = (n) => formatNumber(n, n % 1 ? 1 : 0)
</script>


<template>
  <div v-if="quote && form" class="space-y-3 md:space-y-4">
    <div>
      <NuxtLink :to="`/system-projects/${quote.projectId}`" class="link-action">‹ {{ quote.project.name }}</NuxtLink>
      <div class="mt-0.5 flex items-start justify-between gap-3">
        <h1 class="page-title min-w-0 break-words">{{ quote.number }}, versi {{ quote.version }}</h1>
        <div class="flex shrink-0 items-center gap-2">
          <button v-if="!replaced" type="button" class="btn-secondary hidden lg:inline-flex" :disabled="shareBusy" @click="shareClient('open')">Lihat dokumen</button>
          <template v-if="isDraft">
            <button type="button" class="btn-secondary hidden md:inline-flex" :disabled="busy || !dirty" @click="save()">Simpan</button>
            <button type="button" class="btn-primary" :disabled="busy" @click="markSent"><PaperAirplaneIcon /><span class="hidden sm:inline">Tandai terkirim</span><span class="sm:hidden">Kirim</span></button>
          </template>
          <button v-else-if="isSent" type="button" class="btn-primary" :disabled="busy" @click="markApproved"><CheckIcon />Disetujui</button>
          <button v-else-if="!replaced" type="button" class="btn-secondary hidden md:inline-flex" :disabled="busy" @click="versionNote = ''"><DocumentDuplicateIcon />Versi baru</button>
          <RowMenu v-if="!replaced" :items="menu" label="Aksi penawaran" />
        </div>
      </div>
      <div class="mt-1 flex flex-wrap items-center gap-2 text-sm text-ink-500">
        <span>{{ quote.project.customerName }}</span>
        <span class="badge" :class="systemQuoteStatusBadge(quote.status)">{{ systemQuoteStatusLabel(quote.status) }}</span>
        <NuxtLink v-for="v in quote.versions.filter((x) => x.id !== quote.id)" :key="v.id" :to="`/system-projects/quotes/${v.id}`" class="link-action">Versi {{ v.version }} {{ systemQuoteStatusLabel(v.status).toLowerCase() }}</NuxtLink>
      </div>
    </div>

    <p v-if="!isDraft" class="note-box bg-ink-100 text-ink-600">Penawaran {{ systemQuoteStatusLabel(quote.status).toLowerCase() }} hanya bisa dilihat.<template v-if="!replaced"> Untuk mengubah isinya, buat versi baru.</template></p>

    <div class="grid grid-cols-1 lg:grid-cols-3 gap-3 md:gap-4 items-start">
      <div class="lg:col-span-2 space-y-3 md:space-y-4 min-w-0">
        <div class="flex flex-wrap items-center justify-between gap-2">
          <h2 class="panel-title px-1">Modul</h2>
          <div v-if="isDraft" class="flex gap-2">
            <button type="button" class="btn-secondary" @click="showPicker = true">Dari template</button>
            <button type="button" class="btn-secondary" @click="addBlankModule"><PlusIcon />Modul kosong</button>
          </div>
        </div>
        <p v-if="!form.modules.length" class="panel px-4 py-10 text-center text-sm text-ink-500">Belum ada modul. Ambil dari template atau mulai dari modul kosong.</p>
        <section v-for="(mod, i) in form.modules" :key="i" class="panel p-4 md:p-6" :aria-label="mod.name || `Modul ${i + 1}`">
          <div class="flex items-start gap-3">
            <span class="grid h-7 w-7 shrink-0 place-items-center rounded-full bg-ink-100 text-xs font-semibold max-sm:hidden sm:mt-1.5">{{ i + 1 }}</span>
            <div class="min-w-0 flex-1 space-y-2">
              <template v-if="isDraft">
                <input v-model="mod.name" class="input font-semibold" placeholder="Nama modul" :aria-label="`Nama modul ${i + 1}`" required />
                <textarea v-model="mod.description" class="input" rows="1" placeholder="Deskripsi untuk klien, opsional" :aria-label="`Deskripsi modul ${i + 1}`" />
              </template>
              <div v-else class="sm:pt-2"><p class="text-sm font-semibold">{{ mod.name }}</p><p v-if="mod.description" class="text-xs text-ink-500">{{ mod.description }}</p></div>
            </div>
            <div class="shrink-0 text-right pt-1.5 max-sm:hidden sm:w-28"><p class="text-sm font-semibold">{{ formatIDR(totals.modules[i]?.price) }}</p><p class="text-xs text-ink-500">{{ fmtDays(totals.modules[i]?.days || 0) }} hari</p></div>
            <RowMenu v-if="isDraft" class="-mr-2" :items="moduleMenu(i)" :label="`Aksi modul ${mod.name || i + 1}`" />
          </div>
          <div class="mt-4 space-y-3 sm:space-y-2 sm:pl-10">
            <div v-for="(line, j) in mod.roles" :key="j" class="grid items-center gap-x-2 gap-y-1 text-sm" :class="isDraft ? 'grid-cols-[minmax(0,1fr)_6.5rem_2.25rem] xl:grid-cols-[minmax(0,1fr)_6.5rem_7rem_7rem_2.25rem]' : 'grid-cols-[minmax(0,1fr)_4rem_7rem] sm:grid-cols-[minmax(0,1fr)_4rem_7rem_7rem]'">
              <AppSelect v-if="isDraft" :model-value="line.roleId" :options="roleOptions(line)" :placeholder="line.roleName || 'Pilih peran'" searchable search-placeholder="Cari peran" :aria-label="`Peran ${j + 1} modul ${i + 1}`" @change="(v) => changeRole(line, v)" />
              <span v-else class="text-ink-600">{{ line.roleName }}</span>
              <label v-if="isDraft" class="unit-input"><input v-model.number="line.days" type="number" min="0.5" step="0.5" :aria-label="`Hari peran ${j + 1} modul ${i + 1}`" /><span>hari</span></label>
              <span v-else class="text-right">{{ fmtDays(line.days) }} hari</span>
              <span class="hidden text-right text-ink-500" :class="isDraft ? 'xl:block' : 'sm:block'">× {{ formatIDR(line.dayRate) }}</span>
              <span class="text-right font-medium" :class="isDraft ? 'hidden xl:block' : ''">{{ formatIDR((Number(line.days) || 0) * line.dayRate) }}</span>
              <button v-if="isDraft" type="button" class="grid h-10 w-9 place-items-center rounded-lg text-ink-500 hover:bg-red-50 hover:text-red-600" :aria-label="`Hapus peran ${j + 1} modul ${i + 1}`" @click="mod.roles.splice(j, 1)"><XMarkIcon class="w-5 h-5" /></button>
              <span v-if="isDraft" class="col-span-3 flex justify-between text-xs text-ink-500 xl:hidden"><span>× {{ formatIDR(line.dayRate) }} per hari</span><span>{{ formatIDR((Number(line.days) || 0) * line.dayRate) }}</span></span>
            </div>
            <button v-if="isDraft" type="button" class="link-add" @click="addRole(mod)"><PlusIcon />Tambah peran</button>
          </div>
          <div class="mt-2 flex justify-between gap-3 border-t border-ink-200 pt-3 text-sm sm:hidden"><span class="text-ink-500">{{ fmtDays(totals.modules[i]?.days || 0) }} hari kerja</span><span class="font-semibold">{{ formatIDR(totals.modules[i]?.price) }}</span></div>
        </section>

        <section class="panel p-4 md:p-6">
          <h2 class="panel-title">Biaya tetap</h2>
          <p class="text-xs text-ink-500">Server, domain, lisensi, pelatihan</p>
          <div class="mt-3 space-y-2">
            <div v-for="(f, i) in form.fixedItems" :key="i" class="grid grid-cols-[minmax(0,1fr)_2.25rem] sm:grid-cols-[minmax(0,1fr)_8.5rem_2.25rem] items-center gap-2 max-sm:pb-2">
              <input v-model="f.name" class="input" placeholder="Nama biaya" :aria-label="`Biaya tetap ${i + 1}`" :disabled="!isDraft" />
              <IdrInput v-model="f.amount" class="max-sm:order-last" input-class="input-num" :aria-label="`Jumlah biaya tetap ${i + 1}`" :disabled="!isDraft" />
              <button v-if="isDraft" type="button" class="grid h-10 w-9 place-items-center rounded-lg text-ink-500 hover:bg-red-50 hover:text-red-600" :aria-label="`Hapus biaya tetap ${i + 1}`" @click="form.fixedItems.splice(i, 1)"><XMarkIcon class="w-5 h-5" /></button>
            </div>
            <button v-if="isDraft" type="button" class="link-add" @click="form.fixedItems.push({ name: '', amount: 0 })"><PlusIcon />Tambah biaya</button>
            <p v-else-if="!form.fixedItems.length" class="text-sm text-ink-500">Tidak ada.</p>
          </div>
        </section>

        <section class="panel p-4 md:p-6">
          <div class="flex items-start justify-between gap-3">
            <div><h2 class="panel-title">Biaya berulang per {{ cycleLabel }}</h2><p class="text-xs text-ink-500">Menjadi langganan setelah serah terima</p></div>
            <AppSelect v-model="form.recurringCycle" class="w-32 shrink-0" :options="CYCLE_OPTIONS" :disabled="!isDraft" required aria-label="Siklus biaya berulang" />
          </div>
          <div class="mt-3 space-y-4 sm:space-y-2">
            <div v-if="form.recurringItems.length" class="hidden sm:grid grid-cols-[minmax(0,1fr)_8rem_8rem_2.25rem] gap-2 text-sm font-medium" aria-hidden="true"><span>Item</span><span>Harga</span><span>Biaya internal</span></div>
            <div v-for="(r, i) in form.recurringItems" :key="i" class="grid grid-cols-2 sm:grid-cols-[minmax(0,1fr)_8rem_8rem_2.25rem] items-end gap-2">
              <div class="col-span-2 sm:col-span-1 flex gap-1">
                <input v-model="r.name" class="input" placeholder="Hosting dan pemeliharaan" :aria-label="`Biaya berulang ${i + 1}`" :disabled="!isDraft" />
                <button v-if="isDraft" type="button" class="sm:hidden grid h-10 w-9 shrink-0 place-items-center rounded-lg text-ink-500" :aria-label="`Hapus biaya berulang ${i + 1}`" @click="form.recurringItems.splice(i, 1)"><XMarkIcon class="w-5 h-5" /></button>
              </div>
              <div><span class="label sm:hidden">Harga</span><IdrInput v-model="r.amount" input-class="input-num" :aria-label="`Harga biaya berulang ${i + 1}`" :disabled="!isDraft" /></div>
              <div><span class="label sm:hidden">Biaya internal</span><IdrInput v-model="r.costAmount" input-class="input-num" :aria-label="`Biaya internal biaya berulang ${i + 1}`" :disabled="!isDraft" /></div>
              <button v-if="isDraft" type="button" class="hidden sm:grid h-10 w-9 place-items-center rounded-lg text-ink-500 hover:bg-red-50 hover:text-red-600" :aria-label="`Hapus biaya berulang ${i + 1}`" @click="form.recurringItems.splice(i, 1)"><XMarkIcon class="w-5 h-5" /></button>
            </div>
            <button v-if="isDraft" type="button" class="link-add" @click="form.recurringItems.push({ name: '', description: '', amount: 0, costAmount: 0 })"><PlusIcon />Tambah biaya</button>
            <p v-else-if="!form.recurringItems.length" class="text-sm text-ink-500">Tidak ada.</p>
          </div>
        </section>

        <section class="panel p-4 md:p-6">
          <div class="flex items-baseline justify-between gap-3">
            <h2 class="panel-title">Usulan termin</h2>
            <span class="text-sm" :class="totals.termsValid ? 'text-ink-500' : 'font-medium text-red-600'">{{ pct(totals.percentSum) }}%{{ totals.termsValid ? '' : ', harus 100%' }}</span>
          </div>
          <div class="mt-3 space-y-4 sm:space-y-2">
            <div v-for="(t, i) in form.terms" :key="i" class="grid grid-cols-[minmax(0,1fr)_5.5rem_2.25rem] xl:grid-cols-[8rem_minmax(0,1fr)_5.5rem_7rem_2.25rem] items-center gap-2">
              <input v-model="t.label" class="input" placeholder="Nama termin" :aria-label="`Nama termin ${i + 1}`" :disabled="!isDraft" />
              <input v-model="t.trigger" class="input max-xl:order-last max-xl:col-span-2" list="term-triggers" placeholder="Pemicu" :aria-label="`Pemicu termin ${i + 1}`" :disabled="!isDraft" />
              <label class="unit-input" :class="isDraft ? '' : '!bg-ink-50'"><input v-model.number="t.percent" type="number" min="0" max="100" step="0.5" :aria-label="`Persen termin ${i + 1}`" :disabled="!isDraft" /><span>%</span></label>
              <span class="hidden text-right text-sm font-medium xl:block">{{ formatIDR(totals.termAmounts[i]) }}</span>
              <button v-if="isDraft" type="button" class="grid h-10 w-9 place-items-center rounded-lg text-ink-500 hover:bg-red-50 hover:text-red-600" :aria-label="`Hapus termin ${i + 1}`" @click="form.terms.splice(i, 1)"><XMarkIcon class="w-5 h-5" /></button>
              <span v-else class="xl:hidden" />
              <span class="order-last col-span-3 text-xs text-ink-500 xl:hidden">{{ formatIDR(totals.termAmounts[i]) }}</span>
            </div>
            <button v-if="isDraft" type="button" class="link-add" @click="form.terms.push({ label: `Termin ${form.terms.length + 1}`, trigger: '', percent: 0 })"><PlusIcon />Tambah termin</button>
            <datalist id="term-triggers"><option v-for="tr in SYSTEM_TERM_TRIGGERS" :key="tr" :value="tr" /></datalist>
          </div>
        </section>

        <section class="panel p-4 md:p-6 grid grid-cols-1 sm:grid-cols-2 gap-4">
          <div class="date-field"><span class="label">Berlaku sampai</span><DateInput v-model="form.validUntil" :disabled="!isDraft" /></div>
          <label class="block"><span class="label">Catatan perubahan versi</span><input v-model="form.changeNote" class="input" :disabled="!isDraft" placeholder="Modul laporan ditambahkan" /></label>
          <label class="sm:col-span-2 block"><span class="label">Syarat, tampil ke klien</span><textarea v-model="form.termsText" class="input" rows="4" :disabled="!isDraft" placeholder="Garansi perbaikan 3 bulan setelah serah terima" /></label>
        </section>
      </div>

      <div class="space-y-3 md:space-y-4 min-w-0 lg:sticky lg:top-sticky-safe">
        <section class="panel-dark p-4 md:p-6">
          <h2 class="text-[1.0625rem] leading-6 font-semibold tracking-[-0.01em]">Ringkasan</h2>
          <dl class="mt-3 space-y-2.5 text-sm">
            <div class="flex justify-between gap-3"><dt class="text-ink-300">{{ form.modules.length }} modul, {{ fmtDays(totals.totalDays) }} hari</dt><dd class="font-medium">{{ formatIDR(totals.modulesTotal) }}</dd></div>
            <div class="flex justify-between gap-3"><dt class="text-ink-300">Biaya tetap</dt><dd class="font-medium">{{ formatIDR(totals.fixedTotal) }}</dd></div>
            <div class="flex items-center justify-between gap-3">
              <dt class="text-ink-300">Diskon</dt>
              <dd v-if="isDraft" class="w-36 text-ink-900"><IdrInput v-model="form.discount" input-class="input-num" aria-label="Diskon" /></dd>
              <dd v-else class="font-medium">{{ totals.discount ? '-' : '' }}{{ formatIDR(totals.discount) }}</dd>
            </div>
            <div class="flex items-baseline justify-between gap-3 pt-1"><dt class="font-semibold">Total</dt><dd class="text-xl font-semibold tracking-[-0.02em]">{{ formatIDR(totals.total) }}</dd></div>
            <div v-if="totals.recurringTotal" class="flex justify-between gap-3"><dt class="text-ink-300">Berulang per {{ cycleLabel }}</dt><dd class="font-medium">{{ formatIDR(totals.recurringTotal) }}</dd></div>
          </dl>
        </section>
        <section class="panel p-4 md:p-6">
          <h2 class="panel-title">Internal</h2>
          <dl class="mt-3 space-y-2.5 text-sm">
            <div v-for="r in totals.byRole" :key="r.roleId || r.roleName" class="flex justify-between gap-3"><dt class="text-ink-500">{{ r.roleName }}, {{ fmtDays(r.days) }} hari</dt><dd class="font-medium">{{ formatIDR(r.amount) }}</dd></div>
            <div class="flex justify-between gap-3 border-t border-ink-200 pt-2.5"><dt class="text-ink-500">Biaya tim</dt><dd class="font-medium">{{ formatIDR(totals.internalCost) }}</dd></div>
            <div class="flex justify-between gap-3"><dt class="text-ink-500">Margin, {{ formatNumber(totals.marginPercent) }}%</dt><dd class="font-medium" :class="totals.margin < 0 ? 'text-red-600' : ''">{{ formatIDR(totals.margin) }}</dd></div>
            <div v-if="totals.recurringTotal" class="flex justify-between gap-3"><dt class="text-ink-500">Margin berulang per {{ cycleLabel }}</dt><dd class="font-medium" :class="totals.recurringMargin < 0 ? 'text-red-600' : ''">{{ formatIDR(totals.recurringMargin) }}</dd></div>
          </dl>
        </section>
        <p class="note-box bg-accent-100 text-accent-700">Bagian Internal tidak tampil di dokumen klien.</p>
        <div v-if="staleRates" class="note-box bg-amber-100 text-amber-700">
          <p>{{ staleRates }} baris memakai tarif lama.</p>
          <button type="button" class="btn-secondary mt-3 text-ink-900" :disabled="busy" @click="refreshRates"><ArrowPathIcon />Pakai tarif terbaru</button>
        </div>
      </div>
    </div>

    <!-- HP: Simpan selalu terjangkau selama ada perubahan -->
    <div v-if="isDraft && dirty" class="md:hidden sticky bottom-20 z-10 flex items-center justify-between gap-3 rounded-card bg-ink-900 p-3 pl-4 text-sm text-white">
      <span>Belum disimpan</span>
      <button type="button" class="btn-primary" :disabled="busy" @click="save()"><CheckIcon />Simpan</button>
    </div>

    <AppModal v-if="versionNote !== null" title="Buat versi baru" :subtitle="`Isinya disalin dari ${quote.number} versi ${quote.version}`" @close="versionNote = null">
      <form class="space-y-4" @submit.prevent="newVersion">
        <label class="block"><span class="label">Catatan perubahan</span><input v-model="versionNote" class="input" placeholder="Modul laporan ditambahkan" /><span class="mt-1 block text-xs text-ink-500">Opsional</span></label>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="versionNote = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="busy"><DocumentDuplicateIcon />Buat versi</button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="showPicker" title="Tambah modul dari template" size="lg" @close="showPicker = false">
      <div class="space-y-3">
        <div class="relative">
          <MagnifyingGlassIcon class="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-ink-400 pointer-events-none" />
          <input v-model="pickerSearch" class="input pl-9" type="search" autocomplete="off" placeholder="Cari modul" aria-label="Cari modul" />
        </div>
        <ul class="max-h-[60vh] divide-y divide-ink-200 overflow-y-auto">
          <li v-for="t in pickerList" :key="t.id" class="flex items-center gap-3 py-3">
            <div class="min-w-0 flex-1"><p class="text-sm font-semibold break-words">{{ t.name }}</p><p class="text-xs text-ink-500">{{ t.roles.map((r) => `${r.roleName} ${fmtDays(r.days)} hari`).join(', ') }}</p></div>
            <span class="shrink-0 text-sm font-medium">{{ formatIDR(t.price) }}</span>
            <button type="button" class="btn-secondary shrink-0" :aria-label="`Tambah ${t.name}`" @click="addFromTemplate(t)">Tambah</button>
          </li>
        </ul>
        <p v-if="!pickerList.length" class="py-6 text-center text-sm text-ink-500">Tidak ada template. <NuxtLink to="/system-projects/templates" class="link-action">Buat template modul</NuxtLink></p>
        <div class="flex justify-end"><button type="button" class="btn-primary" @click="showPicker = false"><CheckIcon />Selesai</button></div>
      </div>
    </AppModal>
  </div>
</template>
