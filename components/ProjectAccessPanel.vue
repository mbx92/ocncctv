<script setup>
import { ArrowPathIcon, ArrowTopRightOnSquareIcon, ClockIcon, DocumentTextIcon, DocumentDuplicateIcon, ChevronRightIcon, EyeIcon, EyeSlashIcon, KeyIcon, LockClosedIcon, PencilSquareIcon, PlusIcon, TrashIcon } from '@heroicons/vue/24/outline'
import { accessIcon } from '~/utils/accessIcon.js'
import { accessPlace, handoverStatements, handoverStatusClass, handoverStatusLabel } from '~/utils/deviceAccess.js'

// Tab Akses di halaman proyek: daftar password perangkat dan serah terimanya.
const props = defineProps({
  project: { type: Object, required: true },
  customerName: { type: String, default: '' },
  data: { type: Object, default: null },
  refresh: { type: Function, required: true }
})
const route = useRoute()
const router = useRouter()
const isAdmin = computed(() => useState('authUser').value?.role === 'admin')
const today = todayStr()
const accesses = computed(() => props.data?.accesses || [])
const due = computed(() => accesses.value.filter((a) => a.handover))
const latest = computed(() => props.data?.latest)
const status = computed(() => props.data?.status || 'none')
const { busy: downloading, download } = useDownload()

// ----- Password terbuka -----
const now = ref(Date.now())
let timer = null
onMounted(() => { timer = setInterval(() => { now.value = Date.now() }, 1000) })
onUnmounted(() => clearInterval(timer))
const until = ref(props.data?.unlockedUntil || 0)
const unlocked = computed(() => until.value > now.value)
const minutesLeft = computed(() => Math.max(1, Math.ceil((until.value - now.value) / 60000)))
const shown = reactive({}) // id -> { password, hideAt }
const secondsLeft = (id) => Math.ceil((shown[id].hideAt - now.value) / 1000)
watch(now, () => { for (const id of Object.keys(shown)) if (!unlocked.value || shown[id].hideAt <= now.value) delete shown[id] })

const pending = shallowRef(null)
/** Jalankan setelah password akun dimasukkan; langsung bila masih terbuka. */
function withUnlock(fn) {
  if (unlocked.value) return fn()
  pending.value = fn
}
async function onUnlocked(value) {
  until.value = value
  now.value = Date.now()
  const fn = pending.value
  pending.value = null
  await fn?.()
  props.refresh()
}
async function lock() {
  until.value = 0
  for (const id of Object.keys(shown)) delete shown[id]
  await $fetch('/api/device-access/lock', { method: 'POST' }).catch(() => {})
}
function failed(e, fn) {
  // Izin bisa habis lebih dulu di server.
  if (e.statusCode === 423) { until.value = 0; pending.value = fn } else useToast().error(e.data?.statusMessage || 'Gagal. Coba lagi.')
}
const fetchPassword = (a) => $fetch(`/api/device-access/${a.id}/password`)
async function show(a) {
  if (shown[a.id]) { delete shown[a.id]; return }
  const run = async () => {
    try {
      const { password } = await fetchPassword(a)
      shown[a.id] = { password, hideAt: Date.now() + (props.data?.hideSeconds || 30) * 1000 }
      props.refresh()
    } catch (e) { failed(e, run) }
  }
  await withUnlock(run)
}
async function copy(a) {
  const run = async () => {
    try {
      const { password } = shown[a.id] || await fetchPassword(a)
      await navigator.clipboard.writeText(password).then(() => useToast().success('Password disalin'), () => useToast().error('Tidak bisa menyalin'))
      props.refresh()
    } catch (e) { failed(e, run) }
  }
  await withUnlock(run)
}
const old = ref(null) // { access, rows }
async function showOld(a) {
  const run = async () => {
    try { old.value = { access: a, rows: await $fetch(`/api/device-access/${a.id}/password?lama=1`) } } catch (e) { failed(e, run) }
  }
  await withUnlock(run)
}

