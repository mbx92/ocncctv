<script setup>
import { LinkIcon, XMarkIcon, ArrowTopRightOnSquareIcon, LockClosedIcon, ExclamationTriangleIcon, ShieldCheckIcon, CheckCircleIcon, DocumentTextIcon, PlayIcon, PauseIcon, ArrowPathIcon, Cog6ToothIcon } from '@heroicons/vue/24/outline'
import { BLOCK_MODES, SERVICE_STATUSES, TEMP_ACTIVE_DAYS, billingSteps } from '~/utils/serviceBlock.js'

// Detail langganan → tab Server & blokir. Status layanan dimuat halaman induk karena dipakai juga di judul & kartu.
const props = defineProps({
  subscription: { type: Object, required: true },
  sv: { type: Object, required: true },
  loading: { type: Boolean, default: false }
})
// changed: muat ulang semua; reload: status layanan saja; pay / open-invoice: untuk invoice terlama.
const emit = defineEmits(['changed', 'reload', 'pay', 'open-invoice'])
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
const appOptions = computed(() => (picker.value?.apps || []).filter((a) => !a.linked).map((a) => ({ value: a.uuid, label: a.domain ? `${a.name} · ${a.domain}` : a.name })))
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
  return a.suspendedMode ? { label: 'Ditangguhkan', badge: 'bg-red-100 text-red-700' } : { label: 'Tidak diblokir', badge: 'bg-emerald-100 text-emerald-700' }
}
function appNote(a) {
  if (a.liveError) return { text: a.liveError, bad: true }
  if (a.notice && !pending(a)) return { text: a.notice.detail, bad: !a.notice.ok }
  return { text: a.live ? `Coolify: ${a.live}` : pending(a) ? 'Traefik belum mengambil perubahan' : '' }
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
const flowNote = computed(() => {
  const c = props.sv.config
  const rule = c.enabled ? `Masa tenggat langganan ini: peringatan H+${c.warnDays}, ditangguhkan H+${c.suspendDays}.` : 'Blokir otomatis dimatikan untuk langganan ini.'
  return exempt.value ? `${rule} Dikecualikan sampai ${formatDate(exempt.value)}.` : rule
})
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
const banner = computed(() => ({
  suspended: { box: 'bg-red-100 text-red-800', icon: LockClosedIcon },
  warning: { box: 'bg-amber-100 text-amber-900', icon: ExclamationTriangleIcon },
  exempt: { box: 'bg-violet-100 text-violet-900', icon: ShieldCheckIcon }
}[props.sv.key]))

const servers = computed(() => [...new Map(props.sv.apps.filter((a) => a.server).map((a) => [a.server.id, a.server])).values()])
function ago(sec) {
  if (sec == null) return 'belum pernah mengambil daftar'
  const t = sec < 90 ? `${sec} detik` : sec < 5400 ? `${Math.round(sec / 60)} menit` : `${Math.round(sec / 3600)} jam`
  return `terakhir mengambil daftar ${t} lalu`
}
const LEGEND = computed(() => [
  ['active', 'Tidak ada invoice lewat tenggat'],
  ['warning', `Lewat H+${props.sv.config.warnDays}, ditangguhkan di H+${props.sv.config.suspendDays}`],
  ['suspended', props.sv.config.mode === 'traefik' ? 'Domain dibelokkan oleh Traefik' : 'Aplikasi tidak bisa dipakai klien'],
  ['exempt', 'Blokir dilewati sampai tanggal tertentu']
])

const LOG = {
  warn: { label: 'Peringatan', dot: 'bg-amber-500' },
  suspend: { label: 'Ditangguhkan', dot: 'bg-red-600' },
  resume: { label: 'Aktif lagi', dot: 'bg-emerald-600' },
  simulate: { label: 'Simulasi', dot: 'bg-ink-400' },
  error: { label: 'Gagal', dot: 'bg-red-600' }
}
function logTime(v) {
  const d = new Date(v)
  return `${formatDate(todayOf(d))}, ${String(d.getHours()).padStart(2, '0')}.${String(d.getMinutes()).padStart(2, '0')}`
}
const todayOf = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
</script>

<template>
  <div class="grid gap-5 xl:grid-cols-[minmax(0,1fr)_22.5rem] items-start">
    <div class="space-y-5 min-w-0">
      <div v-if="banner" class="rounded-lg px-4 py-3.5 flex gap-3" :class="banner.box">
        <component :is="banner.icon" class="w-5 h-5 shrink-0 mt-0.5" />
        <div class="min-w-0 flex-1">
          <template v-if="sv.key === 'suspended'">
            <div class="font-semibold">{{ sv.partial ? 'Sebagian aplikasi ditangguhkan' : 'Layanan ditangguhkan' }} sejak {{ subscription.suspendedAt ? logTime(subscription.suspendedAt) : formatDate(sv.suspendedOn) }}</div>
            <p class="text-sm mt-0.5 text-ink-700">
              <template v-if="sv.invoice && sv.lateDays">Invoice {{ sv.invoice.number }} ({{ formatIDR(sv.invoice.total) }}) lewat {{ sv.lateDays }} hari dari jatuh tempo {{ formatDate(sv.invoice.dueDate) }}. </template>
              {{ suspendedHow }} {{ reopenNote }}
            </p>
          </template>
          <template v-else-if="sv.key === 'warning'">
            <div class="font-semibold">{{ sv.invoice.number }} telat {{ sv.lateDays }} hari</div>
            <p class="text-sm mt-0.5 text-ink-700">
              {{ formatIDR(sv.invoice.total) }}, jatuh tempo {{ formatDate(sv.invoice.dueDate) }}.
              <template v-if="sv.dryRun">Mode uji menyala, jadi aplikasi tidak akan benar-benar ditangguhkan.</template>
              <template v-else-if="sv.suspendOn">Ditangguhkan otomatis {{ formatDate(sv.suspendOn) }} kalau belum lunas.</template>
              <template v-if="sv.graceShown"> Pengunjung situs melihat halaman masa tenggang sekali sehari.</template>
            </p>
          </template>
          <template v-else>
            <div class="font-semibold">Tidak diblokir sampai {{ formatDate(sv.config.exemptUntil) }}</div>
            <p class="text-sm mt-0.5 text-ink-700">{{ sv.invoice && sv.lateDays ? `${sv.invoice.number} telat ${sv.lateDays} hari. Setelah tanggal itu sistem mengecek lagi.` : 'Setelah tanggal itu blokir otomatis berlaku lagi.' }}</p>
          </template>
          <div v-if="sv.invoice && sv.lateDays" class="flex flex-wrap gap-2 mt-3">
            <button type="button" class="btn-primary" @click="emit('pay')"><CheckCircleIcon class="w-4 h-4" />Tandai invoice lunas</button>
            <button type="button" class="btn-secondary" @click="emit('open-invoice')"><DocumentTextIcon class="w-4 h-4" />Buka invoice</button>
          </div>
        </div>
      </div>

      <div v-if="sv.apps.length && steps.length" class="panel">
        <div class="panel-header">
          <span class="panel-title">Alur tagihan · {{ sv.invoice ? sv.invoice.number : 'periode berikutnya' }}</span>
          <span class="text-xs text-ink-500 whitespace-nowrap">Hari ini: {{ formatDate(sv.today) }}</span>
        </div>
        <div class="px-4 py-5">
          <ol class="flex flex-col sm:flex-row">
            <li v-for="(t, i) in steps" :key="t.mark" class="relative flex sm:flex-1 sm:flex-col sm:items-center gap-3 sm:gap-1 pb-4 last:pb-0 sm:pb-0 sm:text-center">
              <span
                v-if="i"
                class="absolute left-[17px] -top-4 h-4 w-0.5 sm:left-auto sm:top-[17px] sm:h-0.5 sm:right-1/2 sm:w-full"
                :class="t.tone === 'todo' ? 'bg-ink-200' : 'bg-accent-500'"
                aria-hidden="true"
              />
              <span
                class="relative z-[1] w-9 h-9 shrink-0 rounded-full grid place-items-center text-[10px] font-bold"
                :class="{ done: 'bg-accent-500 text-white', bad: 'bg-red-700 text-white', todo: 'bg-white border border-ink-300 text-ink-600' }[t.tone]"
              >{{ t.mark }}</span>
              <span class="min-w-0 sm:px-1">
                <span class="block text-sm font-semibold" :class="t.tone === 'bad' ? 'text-red-700' : 'text-ink-800'">{{ t.label }}</span>
                <span class="block text-xs text-ink-500">{{ [t.date && formatDate(t.date), t.note].filter(Boolean).join(' · ') }}</span>
              </span>
            </li>
          </ol>
          <p class="text-xs text-ink-500 mt-4">{{ flowNote }}</p>
        </div>
      </div>

      <div class="panel">
        <div class="panel-header">
          <span class="flex items-center gap-2">
            <span class="panel-title">Aplikasi & domain</span>
            <span v-if="sv.dryRun && sv.apps.length" class="badge bg-ink-200 text-ink-600">Mode uji</span>
          </span>
          <span class="flex items-center gap-3">
            <button v-if="sv.apps.length" type="button" class="btn-action" title="Muat ulang status" aria-label="Muat ulang status" :disabled="loading" @click="emit('reload')"><ArrowPathIcon class="w-4 h-4" :class="loading ? 'animate-spin' : ''" /></button>
            <button v-if="isAdmin" type="button" class="text-xs font-semibold text-accent-700 hover:underline disabled:opacity-50" :disabled="busy" @click="openPicker">+ Hubungkan aplikasi</button>
          </span>
        </div>
        <p v-if="!sv.apps.length" class="p-4 text-sm text-ink-500">Belum ada aplikasi terhubung. Hubungkan aplikasi klien di Coolify agar bisa ditangguhkan otomatis saat tagihan melewati tenggat.</p>
        <div v-else class="overflow-x-auto">
          <table class="table-std">
            <thead><tr><th>Aplikasi</th><th>Server</th><th>Domain</th><th>Status</th><th class="text-right">Aksi</th></tr></thead>
            <tbody>
              <tr v-for="a in sv.apps" :key="a.id">
                <td class="font-medium" :title="a.uuid">{{ a.name }}</td>
                <td class="text-sm">
                  <template v-if="a.server">{{ a.server.name }}<div v-if="a.server.status !== 'ok'" class="text-[11px] text-red-600">{{ a.server.status === 'down' ? 'Traefik terputus' : 'Belum tersambung' }}</div></template>
                  <span v-else class="text-xs text-ink-400">{{ usesTraefik ? 'belum dipasang' : '—' }}</span>
                </td>
                <td class="text-sm">
                  <div v-for="d in (a.domains?.length ? a.domains : [a.domain || '—'])" :key="d">{{ d.replace(/^https?:\/\//, '') }}</div>
                </td>
                <td>
                  <span class="badge" :class="appBadge(a).badge">{{ appBadge(a).label }}</span>
                  <div class="text-[11px] mt-0.5" :class="appNote(a).bad ? 'text-red-600' : 'text-ink-500'">{{ appNote(a).text }}</div>
                </td>
                <td>
                  <div class="btn-actions justify-end">
                    <a v-if="a.domain" :href="a.domains?.[0] || `https://${a.domain}`" target="_blank" rel="noopener" class="btn-action">Buka<ArrowTopRightOnSquareIcon class="w-4 h-4" /></a>
                    <button v-if="isAdmin && !a.suspendedMode" type="button" class="btn-action-danger" title="Lepas dari langganan" :disabled="busy" @click="unlink(a)"><XMarkIcon class="w-4 h-4" /></button>
                  </div>
                </td>
              </tr>
            </tbody>
          </table>
        </div>
        <p v-if="servers.length" class="px-4 py-2.5 text-xs text-ink-500 bg-ink-50 border-t border-ink-200 rounded-b-lg">
          <template v-for="s in servers" :key="s.id">Traefik di {{ s.name }} {{ ago(s.secondsAgo) }}. </template>
        </p>
      </div>

      <div v-if="sv.logs.length" class="panel">
        <div class="panel-header">
          <span class="panel-title">Log blokir</span>
          <NuxtLink v-if="isAdmin" to="/settings?tab=audit" class="text-xs font-semibold text-accent-700 hover:underline">Lihat di Log aktivitas</NuxtLink>
        </div>
        <div class="overflow-auto max-h-96">
          <table class="table-std">
            <thead><tr><th>Waktu</th><th>Kejadian</th><th>Oleh</th><th>Berlaku dalam</th></tr></thead>
            <tbody>
              <tr v-for="l in sv.logs" :key="l.id">
                <td class="text-xs tabular-nums whitespace-nowrap">{{ logTime(l.createdAt) }}</td>
                <td class="text-sm min-w-[16rem]">
                  <span class="flex gap-2"><span class="w-2 h-2 rounded-full shrink-0 mt-1.5" :class="LOG[l.action]?.dot || 'bg-ink-400'" /><span class="min-w-0 break-words"><b class="font-medium">{{ LOG[l.action]?.label || l.action }}</b> · {{ l.detail }}</span></span>
                </td>
                <td class="text-sm text-ink-600">{{ l.actor }}</td>
                <td class="text-xs tabular-nums whitespace-nowrap" :class="l.appliedSeconds != null ? 'text-emerald-700' : 'text-ink-400'">{{ l.appliedSeconds != null ? `${l.appliedSeconds} detik` : '—' }}</td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>
    </div>

    <aside v-if="sv.apps.length" class="space-y-5 min-w-0 md:grid md:grid-cols-2 md:gap-5 md:space-y-0 xl:block xl:space-y-5">
      <div class="panel">
        <div class="panel-header">
          <span class="panel-title">Pengaturan blokir</span>
          <span class="badge" :class="sv.config.enabled ? 'bg-emerald-100 text-emerald-700' : 'bg-ink-200 text-ink-500'">{{ sv.config.enabled ? 'Aktif' : 'Mati' }}</span>
        </div>
        <div class="p-4 space-y-4">
          <AppSwitch :model-value="sv.config.enabled" :disabled="!isAdmin || busy" label="Blokir otomatis" :hint="usesTraefik ? 'Belokkan domain ke halaman pemberitahuan saat invoice lewat masa tenggat.' : 'Tangguhkan aplikasi saat invoice lewat masa tenggat.'" @update:model-value="toggleEnabled" />
          <dl class="space-y-3 text-sm">
            <div class="flex justify-between gap-3"><dt class="text-ink-500">Peringatan</dt><dd class="text-right">H+{{ sv.config.warnDays }} setelah jatuh tempo</dd></div>
            <div class="flex justify-between gap-3"><dt class="text-ink-500">Tangguhkan</dt><dd class="text-right">H+{{ sv.config.suspendDays }} setelah jatuh tempo</dd></div>
            <div class="flex justify-between gap-3"><dt class="text-ink-500">Cara</dt><dd class="text-right">{{ BLOCK_MODES[sv.config.mode].label }}</dd></div>
            <div class="flex justify-between gap-3"><dt class="text-ink-500">Aktif lagi</dt><dd class="text-right">{{ sv.autoResume ? 'Otomatis saat lunas' : 'Manual' }}</dd></div>
            <div class="flex justify-between gap-3"><dt class="text-ink-500">Halaman masa tenggang</dt><dd class="text-right">{{ sv.config.graceNotice ? 'Menyala' : 'Mati' }}</dd></div>
          </dl>
          <div class="rounded-lg bg-ink-50 p-3 space-y-3">
            <AppSwitch :model-value="!!exempt || pickExempt" :disabled="!isAdmin || busy" label="Jangan blokir sampai…" :hint="exempt ? `Dikecualikan sampai ${formatDate(exempt)}.` : 'Untuk klien yang sudah janji bayar.'" @update:model-value="toggleExempt" />
            <DateInput v-if="pickExempt" :min="sv.today" :model-value="exempt" @update:model-value="saveExempt" />
          </div>
          <button v-if="isAdmin" type="button" class="btn-secondary" @click="config = currentConfig()"><Cog6ToothIcon class="w-4 h-4" />Ubah pengaturan</button>
        </div>
      </div>

      <div v-if="isAdmin" class="panel">
        <div class="panel-header"><span class="panel-title">Tindakan manual</span></div>
        <div class="p-4 space-y-2.5">
          <div class="flex items-center gap-2 text-sm text-ink-500">Status sekarang <span class="badge" :class="SERVICE_STATUSES[sv.key].badge">{{ SERVICE_STATUSES[sv.key].label }}</span></div>
          <button type="button" class="btn-primary w-full" :disabled="busy || !suspended" @click="resumeNow"><PlayIcon class="w-4 h-4" />{{ temporary ? `Aktifkan sementara (${TEMP_ACTIVE_DAYS} hari)` : 'Aktifkan' }}</button>
          <button type="button" class="btn-secondary w-full" :disabled="busy || !running" @click="suspendNow"><PauseIcon class="w-4 h-4" />Tangguhkan sekarang</button>
          <p class="text-xs text-ink-500">Kalau invoice masih telat, Aktifkan hanya membuka layanan {{ TEMP_ACTIVE_DAYS }} hari, lalu sistem mengecek lagi. Setiap tindakan minta konfirmasi dan tercatat di log.</p>
        </div>
      </div>

      <div class="panel">
        <div class="panel-header"><span class="panel-title">Arti status</span></div>
        <ul class="p-4 space-y-2.5 text-xs text-ink-600">
          <li v-for="[key, text] in LEGEND" :key="key" class="flex items-center gap-2.5"><span class="badge shrink-0" :class="SERVICE_STATUSES[key].badge">{{ SERVICE_STATUSES[key].label }}</span>{{ text }}</li>
        </ul>
      </div>
    </aside>

    <AppModal v-if="picker" title="Hubungkan aplikasi" @close="picker = null">
      <form class="space-y-3" @submit.prevent="linkApp">
        <div>
          <label class="label">Aplikasi di Coolify</label>
          <AppSelect v-model="picker.uuid" :options="appOptions" placeholder="Pilih aplikasi" empty-text="Semua aplikasi sudah terhubung" />
        </div>
        <p class="text-xs text-ink-500">Pastikan ini aplikasi milik {{ subscription.customerName }}. Satu aplikasi hanya bisa terhubung ke satu langganan.</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="picker = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="busy || !picker.uuid"><LinkIcon class="w-4 h-4" />Hubungkan</button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="config" title="Pengaturan blokir" @close="config = null">
      <form class="space-y-4" @submit.prevent="saveConfig">
        <AppSwitch v-model="config.enabled" label="Blokir otomatis" hint="Bila dimatikan, layanan hanya bisa ditangguhkan manual." />
        <div class="grid grid-cols-2 gap-3">
          <div><label class="label" for="block-warn">Peringatan (H+)</label><input id="block-warn" v-model.number="config.warnDays" type="number" min="1" max="60" class="input" /></div>
          <div><label class="label" for="block-suspend">Tangguhkan (H+)</label><input id="block-suspend" v-model.number="config.suspendDays" type="number" min="2" max="90" class="input" /></div>
        </div>
        <div>
          <label class="label">Cara memblokir</label>
          <AppSelect v-model="config.mode" :options="Object.entries(BLOCK_MODES).map(([value, m]) => ({ value, label: m.label }))" />
          <p class="text-xs text-ink-500 mt-1">{{ BLOCK_MODES[config.mode]?.description }}</p>
        </div>
        <div>
          <label class="label">Jangan blokir sampai (opsional)</label>
          <DateInput v-model="config.exemptUntil" />
          <p v-if="suspended && sv.autoResume && sv.suspendedBy === 'auto' && config.exemptUntil >= sv.today" class="text-xs text-ink-500 mt-1">Layanan yang sedang ditangguhkan akan dibuka pada pengecekan berikutnya.</p>
        </div>
        <AppSwitch v-model="config.graceNotice" :disabled="!config.enabled" label="Halaman masa tenggang" hint="Sejak hari peringatan, semua pengunjung situs melihat hitungan hari sekali sehari, lalu bisa lanjut. Perlu Traefik di servernya, dan tidak tampil selama mode uji." />
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="config = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="busy">Simpan</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
