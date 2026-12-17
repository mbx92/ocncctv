<script setup>
import {
  ArrowLeftIcon, PlusIcon, TrashIcon, XMarkIcon, CheckIcon, PaperAirplaneIcon, ArrowPathIcon,
  DocumentDuplicateIcon, ShareIcon, EyeIcon, ChevronUpIcon, ChevronDownIcon, Squares2X2Icon, HandThumbUpIcon, HandThumbDownIcon
} from '@heroicons/vue/24/outline'
import {
  systemQuoteTotals, systemQuoteStatusLabel, systemQuoteStatusBadge, SYSTEM_TERM_TRIGGERS
} from '~/utils/systemQuote.js'
import { CYCLE_OPTIONS } from '~/utils/subscriptions.js'
import { formatNumber } from '~/composables/useFormat.js'

const route = useRoute()
const quoteId = computed(() => route.params.quoteId)
const { data: quote, refresh, error } = await useFetch(() => `/api/system-quotes/${quoteId.value}`)
if (error.value) throw createError({ statusCode: error.value.statusCode || 404, statusMessage: 'Penawaran tidak ditemukan', fatal: true })
const { data: roles } = await useFetch('/api/system-roles', { default: () => [] })
const { data: templates } = await useFetch('/api/system-module-templates', { default: () => [] })

useHead({ title: () => (quote.value ? `${quote.value.number} v${quote.value.version}` : 'Penawaran') })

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
    hint: `${formatIDR(r.dayRate)} / hari${r.active ? '' : ' · nonaktif'}`,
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
    useToast().success(`Status: ${systemQuoteStatusLabel(status)}`)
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

