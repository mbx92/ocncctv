<script setup>
import { ArrowPathIcon, CheckIcon, PauseIcon, XMarkIcon } from '@heroicons/vue/24/outline'
import { CheckIcon as CheckSolid } from '@heroicons/vue/24/solid'
import { daysBetween, shortDate } from '~/utils/dateText.js'
import { BLOCK_MODES, TEMP_ACTIVE_DAYS, billingSteps } from '~/utils/serviceBlock.js'

// Detail langganan → tab Server & blokir. Status layanan dimuat halaman induk karena dipakai juga di judul & kartu.
const props = defineProps({
  subscription: { type: Object, required: true },
  sv: { type: Object, required: true },
  loading: { type: Boolean, default: false }
})
// changed: muat ulang semua; reload: status layanan saja; open-invoice: buka invoice terlama.
const emit = defineEmits(['changed', 'reload', 'open-invoice'])
const base = computed(() => `/api/subscriptions/${props.subscription.id}/service`)

const isAdmin = computed(() => useState('authUser').value?.role === 'admin')
const busy = ref(false)
const errorText = (e) => e.data?.data?.message || e.data?.statusMessage || 'Gagal'
const running = computed(() => props.sv.apps.some((a) => !a.suspendedMode))
const suspended = computed(() => props.sv.apps.some((a) => a.suspendedMode))

async function act(fn, done) {
  busy.value = true
  try {
    const r = await fn()
    if (done) useToast().success(typeof done === 'function' ? done(r) : done)
    return true
  } catch (e) {
    useToast().error(errorText(e))
    return false
  } finally {
    busy.value = false
    emit('changed')
  }
}

// ---------- Hubungkan aplikasi ----------
const picker = ref(null)
async function openPicker() {
  busy.value = true
  try {
    picker.value = { uuid: '', apps: await $fetch('/api/coolify/applications') }
  } catch (e) {
    useToast().error(errorText(e))
  } finally {
    busy.value = false
  }
}
const appOptions = computed(() => (picker.value?.apps || []).filter((a) => !a.linked).map((a) => ({ value: a.uuid, label: a.domain ? `${a.name}, ${a.domain}` : a.name })))
async function linkApp() {
  if (await act(() => $fetch(`${base.value}/apps`, { method: 'POST', body: { uuid: picker.value.uuid } }), 'Aplikasi terhubung')) picker.value = null
}
async function unlink(app) {
  if (!(await useConfirm().confirm(`Lepas "${app.name}" dari langganan ini? Aplikasinya tetap berjalan di Coolify, tapi tidak lagi diblokir otomatis.`, { title: 'Lepas aplikasi', confirmText: 'Ya, lepas', variant: 'warning' }))) return
  await act(() => $fetch(`${base.value}/apps/${app.id}`, { method: 'DELETE' }), 'Aplikasi dilepas')
}

// ---------- Tindakan manual ----------
async function suspendNow() {
  const names = props.sv.apps.filter((a) => !a.suspendedMode).map((a) => a.name).join(', ')
  if (!(await useConfirm().confirm(`Tangguhkan ${names} sekarang? Klien langsung tidak bisa memakainya. Penangguhan manual tidak dibuka otomatis walau invoice sudah lunas.`, { title: 'Tangguhkan sekarang', confirmText: 'Ya, tangguhkan', variant: 'danger' }))) return
  await act(() => $fetch(`${base.value}/suspend`, { method: 'POST' }), 'Layanan ditangguhkan')
}
const temporary = computed(() => !!props.sv.invoice && props.sv.lateDays >= props.sv.config.warnDays)
async function resumeNow() {
  const msg = temporary.value ? `Aktifkan layanan sekarang? Masih ada tagihan belum lunas, jadi layanan tidak diblokir selama ${TEMP_ACTIVE_DAYS} hari ke depan saja.` : 'Aktifkan layanan sekarang?'
  if (!(await useConfirm().confirm(msg, { title: 'Aktifkan layanan', confirmText: 'Ya, aktifkan', variant: 'primary' }))) return
  await act(() => $fetch(`${base.value}/resume`, { method: 'POST' }), (r) => (r.until ? `Aktif lagi sampai ${formatDate(r.until)}` : 'Layanan aktif lagi'))
}

