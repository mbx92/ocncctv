<script setup>
import { LinkIcon, XMarkIcon, ArrowTopRightOnSquareIcon, LockClosedIcon, LockOpenIcon, ChatBubbleLeftRightIcon, ArrowPathIcon, Cog6ToothIcon } from '@heroicons/vue/24/outline'
import { BLOCK_MODES, SERVICE_STATUSES, TEMP_ACTIVE_DAYS, waNumber } from '~/utils/serviceBlock.js'

// Detail langganan → Server & blokir (Coolify). Muncul setelah Coolify diatur di Pengaturan.
const props = defineProps({ subscription: { type: Object, required: true } })
const emit = defineEmits(['changed'])
const base = computed(() => `/api/subscriptions/${props.subscription.id}/service`)
const { data: sv, refresh, status: loading } = await useFetch(base, { query: { live: 1 }, server: false, lazy: true })
// Status tagihan berubah (mis. tarif, jeda) → muat ulang.
watch(() => props.subscription, () => refresh())

const isAdmin = computed(() => useState('authUser').value?.role === 'admin')
const busy = ref(false)
const errorText = (e) => e.data?.data?.message || e.data?.statusMessage || 'Gagal'
const running = computed(() => (sv.value?.apps || []).some((a) => !a.suspendedMode))
const suspended = computed(() => (sv.value?.apps || []).some((a) => a.suspendedMode))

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
    await refresh()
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
  const names = sv.value.apps.filter((a) => !a.suspendedMode).map((a) => a.name).join(', ')
  if (!(await useConfirm().confirm(`Tangguhkan ${names} sekarang? Klien langsung tidak bisa memakainya. Penangguhan manual tidak dibuka otomatis walau invoice sudah lunas.`, { title: 'Tangguhkan sekarang', confirmText: 'Ya, tangguhkan', variant: 'danger' }))) return
  await act(() => $fetch(`${base.value}/suspend`, { method: 'POST' }), 'Layanan ditangguhkan')
}
const temporary = computed(() => !!sv.value?.invoice && sv.value.lateDays >= sv.value.config.warnDays)
async function resumeNow() {
  const msg = temporary.value ? `Aktifkan layanan sekarang? Masih ada tagihan belum lunas, jadi layanan tidak diblokir selama ${TEMP_ACTIVE_DAYS} hari ke depan saja.` : 'Aktifkan layanan sekarang?'
  if (!(await useConfirm().confirm(msg, { title: 'Aktifkan layanan', confirmText: 'Ya, aktifkan', variant: 'primary' }))) return
  await act(() => $fetch(`${base.value}/resume`, { method: 'POST' }), (r) => (r.until ? `Aktif lagi sampai ${formatDate(r.until)}` : 'Layanan aktif lagi'))
}

// ---------- Pengaturan ----------
const config = ref(null)
function openConfig() {
  const c = sv.value.config
  config.value = { enabled: c.enabled, warnDays: c.warnDays, suspendDays: c.suspendDays, mode: c.mode, exemptUntil: c.exemptUntil || '', graceNotice: c.graceNotice }
}
async function saveConfig() {
  if (await act(() => $fetch(base.value, { method: 'PUT', body: config.value }), 'Pengaturan blokir disimpan')) config.value = null
}