async function newVersion() {
  const note = window.prompt('Catatan perubahan untuk versi baru (opsional):', '')
  if (note === null) return
  busy.value = true
  try {
    const q = await $fetch(`/api/system-projects/${quote.value.projectId}/quotes`, { method: 'POST', body: { fromQuoteId: quote.value.id, changeNote: note } })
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
</script>

<template>
  <div v-if="quote && form" class="space-y-4">
    <NuxtLink :to="`/system-projects/${quote.projectId}`" class="text-sm text-ink-500 hover:text-ink-800 inline-flex items-center gap-1">
      <ArrowLeftIcon class="w-4 h-4" />{{ quote.project.name }}
    </NuxtLink>

    <div class="flex items-start justify-between gap-3 flex-wrap">
      <div>
        <div class="flex items-center gap-2 flex-wrap">
          <h1 class="text-xl font-bold font-mono">{{ quote.number }} <span class="text-ink-400">v{{ quote.version }}</span></h1>
          <span class="badge" :class="systemQuoteStatusBadge(quote.status)">{{ systemQuoteStatusLabel(quote.status) }}</span>
        </div>
        <p class="text-sm text-ink-500">{{ quote.project.customerName }}</p>
        <div v-if="quote.versions.length > 1" class="flex gap-1 mt-2 flex-wrap">
          <NuxtLink
            v-for="v in quote.versions"
            :key="v.id"
            :to="`/system-projects/quotes/${v.id}`"
            class="px-2 py-0.5 rounded-full text-xs border"
            :class="v.id === quote.id ? 'bg-ink-900 text-white border-ink-900' : 'border-ink-200 text-ink-600 hover:border-ink-400'"
          >
            v{{ v.version }} · {{ systemQuoteStatusLabel(v.status) }}
          </NuxtLink>
        </div>
      </div>
      <div class="flex gap-2 flex-wrap">
        <template v-if="isDraft">
          <button type="button" class="btn-secondary text-red-600" :disabled="busy" @click="removeDraft"><TrashIcon class="w-4 h-4" /></button>
          <button type="button" class="btn-secondary" :disabled="busy || !dirty" @click="save()"><CheckIcon class="w-4 h-4" />Simpan</button>
          <button type="button" class="btn-primary" :disabled="busy" @click="setStatus('sent', 'Tandai penawaran sudah dikirim ke klien? Setelah itu isi tidak bisa diubah (buat versi baru).', { title: 'Tandai terkirim', confirmText: 'Ya, terkirim', variant: 'primary' })">
            <PaperAirplaneIcon class="w-4 h-4" />Tandai terkirim
          </button>
        </template>
        <template v-else-if="quote.status === 'sent'">
          <button type="button" class="btn-secondary" :disabled="busy" @click="setStatus('draft', 'Kembalikan ke draf untuk diubah?', { title: 'Kembali ke draf', confirmText: 'Ya, ke draf', variant: 'warning' })">Kembali ke draf</button>
          <button type="button" class="btn-secondary" :disabled="busy" @click="setStatus('rejected', 'Tandai penawaran ditolak?', { title: 'Penawaran ditolak', confirmText: 'Ya, ditolak', variant: 'warning' })"><HandThumbDownIcon class="w-4 h-4" />Ditolak</button>
          <button type="button" class="btn-primary" :disabled="busy" @click="setStatus('approved', 'Klien menyetujui penawaran ini? Proyek akan pindah ke tahap Deal.', { title: 'Penawaran disetujui', confirmText: 'Ya, disetujui', variant: 'primary' })"><HandThumbUpIcon class="w-4 h-4" />Disetujui</button>
        </template>
        <template v-if="quote.status !== 'replaced'">
          <button type="button" class="btn-secondary" :disabled="shareBusy" title="Lihat dokumen klien (hanya per modul)" @click="shareClient('open')"><EyeIcon class="w-4 h-4" /></button>
          <button type="button" class="btn-secondary" :disabled="shareBusy" title="Bagikan tautan ke klien" @click="shareClient('share')"><ShareIcon class="w-4 h-4" /></button>
        </template>
        <button v-if="quote.status !== 'replaced' && !isDraft" type="button" class="btn-secondary" :disabled="busy" @click="newVersion">
          <DocumentDuplicateIcon class="w-4 h-4" />Versi baru
        </button>
      </div>
    </div>

    <div v-if="staleRates" class="panel p-3 flex items-center justify-between gap-3 bg-amber-50 border-amber-200 text-sm text-amber-800">
      <span>{{ staleRates }} baris memakai tarif lama (berbeda dari Pengaturan → Harga).</span>
      <button type="button" class="btn-secondary" :disabled="busy" @click="refreshRates"><ArrowPathIcon class="w-4 h-4" />Perbarui ke tarif terbaru</button>
    </div>
    <p v-if="!isDraft" class="text-xs text-ink-500">Penawaran {{ systemQuoteStatusLabel(quote.status).toLowerCase() }} hanya bisa dilihat. Untuk mengubah isi, buat versi baru.</p>

    <div class="grid grid-cols-1 xl:grid-cols-3 gap-4 items-start">
      <div class="xl:col-span-2 space-y-4">
        <!-- Modul -->
        <div class="panel">
          <div class="panel-header">
            <div>
              <span class="panel-title">Modul</span>
              <p class="text-xs text-ink-500">Klien hanya melihat nama, deskripsi & harga per modul.</p>
            </div>
            <div v-if="isDraft" class="flex gap-2">
              <button type="button" class="btn-secondary" @click="showPicker = true"><Squares2X2Icon class="w-4 h-4" />Dari template</button>
              <button type="button" class="btn-secondary" @click="addBlankModule"><PlusIcon class="w-4 h-4" />Kosong</button>
            </div>
          </div>
          <div class="divide-y divide-ink-100">
            <div v-for="(mod, i) in form.modules" :key="i" class="p-3 space-y-2">
              <div class="flex flex-wrap sm:flex-nowrap items-start gap-2">
                <span class="text-xs text-ink-400 font-mono pt-2 w-5">{{ i + 1 }}</span>
                <div class="flex-1 space-y-1.5 min-w-0 basis-[calc(100%-2rem)] sm:basis-auto">
                  <input v-model="mod.name" class="input font-medium" placeholder="Nama modul" :disabled="!isDraft" required />
                  <textarea v-model="mod.description" class="input text-sm" rows="1" placeholder="Deskripsi untuk klien (opsional)" :disabled="!isDraft" />
                </div>
                <div class="ml-7 sm:ml-0 w-full sm:w-40 sm:shrink-0 flex flex-row-reverse sm:flex-col items-center sm:items-end justify-between gap-2">
                  <div class="text-right sm:pt-1">
                    <div class="num font-semibold">{{ formatIDR(totals.modules[i]?.price) }}</div>
                    <div class="text-xs text-ink-500">{{ fmtDays(totals.modules[i]?.days || 0) }} hari</div>
                  </div>
                  <div v-if="isDraft" class="flex items-center gap-1.5">
                    <button type="button" class="btn-icon" title="Naikkan" aria-label="Naikkan modul" :disabled="i === 0" @click="moveModule(i, -1)"><ChevronUpIcon /></button>
                    <button type="button" class="btn-icon" title="Turunkan" aria-label="Turunkan modul" :disabled="i === form.modules.length - 1" @click="moveModule(i, 1)"><ChevronDownIcon /></button>
                    <span class="w-px h-6 bg-ink-200 mx-0.5" />
                    <button type="button" class="btn-icon-danger" title="Hapus modul" aria-label="Hapus modul" @click="removeModule(i)"><TrashIcon /></button>
                  </div>
                </div>
              </div>
              <div class="ml-7 rounded-panel bg-ink-50 p-2 space-y-1.5">
                <div v-for="(line, j) in mod.roles" :key="j" class="grid grid-cols-[minmax(0,1fr)_72px_36px] sm:grid-cols-[minmax(0,1fr)_80px_110px_110px_36px] gap-x-2 gap-y-1 items-center text-sm">
                  <AppSelect
                    v-if="isDraft"
                    :model-value="line.roleId"
                    :options="roleOptions(line)"
                    :placeholder="line.roleName || 'Pilih peran'"
                    searchable
                    search-placeholder="Cari peran…"
                    @change="(v) => changeRole(line, v)"
                  />
                  <span v-else>{{ line.roleName }}</span>
                  <input v-model.number="line.days" type="number" min="0.5" step="0.5" class="input-num" :disabled="!isDraft" />
                  <span class="num text-xs text-ink-500 sm:text-right order-last sm:order-none">× {{ formatIDR(line.dayRate) }}</span>
                  <span class="num text-right whitespace-nowrap order-last col-span-2 sm:order-none sm:col-span-1">{{ formatIDR((Number(line.days) || 0) * line.dayRate) }}</span>
                  <button v-if="isDraft" type="button" class="btn-icon-danger" title="Hapus peran" aria-label="Hapus peran" @click="mod.roles.splice(j, 1)"><XMarkIcon /></button>
                  <span v-else />
                </div>
                <button v-if="isDraft" type="button" class="btn-action" @click="addRole(mod)"><PlusIcon class="w-3.5 h-3.5" />Peran</button>
              </div>
            </div>
            <p v-if="!form.modules.length" class="p-6 text-center text-sm text-ink-500">Belum ada modul. Tambahkan dari template modul.</p>
          </div>
        </div>

        <!-- Biaya tetap -->
        <div class="panel">
          <div class="panel-header">
            <div>
              <span class="panel-title">Biaya tetap</span>
              <p class="text-xs text-ink-500">Setup server, domain, lisensi, pelatihan, dll.</p>
            </div>
            <button v-if="isDraft" type="button" class="btn-secondary" @click="form.fixedItems.push({ name: '', amount: 0 })"><PlusIcon class="w-4 h-4" />Biaya</button>
          </div>
          <div class="p-3 space-y-2">
            <div v-for="(f, i) in form.fixedItems" :key="i" class="grid grid-cols-[1fr_160px_auto] gap-2 items-center">
              <input v-model="f.name" class="input" placeholder="Setup server & deploy" :disabled="!isDraft" />
              <IdrInput v-model="f.amount" :disabled="!isDraft" />
              <button v-if="isDraft" type="button" class="btn-icon-danger shrink-0" title="Hapus" aria-label="Hapus biaya" @click="form.fixedItems.splice(i, 1)"><XMarkIcon /></button>
              <span v-else />
            </div>
            <p v-if="!form.fixedItems.length" class="text-sm text-ink-400">Tidak ada.</p>
          </div>
        </div>

        <!-- Biaya berulang -->
        <div class="panel">
          <div class="panel-header">
            <div>
              <span class="panel-title">Biaya berulang (setelah serah terima)</span>
              <p class="text-xs text-ink-500">Menjadi langganan saat BAST. Jatuh tempo mengikuti tanggal serah terima.</p>
            </div>
            <div class="flex gap-2 items-center">
              <AppSelect v-model="form.recurringCycle" class="w-32" :options="CYCLE_OPTIONS" :disabled="!isDraft" />
              <button v-if="isDraft" type="button" class="btn-secondary" @click="form.recurringItems.push({ name: '', description: '', amount: 0, costAmount: 0 })"><PlusIcon class="w-4 h-4" /></button>
            </div>
          </div>
          <div class="p-3 space-y-2">
            <div v-if="form.recurringItems.length" class="hidden sm:grid grid-cols-[1fr_140px_140px_auto] gap-2 text-xs text-ink-500">
              <span>Item</span><span>Harga / {{ cycleLabel }}</span><span>Biaya internal</span><span />
            </div>
            <div v-for="(r, i) in form.recurringItems" :key="i" class="grid grid-cols-1 sm:grid-cols-[1fr_140px_140px_auto] gap-2 items-center">
              <input v-model="r.name" class="input" placeholder="Hosting & pemeliharaan" :disabled="!isDraft" />
              <IdrInput v-model="r.amount" :disabled="!isDraft" />
              <IdrInput v-model="r.costAmount" :disabled="!isDraft" />
              <button v-if="isDraft" type="button" class="btn-icon-danger shrink-0" title="Hapus" aria-label="Hapus biaya" @click="form.recurringItems.splice(i, 1)"><XMarkIcon /></button>
              <span v-else />
            </div>
            <p v-if="!form.recurringItems.length" class="text-sm text-ink-400">Tidak ada.</p>
          </div>
        </div>

        <!-- Termin -->
        <div class="panel">
          <div class="panel-header">
            <div>
              <span class="panel-title">Usulan termin pembayaran</span>
              <p class="text-xs" :class="totals.termsValid ? 'text-ink-500' : 'text-red-600 font-medium'">Total {{ formatNumber(totals.percentSum, totals.percentSum % 1 ? 2 : 0) }}% {{ totals.termsValid ? '' : '— harus 100%' }}</p>
            </div>
            <button v-if="isDraft" type="button" class="btn-secondary" @click="form.terms.push({ label: `Termin ${form.terms.length + 1}`, trigger: '', percent: 0 })"><PlusIcon class="w-4 h-4" /></button>
          </div>
          <div class="p-3 space-y-2">
            <div v-for="(t, i) in form.terms" :key="i" class="grid grid-cols-[minmax(0,1fr)_88px_36px] sm:grid-cols-[1fr_1.4fr_80px_130px_36px] gap-2 items-center pb-2 border-b border-ink-100 last:border-0 sm:pb-0 sm:border-0">
              <input v-model="t.label" class="input col-span-3 sm:col-span-1" placeholder="Nama termin" :disabled="!isDraft" />
              <input v-model="t.trigger" class="input col-span-3 sm:col-span-1" list="term-triggers" placeholder="Pemicu" :disabled="!isDraft" />
              <div class="relative order-1 sm:order-none">
                <input v-model.number="t.percent" type="number" min="0" max="100" step="0.5" class="input-num pr-6" :disabled="!isDraft" />
                <span class="absolute right-2 top-1/2 -translate-y-1/2 text-xs text-ink-400">%</span>
              </div>
              <span class="num text-right text-sm hidden sm:block">{{ formatIDR(totals.termAmounts[i]) }}</span>
              <span class="num text-sm sm:hidden">{{ formatIDR(totals.termAmounts[i]) }}</span>
              <button v-if="isDraft" type="button" class="btn-icon-danger shrink-0 order-2 sm:order-none" title="Hapus" aria-label="Hapus termin" @click="form.terms.splice(i, 1)"><XMarkIcon /></button>
              <span v-else class="order-2 sm:order-none" />
            </div>
            <datalist id="term-triggers"><option v-for="tr in SYSTEM_TERM_TRIGGERS" :key="tr" :value="tr" /></datalist>
          </div>
        </div>

        <div class="panel p-4 grid grid-cols-1 sm:grid-cols-2 gap-3">
          <div><label class="label">Berlaku sampai</label><DateInput v-model="form.validUntil" :disabled="!isDraft" /></div>
          <div><label class="label">Catatan perubahan versi</label><input v-model="form.changeNote" class="input" :disabled="!isDraft" placeholder="Tambah modul laporan…" /></div>
          <div class="sm:col-span-2">
            <label class="label">Syarat & ketentuan (untuk klien)</label>
            <textarea v-model="form.termsText" class="input" rows="3" :disabled="!isDraft" placeholder="Garansi bug 3 bulan setelah serah terima…" />
          </div>
        </div>
      </div>

      <!-- Ringkasan -->
      <div class="space-y-4 xl:sticky xl:top-4">
        <div class="panel">
          <div class="panel-header"><span class="panel-title">Ringkasan</span></div>
          <div class="p-4 space-y-2 text-sm">
            <div class="flex justify-between"><span class="text-ink-500">{{ form.modules.length }} modul · {{ fmtDays(totals.totalDays) }} hari</span><span class="num">{{ formatIDR(totals.modulesTotal) }}</span></div>
            <div class="flex justify-between"><span class="text-ink-500">Biaya tetap</span><span class="num">{{ formatIDR(totals.fixedTotal) }}</span></div>
            <div class="flex justify-between items-center gap-2">
              <span class="text-ink-500">Diskon</span>
              <IdrInput v-if="isDraft" v-model="form.discount" input-class="w-36 text-right" />
              <span v-else class="num">− {{ formatIDR(totals.discount) }}</span>
            </div>
            <div class="flex justify-between border-t border-ink-100 pt-2 text-base font-bold"><span>Total</span><span class="num">{{ formatIDR(totals.total) }}</span></div>
            <div v-if="totals.recurringTotal" class="flex justify-between text-ink-600"><span>+ Berulang</span><span class="num">{{ formatIDR(totals.recurringTotal) }} / {{ cycleLabel }}</span></div>
          </div>
        </div>
        <div class="panel">
          <div class="panel-header">
            <span class="panel-title">Internal</span>
            <span class="text-xs text-ink-400">tidak tampil di dokumen klien</span>
          </div>
          <div class="p-4 space-y-3 text-sm">
            <table class="w-full text-xs">
              <thead><tr class="text-ink-500"><th class="text-left font-medium">Peran</th><th class="text-right font-medium">Hari</th><th class="text-right font-medium">Nilai</th></tr></thead>
              <tbody>
                <tr v-for="r in totals.byRole" :key="r.roleId || r.roleName">
                  <td class="py-0.5">{{ r.roleName }}</td>
                  <td class="text-right num">{{ fmtDays(r.days) }}</td>
                  <td class="text-right num">{{ formatIDR(r.amount) }}</td>
                </tr>
              </tbody>
            </table>
            <div class="border-t border-ink-100 pt-2 space-y-1">
              <div class="flex justify-between"><span class="text-ink-500">Biaya tim</span><span class="num">{{ formatIDR(totals.internalCost) }}</span></div>
              <div class="flex justify-between font-semibold">
                <span>Margin</span>
                <span class="num" :class="totals.margin < 0 ? 'text-red-600' : 'text-emerald-700'">{{ formatIDR(totals.margin) }} · {{ formatNumber(totals.marginPercent, 1) }}%</span>
              </div>
              <div v-if="totals.recurringTotal" class="flex justify-between text-ink-600">
                <span>Margin berulang</span><span class="num">{{ formatIDR(totals.recurringMargin) }} / {{ cycleLabel }}</span>
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>

    <AppModal v-if="showPicker" title="Tambah modul dari template" size="lg" @close="showPicker = false">
      <div class="space-y-3">
        <input v-model="pickerSearch" class="input" placeholder="Cari modul…" />
        <div class="divide-y divide-ink-100 max-h-[60vh] overflow-y-auto">
          <div v-for="t in pickerList" :key="t.id" class="py-2 flex items-center gap-3">
            <div class="flex-1 min-w-0">
              <div class="font-medium text-sm">{{ t.name }} <span v-if="t.category" class="text-xs text-ink-400">· {{ t.category }}</span></div>
              <div class="text-xs text-ink-500">{{ t.roles.map((r) => `${r.roleName} ${fmtDays(r.days)} hr`).join(' · ') }}</div>
            </div>
            <span class="num text-sm">{{ formatIDR(t.price) }}</span>
            <button type="button" class="btn-action" @click="addFromTemplate(t)"><PlusIcon class="w-3.5 h-3.5" />Tambah</button>
          </div>
          <p v-if="!pickerList.length" class="py-6 text-center text-sm text-ink-500">
            Tidak ada template. <NuxtLink to="/system-projects/templates" class="underline">Buat template modul</NuxtLink>.
          </p>
        </div>
        <div class="flex justify-end"><button type="button" class="btn-primary" @click="showPicker = false">Selesai</button></div>
      </div>
    </AppModal>
  </div>
</template>