// ---------- Pengaturan ----------
const config = ref(null)
function currentConfig() {
  const c = props.sv.config
  return { enabled: c.enabled, warnDays: c.warnDays, suspendDays: c.suspendDays, mode: c.mode, exemptUntil: c.exemptUntil || '', graceNotice: c.graceNotice }
}
const putConfig = (body, done) => act(() => $fetch(base.value, { method: 'PUT', body }), done)
async function saveConfig() {
  if (await putConfig(config.value, 'Pengaturan blokir disimpan')) config.value = null
}
async function toggleEnabled(enabled) {
  const s = props.sv
  if (enabled && s.lateDays >= s.config.warnDays && !(await useConfirm().confirm(`${s.invoice.number} sudah telat ${s.lateDays} hari, jadi peringatan langsung berjalan${s.dryRun ? '' : ' dan layanan bisa ditangguhkan paling cepat besok'}. Nyalakan blokir otomatis?`, { title: 'Nyalakan blokir otomatis', confirmText: 'Ya, nyalakan', variant: 'warning' }))) return
  await putConfig({ ...currentConfig(), enabled }, enabled ? 'Blokir otomatis menyala' : 'Blokir otomatis dimatikan')
}

// Jangan blokir sampai…: menyalakan sakelar menampilkan pilihan tanggal, tersimpan setelah tanggal dipilih.
const exempt = computed(() => (props.sv.config.exemptUntil >= props.sv.today ? props.sv.config.exemptUntil : ''))
const pickExempt = ref(false)
async function toggleExempt(on) {
  if (on) { pickExempt.value = true; return }
  pickExempt.value = false
  if (exempt.value) await putConfig({ ...currentConfig(), exemptUntil: '' }, 'Pengecualian dihapus')
}
async function saveExempt(date) {
  if (!date || date === exempt.value) return
  if (await putConfig({ ...currentConfig(), exemptUntil: date }, `Tidak diblokir sampai ${formatDate(date)}`)) pickExempt.value = false
}

// ---------- Tampilan ----------
const usesTraefik = computed(() => props.sv.config.mode === 'traefik')
const pending = (a) => a.routeChangedAt && !a.routeAppliedAt && a.server
function appBadge(a) {
  if (pending(a)) return { label: 'Menunggu server', badge: 'bg-amber-100 text-amber-700' }
  return a.suspendedMode ? { label: 'Ditangguhkan', badge: 'bg-amber-100 text-amber-700' } : { label: 'Berjalan', badge: 'bg-emerald-100 text-emerald-700' }
}
function appNote(a) {
  if (a.liveError) return { text: a.liveError, bad: true }
  if (a.notice && !pending(a)) return { text: a.notice.detail, bad: !a.notice.ok }
  return { text: a.live ? `status Coolify ${a.live}` : pending(a) ? 'Traefik belum mengambil perubahan' : '' }
}
// Perubahan rute berlaku dalam beberapa detik: cek ulang sebentar.
let polls = 0
let timer = null
watch(() => props.sv, (v) => {
  clearTimeout(timer)
  if (!v.apps.some(pending)) polls = 0
  else if (polls < 10) { polls += 1; timer = setTimeout(() => emit('reload'), 3000) }
}, { immediate: true })
onBeforeUnmount(() => clearTimeout(timer))