// ---------- Tampilan ----------
const usesTraefik = computed(() => sv.value?.config.mode === 'traefik')
const pending = (a) => a.routeChangedAt && !a.routeAppliedAt && a.server
function appBadge(a) {
  if (pending(a)) return { label: 'Menunggu server', badge: 'bg-amber-50 text-amber-700' }
  return a.suspendedMode ? { label: 'Ditangguhkan', badge: 'bg-red-50 text-red-700' } : { label: 'Tidak diblokir', badge: 'bg-emerald-50 text-emerald-700' }
}
function appNote(a) {
  if (a.liveError) return { text: a.liveError, bad: true }
  if (a.notice && !pending(a)) return { text: a.notice.detail, bad: !a.notice.ok }
  return { text: a.live ? `Coolify: ${a.live}` : pending(a) ? 'Traefik belum mengambil perubahan' : '' }
}
// Perubahan rute berlaku dalam beberapa detik: cek ulang sebentar.
let polls = 0
let timer = null
watch(sv, (v) => {
  clearTimeout(timer)
  if (v?.apps.some(pending) && polls < 10) { polls += 1; timer = setTimeout(refresh, 3000) }
  else if (!v?.apps.some(pending)) polls = 0
})
onBeforeUnmount(() => clearTimeout(timer))
const timeline = computed(() => {
  const s = sv.value
  if (!s?.invoice) return []
  return [
    { label: 'Jatuh tempo', date: s.invoice.dueDate },
    { label: 'Peringatan', date: s.warnOn },
    { label: suspended.value ? 'Ditangguhkan' : 'Tangguhkan', date: suspended.value ? s.suspendedOn : s.suspendOn }
  ].filter((t) => t.date).map((t) => ({ ...t, past: t.date <= s.today }))
})
const waLink = computed(() => {
  const s = sv.value
  const phone = waNumber(props.subscription.customerContact)
  if (!phone || !s?.invoice) return null
  const consequence = suspended.value
    ? 'Layanan sementara ditangguhkan dan akan aktif kembali setelah pembayaran kami terima.'
    : s.suspendOn && !s.dryRun ? `Bila belum dibayar, layanan akan ditangguhkan sementara pada ${formatDate(s.suspendOn)}.` : 'Mohon segera diselesaikan.'
  const text = `Halo ${props.subscription.customerName}, invoice ${s.invoice.number} untuk ${props.subscription.name} sudah melewati jatuh tempo ${formatDate(s.invoice.dueDate)}. ${consequence} Terima kasih.`
  return `https://wa.me/${phone}?text=${encodeURIComponent(text)}`
})
const LOG = {
  warn: { label: 'Peringatan', badge: 'bg-amber-50 text-amber-700' },
  suspend: { label: 'Ditangguhkan', badge: 'bg-red-50 text-red-700' },
  resume: { label: 'Aktif lagi', badge: 'bg-emerald-50 text-emerald-700' },
  simulate: { label: 'Simulasi', badge: 'bg-ink-100 text-ink-600' },
  error: { label: 'Gagal', badge: 'bg-red-50 text-red-700' }
}
function logTime(v) {
  const d = new Date(v)
  return `${formatDate(todayOf(d))} ${String(d.getHours()).padStart(2, '0')}.${String(d.getMinutes()).padStart(2, '0')}`
}
const todayOf = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
</script>