// ----- Ubah daftar -----
const editing = ref(null) // {} tambah, atau baris akses
const saved = async () => { editing.value = null; for (const id of Object.keys(shown)) delete shown[id]; await props.refresh() }
async function remove(a) {
  if (!(await useConfirm().confirm(`Hapus akses ${a.name}? Password dan riwayat password lamanya ikut hilang. Bukti serah terima tetap ada.`))) return
  try {
    await $fetch(`/api/device-access/${a.id}`, { method: 'DELETE' })
    useToast().success('Akses dihapus')
    await props.refresh()
  } catch (e) { useToast().error(e.data?.statusMessage || 'Akses gagal dihapus') }
}
const openUrl = (a) => (/^https?:\/\//.test(a.address || '') ? a.address : a.address ? `http://${[a.address, /^\d+$/.test(a.port || '') ? a.port : ''].filter(Boolean).join(':')}` : '')
const actions = (a) => [
  { label: 'Ubah', icon: PencilSquareIcon, onClick: () => { editing.value = a } },
  a.address && !/\s/.test(a.address) && { label: 'Buka alamat', icon: ArrowTopRightOnSquareIcon, onClick: () => window.open(openUrl(a), '_blank', 'noopener') },
  a.oldPasswords > 0 && { label: 'Password lama', icon: ClockIcon, onClick: () => showOld(a) },
  isAdmin.value && { label: 'Hapus', icon: TrashIcon, danger: true, onClick: () => remove(a) }
]

// ----- Serah terima -----
const handing = ref(false)
const saving = ref(false)
const error = ref('')
const link = ref(null) // { token, code, handover }
const onsite = ref(null)
const received = ref(null)
const stateText = computed(() => {
  const reason = props.data?.reason
  if (reason === 'locked') return 'Kode salah 5 kali, jadi tautannya terkunci. Kirim tautan dan kode baru.'
  if (reason === 'expired') return 'Tautannya kedaluwarsa sebelum ditandatangani. Kirim yang baru.'
  if (reason === 'changed') return `Ada akses yang ditambah atau diubah setelah diterima ${latest.value.signerName}. Serahkan lagi supaya pelanggan memegang yang terbaru.`
  return props.project.status === 'done' ? 'Proyek sudah selesai, tapi aksesnya belum diserahkan. Kirim tautan, atau minta tanda tangan di tempat.' : 'Setelah pemasangan selesai, kirim tautan ke pelanggan atau minta tanda tangan di tempat.'
})
const dateTime = (v) => {
  const d = new Date(v)
  return `${shortDate(todayStr(d), today)}, ${String(d.getHours()).padStart(2, '0')}.${String(d.getMinutes()).padStart(2, '0')}`
}
function startHandover() {
  error.value = ''
  handing.value = true
}
async function createLink(form) {
  const run = async () => {
    saving.value = true
    error.value = ''
    try {
      link.value = await $fetch(`/api/products/${props.project.id}/access/handover`, { method: 'POST', body: form })
      handing.value = false
      await props.refresh()
    } catch (e) {
      if (e.statusCode === 423) failed(e, run)
      else error.value = e.data?.statusMessage || 'Tautan gagal dibuat. Coba lagi.'
    } finally { saving.value = false }
  }
  await withUnlock(run)
}
async function resend(handover) {
  const run = async () => {
    saving.value = true
    try {
      link.value = await $fetch(`/api/handovers/${handover.id}/link`, { method: 'POST' })
      received.value = null
      await props.refresh()
    } catch (e) { failed(e, run) } finally { saving.value = false }
  }
  await withUnlock(run)
}
function startOnsite(form) {
  error.value = ''
  handing.value = false
  onsite.value = { form, items: due.value.filter((a) => form.accessIds.includes(a.id)).map((a) => ({ ...a, accessId: a.id })), statements: handoverStatements(props.data.statements, form.keepCopy) }
}
async function signOnsite(signer) {
  saving.value = true
  error.value = ''
  try {
    const { handover } = await $fetch(`/api/products/${props.project.id}/access/handover`, { method: 'POST', body: { ...onsite.value.form, onsite: signer } })
    onsite.value = null
    received.value = handover
    await props.refresh()
  } catch (e) {
    error.value = e.data?.statusMessage || 'Tanda terima gagal disimpan. Coba lagi.'
  } finally { saving.value = false }
}
const allLogs = ref(false)
const logs = computed(() => (allLogs.value ? props.data?.logs : props.data?.logs?.slice(0, 4)) || [])

// Datang dari halaman Akses Perangkat dengan tujuan langsung.
onMounted(async () => {
  const wish = route.query.aksi
  if (!wish) return
  const { aksi: _aksi, ...query } = route.query
  await router.replace({ query })
  if (wish === 'serahkan' && due.value.length) startHandover()
  if (wish === 'kirim' && props.data?.open) resend(props.data.open)
})
</script>

<template>
  <div class="grid grid-cols-1 items-start gap-3 md:gap-4" :class="accesses.length || latest || data?.logs?.length ? 'lg:grid-cols-[minmax(0,1fr)_20rem]' : ''">
    <section class="panel order-2 min-w-0 p-4 md:p-6 lg:order-1">
      <div class="flex min-h-10 items-center justify-between gap-3">
        <h2 class="panel-title">Perangkat<span class="hidden sm:inline"> dan akses</span></h2>
        <div class="flex shrink-0 items-center gap-3">
          <span v-if="unlocked" class="text-xs text-ink-500"><span class="hidden sm:inline">Terbuka </span>{{ minutesLeft }} menit lagi</span>
          <button v-if="unlocked" type="button" class="btn-secondary" @click="lock"><LockClosedIcon />Kunci</button>
          <button v-if="accesses.length" type="button" class="btn-secondary" aria-label="Tambah akses" @click="editing = {}"><PlusIcon /><span :class="unlocked ? 'sr-only' : ''">Tambah akses</span></button>
        </div>
      </div>

      <ul v-if="accesses.length" class="mt-2 divide-y divide-ink-200">
        <li v-for="a in accesses" :key="a.id" class="flex flex-wrap items-center gap-x-4 gap-y-3 py-4">
          <div class="flex min-w-0 flex-1 basis-60 items-start gap-3">
            <span class="grid h-10 w-10 shrink-0 place-items-center rounded-panel bg-ink-100 text-ink-600"><component :is="accessIcon(a.kind)" class="h-5 w-5" /></span>
            <div class="min-w-0">
              <p class="flex flex-wrap items-center gap-x-2 gap-y-1 text-sm font-semibold"><span class="break-words">{{ a.name }}</span><span v-if="!a.handover" class="badge bg-ink-100 text-ink-600">Khusus OCN</span><span v-if="a.hasPassword && a.passwordWeak" class="badge bg-amber-100 text-amber-700">Password bawaan</span></p>
              <p v-if="accessPlace(a)" class="text-xs text-ink-500 break-words">{{ accessPlace(a) }}</p>
              <p class="text-xs text-ink-500 break-words">{{ [a.location, a.serialNumber && `SN ${a.serialNumber}`, a.notes].filter(Boolean).join(', ') || (a.handover ? '' : 'Tidak diserahkan ke pelanggan') }}</p>
            </div>
          </div>
          <div class="flex w-full items-center justify-between gap-3 sm:w-auto">
            <div class="min-w-0 sm:w-32">
              <template v-if="shown[a.id]"><p class="break-all text-sm font-semibold">{{ shown[a.id].password }}</p><p class="text-xs text-amber-700">Tertutup dalam {{ secondsLeft(a.id) }} detik</p></template>
              <p v-else-if="a.hasPassword" class="text-sm text-ink-600" aria-label="Password tersembunyi">••••••••••</p>
              <p v-else class="text-xs text-ink-500">{{ a.passwordClearedAt ? 'Tidak disimpan OCN' : 'Password belum diisi' }}</p>
            </div>
            <div class="flex shrink-0 items-center gap-2">
              <template v-if="a.hasPassword">
                <button type="button" class="btn-secondary" :aria-label="`${shown[a.id] ? 'Tutup' : 'Lihat'} password ${a.name}`" @click="show(a)"><component :is="shown[a.id] ? EyeSlashIcon : EyeIcon" />{{ shown[a.id] ? 'Tutup' : 'Lihat' }}</button>
                <button type="button" class="btn-secondary !px-2.5" :aria-label="`Salin password ${a.name}`" title="Salin password" @click="copy(a)"><DocumentDuplicateIcon /></button>
              </template>
              <RowMenu :items="actions(a)" :label="`Aksi untuk ${a.name}`" />
            </div>
          </div>
        </li>
      </ul>
      <EmptyState v-else :icon="KeyIcon" title="Belum ada akses" text="Catat NVR, kamera, WiFi, dan akun aplikasi yang dipasang di sini." action="Tambah akses" @action="editing = {}" />
    </section>

    <div class="contents lg:order-2 lg:block lg:min-w-0 lg:space-y-4">
      <section v-if="due.length || latest" class="panel order-1 p-4 md:p-6">
        <div class="flex items-center gap-2"><h2 class="panel-title">Serah terima</h2><span class="badge" :class="handoverStatusClass[status]">{{ handoverStatusLabel[status] }}</span></div>
        <template v-if="status === 'accepted' && latest">
          <dl class="mt-3 space-y-2.5 text-sm">
            <div v-for="[k, v] in [['Penerima', latest.signerName], ['Jabatan', latest.recipientRole], ['Tanggal', dateTime(latest.signedAt)], ['Isi', `${latest.itemCount} akses${accesses.length > due.length ? `, ${accesses.length - due.length} khusus OCN` : ''}`], ['Diminta ulang', latest.resendCount ? `${latest.resendCount} kali` : '']].filter((r) => r[1])" :key="k" class="flex justify-between gap-3"><dt class="shrink-0 text-ink-600">{{ k }}</dt><dd class="text-right break-words min-w-0">{{ v }}</dd></div>
          </dl>
          <p v-if="!latest.canResend" class="mt-3 text-xs text-ink-500">OCN tidak menyimpan password ini, jadi tidak bisa dikirim ulang.</p>
          <div class="mt-4 grid gap-2" :class="latest.canResend ? 'grid-cols-2' : ''">
            <button v-if="latest.canResend" type="button" class="btn-primary" :disabled="saving" @click="resend(latest)"><ArrowPathIcon />{{ latest.sentAt ? 'Kirim ulang' : 'Kirim tautan' }}</button>
            <button type="button" class="btn-secondary" :disabled="downloading" @click="download(`/api/handovers/${latest.id}/pdf`, `${latest.number}.pdf`)"><DocumentTextIcon />Bukti PDF</button>
          </div>
        </template>
        <template v-else-if="status === 'waiting'">
          <p class="mt-2 text-sm text-ink-600">Tautan untuk {{ data.open.recipientName }}{{ data.open.phoneMasked ? `, ${data.open.phoneMasked}` : '' }} dibuat {{ dateTime(data.open.sentAt) }}. Berlaku sampai {{ dateTime(data.open.linkExpiresAt) }}.</p>
          <div class="mt-4 space-y-2">
            <button type="button" class="btn-primary w-full" :disabled="saving" @click="resend(data.open)"><ArrowPathIcon />Kirim ulang</button>
            <button type="button" class="btn-secondary w-full" @click="startHandover">Ganti penerima atau isi</button>
          </div>
        </template>
        <template v-else>
          <p class="mt-2 text-sm text-ink-600">{{ stateText }}</p>
          <div class="mt-4 space-y-2">
            <button type="button" class="btn-primary w-full" @click="startHandover"><ChevronRightIcon />Serahkan ke pelanggan</button>
            <button v-if="latest" type="button" class="btn-secondary w-full" :disabled="downloading" @click="download(`/api/handovers/${latest.id}/pdf`, `${latest.number}.pdf`)"><DocumentTextIcon />Bukti sebelumnya</button>
          </div>
        </template>
      </section>

      <section v-if="data?.logs?.length" class="panel order-3 p-4 md:p-6">
        <div class="flex items-center justify-between gap-3"><h2 class="panel-title">Riwayat</h2><button v-if="data.logs.length > 4" type="button" class="link-action" @click="allLogs = !allLogs">{{ allLogs ? 'Ringkas' : 'Semua' }}</button></div>
        <ul class="mt-3 max-h-96 space-y-3 overflow-y-auto"><li v-for="l in logs" :key="l.id"><p class="text-sm break-words">{{ l.summary }}</p><p class="text-xs text-ink-500">{{ dateTime(l.createdAt) }}, {{ l.actor }}</p></li></ul>
      </section>
    </div>

    <AccessFormModal v-if="editing" :project-id="project.id" :access="editing.id ? editing : null" @close="editing = null" @saved="saved" />
    <HandoverFormModal v-if="handing" :accesses="accesses" :subtitle="[project.name, customerName].filter(Boolean).join(', ')" :last="data.open || latest" :saving="saving" :error="error" @close="handing = false" @link="createLink" @onsite="startOnsite" />
    <HandoverLinkModal v-if="link" v-bind="link" :project-name="project.name" @close="link = null" />
    <AppModal v-if="received" title="Akses sudah diterima" :subtitle="`${received.signerName}, ${dateTime(received.signedAt)}`" @close="received = null">
      <p class="text-sm text-ink-600">Bukti serah terima tersimpan di proyek. Kirim juga passwordnya ke pelanggan lewat tautan dan kode?<template v-if="!received.keepCopy"> OCN tidak menyimpan salinan, jadi ini hanya bisa dilakukan dalam 24 jam.</template></p>
      <div class="mt-4 flex justify-end gap-2"><button type="button" class="btn-secondary" @click="received = null">Nanti saja</button><button type="button" class="btn-primary" :disabled="saving" @click="resend(received)"><ChevronRightIcon />Buat tautan</button></div>
    </AppModal>
    <AppModal v-if="old" title="Password lama" :subtitle="old.access.name" @close="old = null">
      <ul class="divide-y divide-ink-200"><li v-for="r in old.rows" :key="r.id" class="py-3 first:pt-0"><p class="break-all text-sm font-semibold">{{ r.password || 'Tidak bisa dibuka' }}</p><p class="text-xs text-ink-500">{{ r.username ? `user ${r.username}, ` : '' }}diganti {{ dateTime(r.replacedAt) }} oleh {{ r.replacedBy }}</p></li></ul>
    </AppModal>
    <AccessUnlockModal v-if="pending" :project-id="project.id" @close="pending = null" @unlocked="onUnlocked" />

    <Teleport to="body">
      <div v-if="onsite" class="fixed inset-0 z-[95] overflow-y-auto overscroll-contain bg-canvas pt-safe" role="dialog" aria-modal="true" aria-label="Serah terima akses">
        <div class="mx-auto max-w-xl space-y-3 px-4 py-5 pb-10 sm:space-y-4">
          <button type="button" class="link-action" @click="onsite = null">‹ Batal</button>
          <div><h1 class="page-title">Serah terima akses</h1><p class="text-sm text-ink-500">{{ [customerName || project.name, `${onsite.items.length} akses`].join(', ') }}</p></div>
          <p class="note-box bg-accent-100 text-accent-700">Berikan perangkat ini ke pelanggan untuk dibaca dan ditandatangani.</p>
          <HandoverSign :items="onsite.items" :statements="onsite.statements" :name="onsite.form.recipientName" :saving="saving" :error="error" @sign="signOnsite" />
        </div>
      </div>
    </Teleport>
  </div>
</template>