const steps = computed(() => billingSteps(props.sv, {
  nextDueDate: props.subscription.nextDueDate,
  warnedOn: props.subscription.warnedInvoiceId === props.sv.invoice?.id ? props.subscription.warnedOn : null
}))
// Invoice yang masih menahan layanan; semuanya harus lunas sebelum terbuka lagi.
const overdueInvoices = computed(() => new Set(props.subscription.periods.filter((p) => p.invoiceStatus === 'unpaid' && p.dueDate < props.sv.today).map((p) => p.invoiceId)).size)
const domainCount = computed(() => props.sv.apps.filter((a) => a.suspendedMode === 'traefik').reduce((n, a) => n + (a.domains?.length || 1), 0))
const suspendedHow = computed(() => {
  if (domainCount.value) return `Traefik membelokkan ${domainCount.value} domain ke halaman pemberitahuan, aplikasinya tetap berjalan.`
  return props.sv.apps.some((a) => a.suspendedMode === 'stop') ? 'Aplikasinya dihentikan di Coolify.' : 'Aplikasinya diberi env SUSPENDED di Coolify.'
})
const reopenNote = computed(() => {
  if (props.sv.suspendedBy === 'manual') return 'Ditangguhkan manual, jadi hanya terbuka lewat tombol Aktifkan.'
  if (!props.sv.autoResume) return 'Aktif lagi otomatis dimatikan di Pengaturan, jadi buka lewat tombol Aktifkan.'
  return `Terbuka lagi otomatis setelah ${overdueInvoices.value > 1 ? `${overdueInvoices.value} invoice yang telat lunas` : 'invoice ditandai lunas'}.`
})
// Penjelasan keadaan sekarang, di bawah panel gelap.
const statusNote = computed(() => {
  const s = props.sv
  const c = s.config
  if (s.key === 'suspended') {
    const since = props.subscription.suspendedAt ? logTime(props.subscription.suspendedAt) : formatDate(s.suspendedOn)
    return `${s.partial ? 'Sebagian aplikasi' : 'Layanan'} ditangguhkan sejak ${since}. ${suspendedHow.value} ${reopenNote.value}`
  }
  if (s.key === 'warning') {
    const next = s.dryRun ? 'Mode uji menyala, jadi aplikasi tidak akan benar-benar ditangguhkan.' : s.suspendOn ? `Layanan ditangguhkan otomatis ${formatDate(s.suspendOn)} kalau belum lunas.` : ''
    return `${next}${s.graceShown ? ' Pengunjung situs melihat halaman masa tenggang sekali sehari.' : ''}`.trim()
  }
  if (s.key === 'exempt') return `Tidak diblokir sampai ${formatDate(c.exemptUntil)}. Setelah tanggal itu sistem mengecek lagi.`
  return ''
})
const flow = computed(() => steps.value.map((t) => ({
  ...t,
  text: [t.date && shortDate(t.date, props.sv.today), t.note].filter(Boolean).join(', ')
})))
const flowText = computed(() => {
  const i = flow.value.findLastIndex((t) => t.tone !== 'todo')
  return i < 0 ? `Berikutnya ${flow.value[0].label.toLowerCase()}, ${flow.value[0].text}` : `Tahap ${i + 1} dari ${flow.value.length}, ${flow.value[i].label.toLowerCase()}`
})
const nextIn = computed(() => (props.subscription.nextDueDate ? daysBetween(props.sv.today, props.subscription.nextDueDate) : null))
// Lingkaran: hari telat dibanding batas penangguhan. Penuh berarti batasnya sudah tercapai.
const ring = computed(() => {
  const { invoice, lateDays: late, config } = props.sv
  if (late) return { value: Math.round((late / config.suspendDays) * 100), big: late, small: 'hari telat', label: `Telat ${late} hari dari batas ${config.suspendDays} hari` }
  const left = invoice ? daysBetween(props.sv.today, invoice.dueDate) : nextIn.value
  return { value: 0, big: left ?? '–', small: left == null ? 'tidak ada tagihan' : 'hari lagi', label: left == null ? 'Tidak ada tagihan' : `Jatuh tempo ${left} hari lagi` }
})
const figures = computed(() => {
  const inv = props.sv.invoice
  if (!inv) return [['Tagihan berikutnya', props.subscription.nextDueDate ? formatDate(props.subscription.nextDueDate) : '–'], ['Jumlah', formatIDR(props.subscription.amount)]]
  return [['Invoice', inv.number], ['Jumlah', formatIDR(inv.total)], ['Terlambat', props.sv.lateDays ? `${props.sv.lateDays} hari` : 'Belum']]
})