<template>
  <div v-if="sv && (sv.configured || sv.apps.length)" id="server" class="panel">
    <div class="panel-header flex-wrap gap-2">
      <span class="flex items-center gap-2">
        <span class="panel-title">Server & blokir</span>
        <span class="badge" :class="SERVICE_STATUSES[sv.key].badge">{{ SERVICE_STATUSES[sv.key].label }}</span>
        <span v-if="sv.dryRun && sv.apps.length" class="badge bg-ink-100 text-ink-600">Mode uji</span>
      </span>
      <div class="flex flex-wrap gap-2">
        <button type="button" class="btn-action" title="Muat ulang status" :disabled="loading === 'pending'" @click="refresh()"><ArrowPathIcon class="w-4 h-4" :class="loading === 'pending' ? 'animate-spin' : ''" /></button>
        <template v-if="isAdmin">
          <button v-if="sv.apps.length" type="button" class="btn-secondary" @click="openConfig"><Cog6ToothIcon class="w-4 h-4" />Atur blokir</button>
          <button type="button" class="btn-secondary" :disabled="busy" @click="openPicker"><LinkIcon class="w-4 h-4" />Hubungkan aplikasi</button>
        </template>
      </div>
    </div>

    <p v-if="!sv.apps.length" class="p-4 text-sm text-ink-500">Belum ada aplikasi terhubung. Hubungkan aplikasi klien di Coolify agar bisa ditangguhkan otomatis saat tagihan melewati tenggat.</p>

    <div v-else class="p-4 space-y-4">
      <div v-if="sv.key === 'suspended' || sv.key === 'warning' || sv.key === 'exempt'" class="rounded-lg border px-4 py-3 flex flex-wrap items-center justify-between gap-3 text-sm" :class="{ suspended: 'border-red-200 bg-red-50 text-red-800', warning: 'border-amber-200 bg-amber-50 text-amber-900', exempt: 'border-violet-200 bg-violet-50 text-violet-800' }[sv.key]">
        <div class="min-w-0 flex-1">
          <template v-if="sv.key === 'suspended'">
            <b>{{ sv.partial ? 'Sebagian aplikasi ditangguhkan' : 'Layanan ditangguhkan' }}</b> sejak {{ formatDate(sv.suspendedOn) }}{{ sv.suspendedBy === 'manual' ? ' (manual)' : '' }}.
            <template v-if="sv.suspendedBy === 'manual'">Buka lagi dengan tombol Aktifkan.</template>
            <template v-else-if="sv.autoResume">Aktif lagi otomatis setelah tagihan lewat tenggat dilunasi.</template>
            <template v-else>Aktif lagi otomatis dimatikan, buka secara manual.</template>
          </template>
          <template v-else-if="sv.key === 'warning'">
            <b>{{ sv.invoice.number }} telat {{ sv.lateDays }} hari.</b>
            <template v-if="sv.suspendOn">{{ sv.dryRun ? ' Mode uji aktif, jadi aplikasi tidak akan benar-benar ditangguhkan.' : ` Ditangguhkan otomatis ${formatDate(sv.suspendOn)}.` }}</template>
            <template v-if="sv.graceShown"> Pengunjung situs melihat halaman masa tenggang sekali sehari.</template>
          </template>
          <template v-else>Dikecualikan dari blokir sampai <b>{{ formatDate(sv.config.exemptUntil) }}</b>.</template>
        </div>
        <div v-if="sv.invoice && sv.lateDays" class="flex flex-wrap gap-2">
          <a v-if="waLink" :href="waLink" target="_blank" rel="noopener" class="btn-secondary"><ChatBubbleLeftRightIcon class="w-4 h-4" />Kirim WA ke klien</a>
          <NuxtLink to="/subscriptions?tab=tagihan" class="btn-secondary">Catat pembayaran</NuxtLink>
        </div>
      </div>

      <ol v-if="timeline.length" class="flex flex-wrap gap-x-6 gap-y-2 text-sm">
        <li v-for="t in timeline" :key="t.label" class="flex items-center gap-2">
          <span class="w-2 h-2 rounded-full shrink-0" :class="t.past ? 'bg-red-500' : 'bg-ink-300'" />
          <span class="text-ink-500">{{ t.label }}</span><span class="font-medium">{{ formatDate(t.date) }}</span>
        </li>
      </ol>

      <div class="overflow-x-auto">
        <table class="table-std">
          <thead><tr><th>Aplikasi di Coolify</th><th>Server</th><th>Domain</th><th>Status</th><th class="text-right">Aksi</th></tr></thead>
          <tbody>
            <tr v-for="a in sv.apps" :key="a.id">
              <td><div class="font-medium">{{ a.name }}</div><div class="text-xs text-ink-500 font-mono">{{ a.uuid }}</div></td>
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
                  <a v-if="a.domain" :href="a.domains?.[0] || `https://${a.domain}`" target="_blank" rel="noopener" class="btn-action" title="Buka aplikasi"><ArrowTopRightOnSquareIcon class="w-4 h-4" /></a>
                  <button v-if="isAdmin && !a.suspendedMode" type="button" class="btn-action-danger" title="Lepas dari langganan" :disabled="busy" @click="unlink(a)"><XMarkIcon class="w-4 h-4" /></button>
                </div>
              </td>
            </tr>
          </tbody>
        </table>
      </div>

      <div class="flex flex-wrap items-center justify-between gap-3">
        <p class="text-xs text-ink-500">
          <template v-if="sv.config.enabled">Peringatan H+{{ sv.config.warnDays }}, tangguhkan H+{{ sv.config.suspendDays }} · {{ BLOCK_MODES[sv.config.mode].label }}{{ sv.config.graceNotice ? ' · Halaman masa tenggang menyala' : '' }}</template>
          <template v-else>Blokir otomatis dimatikan untuk langganan ini</template>
        </p>
        <div v-if="isAdmin" class="flex flex-wrap gap-2">
          <button v-if="suspended" type="button" class="btn-primary" :disabled="busy" @click="resumeNow"><LockOpenIcon class="w-4 h-4" />{{ temporary ? `Aktifkan sementara (${TEMP_ACTIVE_DAYS} hari)` : 'Aktifkan' }}</button>
          <button v-if="running" type="button" class="btn-secondary text-red-700" :disabled="busy" @click="suspendNow"><LockClosedIcon class="w-4 h-4" />Tangguhkan sekarang</button>
        </div>
      </div>

      <div v-if="sv.logs.length" class="border-t border-ink-100 pt-3">
        <div class="text-xs font-semibold text-ink-500 uppercase tracking-wide mb-2">Log blokir</div>
        <ul class="space-y-2 text-sm max-h-64 overflow-y-auto">
          <li v-for="l in sv.logs" :key="l.id" class="flex flex-wrap items-baseline gap-x-2 gap-y-0.5">
            <span class="text-xs text-ink-500 font-mono whitespace-nowrap">{{ logTime(l.createdAt) }}</span>
            <span class="badge" :class="LOG[l.action]?.badge">{{ LOG[l.action]?.label || l.action }}</span>
            <span class="min-w-0 break-words">{{ l.detail }}</span>
            <span class="text-xs text-ink-400">oleh {{ l.actor }}<template v-if="l.appliedSeconds != null"> · diambil server dalam {{ l.appliedSeconds }} detik</template></span>
          </li>
        </ul>
      </div>
    </div>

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