const servers = computed(() => [...new Map(props.sv.apps.filter((a) => a.server).map((a) => [a.server.id, a.server])).values()])
function ago(sec) {
  if (sec == null) return 'belum pernah mengambil daftar'
  const t = sec < 90 ? `${sec} detik` : sec < 5400 ? `${Math.round(sec / 60)} menit` : `${Math.round(sec / 3600)} jam`
  return `terakhir mengambil daftar ${t} lalu`
}
const LOG = {
  warn: 'Peringatan',
  suspend: 'Ditangguhkan',
  resume: 'Aktif lagi',
  simulate: 'Simulasi',
  error: 'Gagal'
}
const allLogs = ref(false)
const logs = computed(() => (allLogs.value ? props.sv.logs : props.sv.logs.slice(0, 5)))
function logTime(v) {
  const d = new Date(v)
  return `${shortDate(todayOf(d), props.sv.today)}, ${String(d.getHours()).padStart(2, '0')}.${String(d.getMinutes()).padStart(2, '0')}`
}
const todayOf = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
const domainText = (a) => (a.domains?.length ? a.domains : [a.domain]).filter(Boolean).map((d) => d.replace(/^https?:\/\//, '')).join(', ')
const serverText = (a) => {
  if (!a.server) return usesTraefik.value ? 'server belum dipasang' : ''
  return `${a.server.name}${a.server.status === 'ok' ? '' : a.server.status === 'down' ? ', Traefik terputus' : ', belum tersambung'}`
}
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <section v-if="sv.apps.length && flow.length" class="panel-dark p-4 sm:p-6 lg:px-8" aria-label="Alur tagihan">
      <div class="flex items-center gap-5 lg:gap-10">
        <div class="hidden md:block min-w-0 flex-1">
          <ol class="grid grid-cols-5">
            <li v-for="(t, i) in flow" :key="t.mark" class="relative pr-3">
              <span v-if="i < flow.length - 1" class="absolute left-2 right-0 top-2 h-1" :class="flow[i + 1].tone === 'todo' ? 'bg-ink-700' : 'bg-accent-400'" aria-hidden="true" />
              <span class="relative grid h-5 w-5 place-items-center rounded-full" :class="{ done: 'bg-accent-400 text-ink-900', bad: 'bg-red-500', todo: 'bg-ink-700' }[t.tone]"><CheckSolid v-if="t.tone === 'done'" class="h-3 w-3" /></span>
              <span class="mt-2.5 block text-sm font-medium" :class="t.tone === 'todo' ? 'text-ink-300' : ''">{{ t.label }}</span>
              <span class="block text-xs" :class="t.tone === 'bad' ? 'text-red-400' : 'text-ink-300'">{{ t.text }}</span>
            </li>
          </ol>
          <dl class="mt-7 grid grid-cols-3 gap-4">
            <div v-for="[k, v] in figures" :key="k">
              <dt class="text-xs text-ink-300">{{ k }}</dt>
              <dd class="mt-0.5 text-lg font-semibold tracking-[-0.02em] break-words">{{ v }}</dd>
            </div>
          </dl>
        </div>
        <DualRing class="max-md:!w-36 max-md:!h-36" :outer="ring.value" :label="ring.label">
          <span class="block text-xl font-semibold tracking-[-0.02em]">{{ ring.big }}</span>
          <span class="block max-w-[4.5rem] text-xs text-ink-300">{{ ring.small }}</span>
        </DualRing>
        <dl class="md:hidden min-w-0 space-y-2">
          <div v-for="[k, v] in figures" :key="k">
            <dt class="text-xs text-ink-300">{{ k }}</dt>
            <dd class="font-semibold tracking-[-0.01em] break-words">{{ v }}</dd>
          </div>
        </dl>
      </div>
      <div class="md:hidden mt-4">
        <div class="flex gap-1" aria-hidden="true"><span v-for="t in flow" :key="t.mark" class="h-1.5 flex-1 rounded-full" :class="{ done: 'bg-accent-400', bad: 'bg-red-500', todo: 'bg-ink-700' }[t.tone]" /></div>
        <p class="mt-2 text-sm">{{ flowText }}</p>
      </div>
    </section>

    <div v-if="statusNote" class="rounded-card p-4 sm:px-6 flex flex-col gap-2 sm:flex-row sm:items-center sm:gap-6 text-sm" :class="sv.key === 'exempt' ? 'bg-accent-100 text-accent-800' : 'bg-amber-50 text-amber-900'" role="status">
      <p class="flex-1">{{ statusNote }}</p>
      <button v-if="sv.invoice" type="button" class="link-action self-start sm:self-auto" @click="emit('open-invoice')">Buka invoice</button>
    </div>

    <div class="grid grid-cols-1 gap-3 md:gap-4 items-start" :class="sv.apps.length ? 'lg:grid-cols-3' : ''">
      <div class="lg:col-span-2 space-y-3 md:space-y-4 min-w-0">
        <section class="panel p-4 md:p-6">
          <div class="flex items-center justify-between gap-3">
            <h2 class="panel-title">Aplikasi dan domain</h2>
            <span class="flex items-center gap-2">
              <span v-if="sv.dryRun && sv.apps.length" class="badge whitespace-nowrap bg-ink-100 text-ink-600">Mode uji</span>
              <button v-if="isAdmin" type="button" class="link-action" :disabled="busy" @click="openPicker">Hubungkan<span class="hidden sm:inline"> aplikasi</span></button>
              <button v-if="sv.apps.length" type="button" class="-my-1.5 -mr-2 grid h-9 w-9 place-items-center rounded-lg text-ink-500 hover:bg-ink-100" title="Muat ulang status" aria-label="Muat ulang status" :disabled="loading" @click="emit('reload')"><ArrowPathIcon class="w-5 h-5" :class="loading ? 'animate-spin' : ''" /></button>
            </span>
          </div>
          <p v-if="!sv.apps.length" class="mt-2 text-sm text-ink-500">Belum ada aplikasi terhubung. Hubungkan aplikasi klien di Coolify supaya bisa ditangguhkan otomatis saat tagihan lewat masa tenggang.</p>
          <ul v-else class="mt-1 divide-y divide-ink-200">
            <li v-for="a in sv.apps" :key="a.id" class="flex flex-wrap items-center gap-x-3 gap-y-2 py-3">
              <div class="min-w-0 flex-1 basis-24">
                <p class="text-sm font-semibold break-words">{{ a.name }}</p>
                <p class="text-xs text-ink-500 break-words">{{ [domainText(a), serverText(a)].filter(Boolean).join(', ') || 'tanpa domain' }}</p>
                <p v-if="appNote(a).text" class="text-xs" :class="appNote(a).bad ? 'text-red-600' : 'text-ink-500'">{{ appNote(a).text }}</p>
              </div>
              <span class="badge" :class="appBadge(a).badge">{{ appBadge(a).label }}</span>
              <a v-if="a.domain" :href="a.domains?.[0] || `https://${a.domain}`" target="_blank" rel="noopener" class="btn-secondary">Buka</a>
              <RowMenu v-if="isAdmin && !a.suspendedMode" class="-mr-2" :items="[{ label: 'Lepas dari langganan', icon: XMarkIcon, danger: true, disabled: busy, onClick: () => unlink(a) }]" :label="`Aksi ${a.name}`" />
            </li>
          </ul>
          <p v-if="servers.length" class="mt-2 text-xs text-ink-500"><template v-for="s in servers" :key="s.id">Traefik di {{ s.name }} {{ ago(s.secondsAgo) }}. </template></p>
        </section>

        <section v-if="sv.logs.length" class="panel p-4 md:p-6">
          <div class="flex items-center justify-between gap-3">
            <h2 class="panel-title">Riwayat</h2>
            <button v-if="sv.logs.length > 5" type="button" class="link-action" @click="allLogs = !allLogs">{{ allLogs ? 'Ringkas' : 'Semua' }}</button>
          </div>
          <ul class="mt-1 divide-y divide-ink-200">
            <li v-for="l in logs" :key="l.id" class="py-3 last:pb-0">
              <p class="text-sm font-semibold" :class="l.action === 'error' ? 'text-red-600' : ''">{{ LOG[l.action] || l.action }}</p>
              <p class="text-sm text-ink-600 break-words">{{ l.detail.replaceAll(' · ', ', ') }}</p>
              <p class="text-xs text-ink-500">{{ [logTime(l.createdAt), l.actor, l.appliedSeconds != null && `berlaku dalam ${l.appliedSeconds} detik`].filter(Boolean).join(', ') }}</p>
            </li>
          </ul>
        </section>
      </div>

      <div v-if="sv.apps.length" class="space-y-3 md:space-y-4 min-w-0">
        <section class="panel p-4 md:p-6">
          <div class="flex items-center justify-between gap-3">
            <h2 class="panel-title">Pengaturan</h2>
            <button v-if="isAdmin" type="button" class="link-action" @click="config = currentConfig()">Ubah</button>
          </div>
          <div class="mt-3 divide-y divide-ink-200 [&>*]:py-3 [&>:first-child]:pt-0">
            <AppSwitch :model-value="sv.config.enabled" :disabled="!isAdmin || busy" label="Tangguhkan otomatis" :hint="`${sv.config.suspendDays} hari setelah jatuh tempo`" @update:model-value="toggleEnabled" />
            <AppSwitch :model-value="sv.config.graceNotice" :disabled="!isAdmin || busy || !sv.config.enabled" label="Halaman peringatan" :hint="`Tampil sekali sehari mulai ${sv.config.warnDays} hari telat`" @update:model-value="(v) => putConfig({ ...currentConfig(), graceNotice: v }, v ? 'Halaman peringatan menyala' : 'Halaman peringatan dimatikan')" />
            <div class="space-y-3">
              <AppSwitch :model-value="!!exempt || pickExempt" :disabled="!isAdmin || busy" label="Jangan blokir dulu" :hint="exempt ? `Sampai ${formatDate(exempt)}` : 'Untuk klien yang sudah janji bayar'" @update:model-value="toggleExempt" />
              <DateInput v-if="pickExempt" :min="sv.today" :model-value="exempt" @update:model-value="saveExempt" />
            </div>
            <dl class="space-y-2.5 text-sm !pb-0">
              <div class="flex justify-between gap-3"><dt class="text-ink-500">Cara</dt><dd class="text-right font-medium">{{ BLOCK_MODES[sv.config.mode].label }}</dd></div>
              <div class="flex justify-between gap-3"><dt class="text-ink-500">Aktif lagi</dt><dd class="text-right font-medium">{{ sv.autoResume ? 'Otomatis saat lunas' : 'Manual' }}</dd></div>
            </dl>
          </div>
        </section>

        <template v-if="isAdmin">
          <button v-if="suspended" type="button" class="btn-secondary w-full" :disabled="busy" @click="resumeNow"><ArrowPathIcon />{{ temporary ? 'Aktifkan sementara' : 'Aktifkan' }}</button>
          <button v-if="running" type="button" class="btn-danger w-full" :disabled="busy" @click="suspendNow"><PauseIcon />Tangguhkan sekarang</button>
          <p v-if="suspended && temporary" class="text-xs text-ink-500">Invoice masih telat, jadi layanan hanya dibuka {{ TEMP_ACTIVE_DAYS }} hari.</p>
        </template>
      </div>
    </div>

    <AppModal v-if="picker" title="Hubungkan aplikasi" :subtitle="subscription.customerName" @close="picker = null">
      <form class="space-y-4" @submit.prevent="linkApp">
        <div>
          <span class="label">Aplikasi di Coolify</span>
          <AppSelect v-model="picker.uuid" :options="appOptions" placeholder="Pilih aplikasi" empty-text="Semua aplikasi sudah terhubung" aria-label="Aplikasi di Coolify" />
        </div>
        <p class="text-xs text-ink-500">Pastikan ini aplikasi milik {{ subscription.customerName }}. Satu aplikasi hanya bisa terhubung ke satu langganan.</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="picker = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="busy || !picker.uuid"><CheckIcon />Hubungkan</button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="config" title="Pengaturan blokir" :subtitle="subscription.customerName" @close="config = null">
      <form class="space-y-4" @submit.prevent="saveConfig">
        <AppSwitch v-model="config.enabled" label="Blokir otomatis" hint="Bila mati, layanan hanya bisa ditangguhkan manual" />
        <div class="grid grid-cols-2 gap-4">
          <label class="block min-w-0"><span class="label">Peringatan</span><span class="unit-input"><input v-model.number="config.warnDays" type="number" min="1" max="60" class="!text-left" />hari</span><span class="mt-1 block text-xs text-ink-500">setelah jatuh tempo</span></label>
          <label class="block min-w-0"><span class="label">Tangguhkan</span><span class="unit-input"><input v-model.number="config.suspendDays" type="number" min="2" max="90" class="!text-left" />hari</span><span class="mt-1 block text-xs text-ink-500">setelah jatuh tempo</span></label>
        </div>
        <div>
          <span class="label">Cara memblokir</span>
          <AppSelect v-model="config.mode" :options="Object.entries(BLOCK_MODES).map(([value, m]) => ({ value, label: m.label }))" aria-label="Cara memblokir" />
          <p class="mt-1 text-xs text-ink-500">{{ BLOCK_MODES[config.mode]?.description }}</p>
        </div>
        <div class="date-field">
          <span class="label">Jangan blokir sampai</span>
          <DateInput v-model="config.exemptUntil" placeholder="Opsional" />
          <p v-if="suspended && sv.autoResume && sv.suspendedBy === 'auto' && config.exemptUntil >= sv.today" class="mt-1 text-xs text-ink-500">Layanan yang sedang ditangguhkan akan dibuka pada pengecekan berikutnya.</p>
        </div>
        <AppSwitch v-model="config.graceNotice" :disabled="!config.enabled" label="Halaman masa tenggang" hint="Pengunjung melihat hitungan hari sekali sehari, lalu bisa lanjut. Perlu Traefik di servernya dan tidak tampil selama mode uji." />
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="config = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="busy"><CheckIcon />Simpan</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
