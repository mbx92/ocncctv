<script setup>
import {
  TrashIcon, ArrowTrendingUpIcon, ShareIcon, ArrowTopRightOnSquareIcon, XMarkIcon, EllipsisHorizontalIcon, ChatBubbleLeftRightIcon
} from '@heroicons/vue/24/outline'
import { SUBSCRIPTION_STATUSES, NOTICE_MIN_DAYS, INVOICE_LEAD_DAYS, CYCLE_OPTIONS, addDays, cycleLabel, diffDays } from '~/utils/subscriptions.js'
import { SERVICE_STATUSES, waNumber } from '~/utils/serviceBlock.js'

const route = useRoute()
const id = computed(() => route.params.id)
const { data: sub, refresh, error } = await useFetch(() => `/api/subscriptions/${id.value}`)
if (error.value) throw createError({ statusCode: error.value.statusCode || 404, statusMessage: 'Langganan tidak ditemukan', fatal: true })

useHead({ title: () => sub.value?.name || 'Langganan' })

const isAdmin = computed(() => useState('authUser').value?.role === 'admin')
// Status blokir langsung tampil dari database; kondisi di Coolify/Traefik menyusul setelah halaman terbuka.
const api = useRequestFetch()
const live = ref(false)
const { data: sv, refresh: refreshService, status: serviceStatus } = await useAsyncData(`sub-service-${id.value}`, () => api(`/api/subscriptions/${id.value}/service`, { query: live.value ? { live: 1 } : {} }))
const today = computed(() => sv.value?.today || todayStr())
const hasService = computed(() => !!sv.value && (sv.value.configured || sv.value.apps.length > 0))
const refreshAll = () => Promise.all([refresh(), refreshService()])
const per = computed(() => cycleLabel(sub.value?.cycle))
const scheduled = computed(() => (sub.value?.rateChanges || []).find((c) => c.status === 'scheduled') || null)
const margin = computed(() => (sub.value ? sub.value.amount - sub.value.cost : 0))
const { busy: shareBusy, share } = useSystemShare()
const saving = ref(false)

async function put(body, done) {
  saving.value = true
  try {
    await $fetch(`/api/subscriptions/${id.value}`, { method: 'PUT', body })
    await refreshAll()
    if (done) useToast().success(done)
    return true
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyimpan')
    return false
  } finally {
    saving.value = false
  }
}

async function setStatus(status, message, done) {
  const opts = {
    paused: { title: 'Jeda langganan', confirmText: 'Ya, jeda', variant: 'warning' },
    active: { title: 'Lanjutkan langganan', confirmText: 'Ya, lanjutkan', variant: 'primary' },
    ended: { title: 'Akhiri langganan', confirmText: 'Ya, akhiri', variant: 'warning' }
  }[status]
  if (!(await useConfirm().confirm(message, opts))) return
  await put(status === 'ended' ? { status, endDate: today.value } : { status }, done)
}

async function remove() {
  if (!(await useConfirm().confirm(`Hapus langganan "${sub.value.name}"?`))) return
  try {
    await $fetch(`/api/subscriptions/${id.value}`, { method: 'DELETE' })
    await navigateTo('/subscriptions')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus')
  }
}

// ---------- Ubah info ----------
const editing = ref(null)
function openEdit() {
  const s = sub.value
  editing.value = {
    name: s.name,
    customerName: s.customerName,
    customerContact: s.customerContact || '',
    notes: s.notes || '',
    endDate: s.endDate || '',
    ...(s.periodsBilled === 0
      ? { cycle: s.cycle, anchorDate: s.anchorDate, items: s.items.map(({ name, description, amount, costAmount }) => ({ name, description, amount, costAmount })) }
      : {})
  }
}
async function saveEdit() {
  if (await put(editing.value, 'Langganan disimpan')) editing.value = null
}

// ---------- Ubah tarif ----------
const rateForm = ref(null)
function openRate() {
  const s = sub.value
  rateForm.value = {
    noticeDate: today.value,
    effectiveFrom: s.rateChangeOptions[0] || '',
    reason: '',
    items: s.items.map(({ name, description, amount, costAmount }) => ({ name, description, amount, costAmount }))
  }
}
const newTotal = computed(() => (rateForm.value?.items || []).reduce((s, it) => s + (Number(it.amount) || 0), 0))
async function saveRate() {
  saving.value = true
  try {
    await $fetch(`/api/subscriptions/${id.value}/rate-changes`, { method: 'POST', body: rateForm.value })
    rateForm.value = null
    await refresh()
    useToast().success('Perubahan tarif dijadwalkan. Kirim surat pemberitahuan ke klien.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyimpan')
  } finally {
    saving.value = false
  }
}
async function cancelRate(ch) {
  if (!(await useConfirm().confirm('Batalkan perubahan tarif terjadwal ini?', { title: 'Batalkan perubahan tarif', confirmText: 'Ya, batalkan', variant: 'warning' }))) return
  try {
    await $fetch(`/api/subscription-rate-changes/${ch.id}`, { method: 'DELETE' })
    await refresh()
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal membatalkan')
  }
}
function shareNotice(ch, mode) {
  return share(`/api/subscription-rate-changes/${ch.id}/share`, { mode, title: `Pemberitahuan perubahan tarif ${sub.value.name}` })
}
// inv: { id, number }
function shareInvoice(inv, mode, kind = 'invoice') {
  return share(`/api/subscription-invoices/${inv.id}/share`, { mode, body: { kind }, title: `${kind === 'receipt' ? 'Kwitansi' : 'Invoice'} ${inv.number}` })
}

const billing = ref(false)
async function billNow() {
  billing.value = true
  try {
    const r = await $fetch('/api/subscriptions/bill-now', { method: 'POST', body: { subscriptionIds: [Number(id.value)] } })
    useToast().success(r.lines ? `Tagihan disiapkan${r.created.length ? `: ${r.created.join(', ')}` : ' (digabung ke invoice klien)'}` : 'Belum ada periode yang masuk H-7.')
    await refreshAll()
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal membuat tagihan')
  } finally {
    billing.value = false
  }
}

const RATE_STATUS = {
  scheduled: { label: 'Terjadwal', badge: 'bg-amber-50 text-amber-700' },
  applied: { label: 'Berlaku', badge: 'bg-emerald-50 text-emerald-700' },
  initial: { label: 'Awal', badge: 'bg-ink-100 text-ink-600' },
  cancelled: { label: 'Dibatalkan', badge: 'bg-ink-100 text-ink-500' }
}

// ---------- Tab ----------
const tabs = computed(() => [
  { id: 'ringkasan', label: 'Ringkasan' },
  { id: 'invoice', label: 'Invoice', count: sub.value.periods.length },
  { id: 'tarif', label: 'Riwayat tarif', count: rateHistory.value.length },
  { id: 'biaya', label: 'Biaya' },
  ...(hasService.value ? [{ id: 'server', label: 'Server & blokir' }] : []),
  { id: 'catatan', label: 'Catatan' }
])
const tab = computed({
  get: () => (tabs.value.some((t) => t.id === route.query.tab) ? route.query.tab : 'ringkasan'),
  set: (v) => navigateTo({ query: { ...route.query, tab: v === 'ringkasan' ? undefined : v } }, { replace: true })
})
// Di layar sempit, tab yang aktif digulir supaya terlihat.
const tabBar = ref(null)
function showActiveTab() {
  const el = tabBar.value?.querySelector('[aria-current]')
  if (el) tabBar.value.scrollLeft = el.offsetLeft - tabBar.value.offsetLeft - (tabBar.value.clientWidth - el.offsetWidth) / 2
}
onMounted(() => {
  showActiveTab()
  watch(tab, showActiveTab, { flush: 'post' })
  // Notifikasi lama memakai #server.
  if (route.hash === '#server') tab.value = 'server'
  live.value = true
  if (sv.value?.apps.length) refreshService()
})

// ---------- Tagihan ----------
const unpaid = computed(() => sub.value.periods.filter((p) => p.invoiceStatus === 'unpaid'))
const receivable = computed(() => unpaid.value.reduce((s, p) => s + p.amount, 0))
const unpaidCount = computed(() => new Set(unpaid.value.map((p) => p.invoiceId)).size)
// Invoice terlama yang belum lunas: yang ditagih, dibayar, dan dihitung telatnya.
const openInvoice = computed(() => {
  const p = [...unpaid.value].sort((a, b) => a.dueDate.localeCompare(b.dueDate) || a.invoiceId - b.invoiceId)[0]
  return p ? invoiceOf(p) : null
})
const lateDays = computed(() => (openInvoice.value ? Math.max(diffDays(openInvoice.value.dueDate, today.value), 0) : 0))
const receivableNote = computed(() => {
  if (!unpaidCount.value) return 'tidak ada tagihan terbuka'
  return lateDays.value ? `${unpaidCount.value} invoice · telat ${lateDays.value} hari` : `${unpaidCount.value} invoice belum jatuh tempo`
})
function invoiceOf(p) {
  return { id: p.invoiceId, number: p.invoiceNumber, total: p.invoiceTotal, dueDate: p.dueDate, customerName: sub.value.customerName }
}

const suspended = computed(() => (sv.value?.apps || []).some((a) => a.suspendedMode))
const remindUrl = computed(() => {
  const inv = openInvoice.value
  const phone = waNumber(sub.value.customerContact)
  if (!phone || !inv) return null
  let next = 'Mohon segera diselesaikan.'
  if (suspended.value) next = 'Layanan sementara ditangguhkan dan akan aktif kembali setelah pembayaran kami terima.'
  else if (sv.value?.apps.length && sv.value.suspendOn && !sv.value.dryRun) next = `Bila belum dibayar, layanan akan ditangguhkan sementara pada ${formatDate(sv.value.suspendOn)}.`
  const when = lateDays.value ? 'sudah melewati jatuh tempo' : 'jatuh tempo pada'
  const text = `Halo ${sub.value.customerName}, invoice ${inv.number} sebesar ${formatIDR(inv.total)} untuk ${sub.value.name} ${when} ${formatDate(inv.dueDate)}. ${next} Terima kasih.`
  return `https://wa.me/${phone}?text=${encodeURIComponent(text)}`
})

const paying = ref(null)
const timers = []
onBeforeUnmount(() => timers.forEach(clearTimeout))
async function onPaid() {
  paying.value = null
  await refreshAll()
  // Layanan yang ditangguhkan dibuka di latar belakang, jadi cek lagi sebentar.
  if (suspended.value) timers.push(...[1500, 5000].map((ms) => setTimeout(refreshAll, ms)))
}

// ---------- Tampilan ----------
const metaLine = computed(() => {
  const s = sub.value
  const yearly = s.cycle === 'yearly'
  return [
    s.project?.handoverAt ? `Serah terima ${formatDate(s.project.handoverAt)}` : `Mulai ${formatDate(s.anchorDate)}`,
    `${yearly ? 'Tahunan' : 'Bulanan'}, dibayar di muka`,
    `Jatuh tempo setiap ${yearly ? formatDate(s.anchorDate).replace(/ \d{4}$/, '') : `tanggal ${Number(s.anchorDate.slice(8, 10))}`}`
  ]
})
const cards = computed(() => {
  const s = sub.value
  const rate = { label: 'Tarif saat ini', value: formatIDR(s.amount), note: `per ${per.value} · ${s.items.length} item` }
  const debt = { label: 'Piutang', value: formatIDR(receivable.value), note: receivableNote.value, bad: lateDays.value > 0 }
  if (tab.value === 'server' && sv.value) {
    const v = sv.value
    const routed = v.apps.filter((a) => a.suspendedMode === 'traefik').reduce((n, a) => n + (a.domains?.length || 1), 0)
    const domains = v.apps.reduce((n, a) => n + (a.domains?.length || (a.domain ? 1 : 0)), 0)
    return [rate, debt,
      { label: 'Status layanan', value: SERVICE_STATUSES[v.key].label, note: v.key === 'suspended' ? `sejak ${formatDate(v.suspendedOn)} · ${v.suspendedBy === 'manual' ? 'manual' : 'otomatis'}` : v.key === 'exempt' ? `sampai ${formatDate(v.config.exemptUntil)}` : v.dryRun && v.apps.length ? 'mode uji menyala' : v.config.enabled ? `blokir otomatis H+${v.config.suspendDays}` : 'blokir otomatis mati', bad: v.key === 'suspended' },
      { label: 'Aplikasi Coolify', value: `${v.apps.length} aplikasi`, note: routed ? `${routed} domain dibelokkan, app jalan` : `${domains} domain` }
    ]
  }
  return [rate,
    { label: 'Jatuh tempo berikutnya', value: s.nextDueDate ? formatDate(s.nextDueDate) : '—', note: s.nextDueDate ? `invoice terbit ${formatDate(addDays(s.nextDueDate, -INVOICE_LEAD_DAYS))}` : 'tidak ada tagihan baru' },
    debt,
    { label: `Margin per ${per.value}`, value: formatIDR(margin.value), note: s.amount ? `${Math.round((margin.value / s.amount) * 100)}% · biaya ${formatIDR(s.cost)}` : `biaya ${formatIDR(s.cost)}` }
  ]
})
// Riwayat tarif ditutup tarif awal, yaitu tarif sebelum perubahan pertama yang berlaku.
const rateHistory = computed(() => {
  const list = sub.value.rateChanges
  const first = [...list].reverse().find((c) => c.status !== 'cancelled')
  return [...list, { id: 'awal', status: 'initial', effectiveFrom: sub.value.anchorDate, newAmount: first ? first.oldAmount : sub.value.amount, reason: null }]
})
// Tarif per item setelah perubahan terjadwal; item dicocokkan dari namanya.
const nextItems = computed(() => {
  if (!scheduled.value) return null
  const pool = [...scheduled.value.newItems]
  const rows = sub.value.items.map((it) => {
    const i = pool.findIndex((n) => n.name === it.name)
    return { id: it.id, amount: i < 0 ? null : pool.splice(i, 1)[0].amount }
  })
  return { byId: new Map(rows.map((x) => [x.id, x.amount])), added: pool }
})
const noticeDeadline = computed(() => (scheduled.value ? addDays(scheduled.value.effectiveFrom, -NOTICE_MIN_DAYS) : null))

const notesDraft = ref(sub.value.notes || '')
watch(() => sub.value?.notes, (v) => { notesDraft.value = v || '' })

const { open: moreOpen, trigger: moreTrigger, panel: morePanel, panelStyle: morePanelStyle, toggle: toggleMore, close: closeMore } = useAnchoredPanel()
function moreAction(fn) {
  closeMore()
  fn()
}
</script>

<template>
  <div v-if="sub" class="space-y-4">
    <nav class="text-xs text-ink-500 flex items-center gap-1.5 min-w-0">
      <NuxtLink to="/subscriptions" class="hover:text-ink-800">Langganan</NuxtLink>
      <span>/</span>
      <span class="truncate text-ink-700">{{ sub.customerName }}</span>
    </nav>

    <div class="flex flex-col lg:flex-row lg:items-start lg:justify-between gap-3">
      <div class="min-w-0 flex-1">
        <div class="flex items-center gap-2 flex-wrap">
          <h1 class="text-xl sm:text-2xl font-bold">{{ sub.customerName }} — {{ sub.name }}</h1>
          <span v-if="sub.status !== 'active'" class="badge" :class="SUBSCRIPTION_STATUSES[sub.status]?.badge">{{ SUBSCRIPTION_STATUSES[sub.status]?.label }}</span>
          <span v-if="['suspended', 'exempt'].includes(sv?.key)" class="badge" :class="SERVICE_STATUSES[sv.key].badge">{{ SERVICE_STATUSES[sv.key].label }}</span>
          <span v-if="lateDays" class="badge bg-amber-50 text-amber-700">Terlambat {{ lateDays }} hr</span>
          <span v-else-if="sub.status === 'active' && !suspended && sv?.key !== 'exempt'" class="badge bg-emerald-50 text-emerald-700">Aktif</span>
        </div>
        <p class="text-sm text-ink-500 mt-0.5"><template v-for="(m, i) in metaLine" :key="i"><span v-if="i" class="mx-1.5 text-ink-300">·</span>{{ m }}</template></p>
      </div>
      <div class="flex gap-2 flex-wrap lg:shrink-0">
        <div ref="moreTrigger" class="relative">
          <button type="button" class="btn-secondary !px-2.5" aria-label="Lainnya" :aria-expanded="moreOpen" @click.stop="toggleMore"><EllipsisHorizontalIcon class="w-4 h-4" /></button>
          <Teleport to="body">
            <div v-if="moreOpen" ref="morePanel" class="panel p-1 shadow-lg" :style="morePanelStyle" @click.stop>
              <button type="button" class="w-full text-left px-3 py-2 text-sm rounded hover:bg-ink-50" @click="moreAction(openEdit)">Ubah langganan</button>
              <button v-if="sub.status === 'active'" type="button" class="w-full text-left px-3 py-2 text-sm rounded hover:bg-ink-50" :disabled="billing" @click="moreAction(billNow)">Tagih sekarang</button>
              <button v-if="sub.status === 'active'" type="button" class="w-full text-left px-3 py-2 text-sm rounded hover:bg-ink-50" @click="moreAction(() => setStatus('paused', 'Jeda langganan? Tagihan baru tidak dibuat selama dijeda.', 'Langganan dijeda'))">Jeda langganan</button>
              <button v-if="sub.status === 'paused'" type="button" class="w-full text-left px-3 py-2 text-sm rounded hover:bg-ink-50" @click="moreAction(() => setStatus('active', 'Lanjutkan langganan? Periode yang terlewat selama jeda akan ikut ditagih.', 'Langganan aktif lagi'))">Lanjutkan langganan</button>
              <button v-if="sub.status !== 'ended'" type="button" class="w-full text-left px-3 py-2 text-sm rounded hover:bg-ink-50" @click="moreAction(() => setStatus('ended', 'Akhiri langganan mulai hari ini?', 'Langganan diakhiri'))">Hentikan langganan</button>
              <button v-if="isAdmin && sub.periodsBilled === 0" type="button" class="w-full text-left px-3 py-2 text-sm rounded text-red-600 hover:bg-red-50 inline-flex items-center gap-2" @click="moreAction(remove)"><TrashIcon class="w-4 h-4" />Hapus langganan</button>
            </div>
          </Teleport>
        </div>
        <button v-if="sub.status !== 'ended'" type="button" class="btn-secondary" @click="openRate"><ArrowTrendingUpIcon class="w-4 h-4" />Ubah tarif</button>
        <template v-if="openInvoice">
          <a v-if="remindUrl" :href="remindUrl" target="_blank" rel="noopener" class="btn-primary"><ChatBubbleLeftRightIcon class="w-4 h-4" />Kirim pengingat</a>
          <button v-else type="button" class="btn-primary" title="Kontak klien belum berisi nomor WhatsApp, jadi yang dibagikan tautan invoicenya" :disabled="shareBusy" @click="shareInvoice(openInvoice, 'share')"><ShareIcon class="w-4 h-4" />Bagikan invoice</button>
        </template>
      </div>
    </div>

    <div class="grid grid-cols-2 xl:grid-cols-4 gap-3 sm:gap-4">
      <div v-for="c in cards" :key="c.label" class="panel p-3 sm:p-4 min-w-0">
        <div class="text-xs font-medium text-ink-500">{{ c.label }}</div>
        <div class="text-base sm:text-2xl font-bold font-mono tabular-nums mt-1 break-words" :class="c.bad ? 'text-red-700' : ''">{{ c.value }}</div>
        <div class="text-xs text-ink-500 mt-1">{{ c.note }}</div>
      </div>
    </div>

    <div ref="tabBar" class="flex gap-1 overflow-x-auto border-b border-ink-200">
      <button
        v-for="t in tabs"
        :key="t.id"
        type="button"
        class="px-3 py-2 text-sm whitespace-nowrap border-b-2 -mb-px"
        :class="tab === t.id ? 'border-accent-600 text-accent-700 font-semibold' : 'border-transparent text-ink-500 hover:text-ink-800'"
        :aria-current="tab === t.id ? 'page' : undefined"
        @click="tab = t.id"
      >
        {{ t.label }}<template v-if="t.count"> ({{ t.count }})</template>
      </button>
    </div>

    <!-- Ringkasan -->
    <div v-if="tab === 'ringkasan'" class="grid gap-5 xl:grid-cols-[minmax(0,1fr)_22.5rem] items-start">
      <div class="space-y-5 min-w-0">
        <div class="panel">
          <div class="panel-header"><span class="panel-title">Item langganan</span></div>
          <div class="overflow-x-auto">
            <table class="table-std">
              <thead><tr><th>Item</th><th class="text-right">Tarif</th><th>Tarif berikutnya</th></tr></thead>
              <tbody>
                <tr v-for="it in sub.items" :key="it.id">
                  <td><div class="font-medium">{{ it.name }}</div><div v-if="it.description" class="text-xs text-ink-500">{{ it.description }}</div></td>
                  <td class="num">{{ formatIDR(it.amount) }}</td>
                  <td class="text-sm">
                    <span v-if="!nextItems || nextItems.byId.get(it.id) === it.amount" class="text-ink-400">Tetap</span>
                    <span v-else-if="nextItems.byId.get(it.id) == null" class="text-ink-500">Dihapus</span>
                    <span v-else class="font-mono font-semibold text-accent-700">{{ formatIDR(nextItems.byId.get(it.id)) }}</span>
                  </td>
                </tr>
                <tr v-for="(it, i) in nextItems?.added || []" :key="`baru-${i}`">
                  <td><div class="font-medium">{{ it.name }}</div><div class="text-xs text-ink-500">item baru</div></td>
                  <td class="num text-ink-400">—</td>
                  <td class="text-sm font-mono font-semibold text-accent-700">{{ formatIDR(it.amount) }}</td>
                </tr>
                <tr class="bg-ink-50 font-semibold">
                  <td>Total per {{ per }}</td>
                  <td class="num">{{ formatIDR(sub.amount) }}</td>
                  <td class="text-sm">
                    <template v-if="scheduled"><span class="font-mono text-accent-700">{{ formatIDR(scheduled.newAmount) }}</span><div class="text-xs font-normal text-ink-500">mulai {{ formatDate(scheduled.effectiveFrom) }}</div></template>
                    <span v-else class="font-normal text-ink-400">Tetap</span>
                  </td>
                </tr>
              </tbody>
            </table>
          </div>
        </div>

        <SubscriptionPeriodTable
          title="Invoice terbaru" :periods="sub.periods.slice(0, 4)" :today="today" :busy="shareBusy" :anchor-date="sub.anchorDate"
          @open="(p) => shareInvoice(invoiceOf(p), 'open')" @share="(p) => shareInvoice(invoiceOf(p), 'share')"
          @receipt="(p) => shareInvoice(invoiceOf(p), 'open', 'receipt')" @pay="(p) => (paying = invoiceOf(p))"
        >
          <template v-if="sub.periods.length" #action><button type="button" class="text-xs font-semibold text-accent-700 hover:underline" @click="tab = 'invoice'">Lihat semua {{ sub.periods.length }}</button></template>
        </SubscriptionPeriodTable>

        <div class="panel px-4 py-3 text-sm text-ink-600 flex gap-3">
          <b class="text-xs text-teal-700 mt-0.5">Aturan</b>
          <p>Invoice dibuat H-{{ INVOICE_LEAD_DAYS }} memakai tarif yang berlaku di awal periode. Invoice yang sudah terbit tidak ikut berubah saat tarif diubah. Tanpa prorata: perubahan item dan tarif berlaku mulai periode berikutnya.</p>
        </div>
      </div>

      <aside class="space-y-5 min-w-0">
        <div v-if="scheduled" class="panel !border-accent-500">
          <div class="panel-header"><span class="panel-title">Perubahan terjadwal</span><span class="badge" :class="RATE_STATUS.scheduled.badge">{{ RATE_STATUS.scheduled.label }}</span></div>
          <div class="p-4 space-y-3">
            <dl class="space-y-2.5 text-sm">
              <div class="flex justify-between gap-3"><dt class="text-ink-500">Tarif</dt><dd class="font-mono text-right"><span class="text-ink-500">{{ formatIDR(scheduled.oldAmount) }} →</span> <b class="text-accent-700">{{ formatIDR(scheduled.newAmount) }}</b></dd></div>
              <div class="flex justify-between gap-3"><dt class="text-ink-500">Berlaku mulai</dt><dd>{{ formatDate(scheduled.effectiveFrom) }}</dd></div>
              <div v-if="scheduled.reason" class="flex justify-between gap-3"><dt class="text-ink-500">Alasan</dt><dd class="text-right">{{ scheduled.reason }}</dd></div>
            </dl>
            <div class="flex flex-wrap gap-2">
              <button type="button" class="btn-primary" :disabled="shareBusy" @click="shareNotice(scheduled, 'share')"><ShareIcon class="w-4 h-4" />Kirim pemberitahuan</button>
              <button type="button" class="btn-secondary" :disabled="shareBusy" @click="shareNotice(scheduled, 'open')">Lihat surat</button>
              <button type="button" class="btn-secondary" @click="cancelRate(scheduled)">Batalkan</button>
            </div>
            <p class="text-xs text-ink-500">Kirim paling lambat {{ formatDate(noticeDeadline) }} ({{ NOTICE_MIN_DAYS }} hari sebelum berlaku).</p>
          </div>
        </div>

        <div class="panel">
          <div class="panel-header"><span class="panel-title">Riwayat tarif</span></div>
          <ol class="p-4 space-y-3">
            <li v-for="c in rateHistory.slice(0, 4)" :key="c.id" class="flex gap-3">
              <span class="w-2.5 h-2.5 rounded-full shrink-0 mt-1.5" :class="c.status === 'scheduled' ? 'bg-accent-500' : 'bg-ink-400'" />
              <div class="min-w-0">
                <div class="flex items-center gap-2 text-sm font-medium">{{ formatDate(c.effectiveFrom) }}<span class="badge" :class="RATE_STATUS[c.status]?.badge">{{ RATE_STATUS[c.status]?.label }}</span></div>
                <div class="text-xs text-ink-500 mt-0.5"><template v-if="c.status !== 'initial'">{{ formatIDR(c.oldAmount) }} → </template>{{ formatIDR(c.newAmount) }} / {{ per }}</div>
              </div>
            </li>
          </ol>
        </div>

        <div class="panel">
          <div class="panel-header"><span class="panel-title">Info langganan</span></div>
          <dl class="p-4 space-y-2.5 text-sm">
            <div v-if="sub.project" class="flex justify-between gap-3"><dt class="text-ink-500">Proyek</dt><dd class="text-right"><NuxtLink :to="`/system-projects/${sub.project.id}`" class="text-accent-700 hover:underline">{{ sub.project.name }}</NuxtLink></dd></div>
            <div v-if="sub.project?.handoverAt" class="flex justify-between gap-3"><dt class="text-ink-500">Serah terima (BAST)</dt><dd>{{ formatDate(sub.project.handoverAt) }}</dd></div>
            <div class="flex justify-between gap-3"><dt class="text-ink-500">Siklus</dt><dd>{{ sub.cycle === 'yearly' ? 'Tahunan' : 'Bulanan' }}, di muka</dd></div>
            <div class="flex justify-between gap-3"><dt class="text-ink-500">Jatuh tempo pertama</dt><dd>{{ formatDate(sub.anchorDate) }}</dd></div>
            <div v-if="sub.endDate" class="flex justify-between gap-3"><dt class="text-ink-500">Berakhir</dt><dd>{{ formatDate(sub.endDate) }}</dd></div>
            <div class="flex justify-between gap-3"><dt class="text-ink-500">Invoice dibuat</dt><dd>H-{{ INVOICE_LEAD_DAYS }}</dd></div>
            <div v-if="sub.review" class="flex justify-between gap-3"><dt class="text-ink-500">Review tarif</dt><dd :class="sub.review.reviewDate <= today ? 'text-amber-700 font-medium' : ''">{{ formatDate(sub.review.reviewDate) }}</dd></div>
            <div class="flex justify-between gap-3"><dt class="text-ink-500">Kontak</dt><dd class="text-right">{{ sub.customerContact || '—' }}</dd></div>
          </dl>
        </div>
      </aside>
    </div>

    <SubscriptionPeriodTable
      v-else-if="tab === 'invoice'"
      title="Periode & invoice" :periods="sub.periods" :today="today" :busy="shareBusy" :anchor-date="sub.anchorDate"
      @open="(p) => shareInvoice(invoiceOf(p), 'open')" @share="(p) => shareInvoice(invoiceOf(p), 'share')"
      @receipt="(p) => shareInvoice(invoiceOf(p), 'open', 'receipt')" @pay="(p) => (paying = invoiceOf(p))"
    >
      <template #footer>Membatalkan invoice atau pembayaran dilakukan di <NuxtLink to="/subscriptions?tab=tagihan" class="text-accent-700 hover:underline">Langganan → Tagihan</NuxtLink>. Satu invoice bisa gabungan beberapa langganan klien yang sama.</template>
    </SubscriptionPeriodTable>

    <div v-else-if="tab === 'tarif'" class="panel">
      <div class="panel-header"><span class="panel-title">Riwayat tarif</span></div>
      <div class="overflow-x-auto">
        <table class="table-std">
          <thead>
            <tr><th>Berlaku mulai</th><th class="text-right">Lama</th><th class="text-right">Baru</th><th>Pemberitahuan</th><th>Status</th><th class="text-right">Aksi</th></tr>
          </thead>
          <tbody>
            <tr v-for="c in rateHistory" :key="c.id">
              <td class="text-sm">{{ formatDate(c.effectiveFrom) }}<div v-if="c.reason" class="text-xs text-ink-500">{{ c.reason }}</div></td>
              <td class="num">{{ c.status === 'initial' ? '—' : formatIDR(c.oldAmount) }}</td>
              <td class="num">{{ formatIDR(c.newAmount) }}</td>
              <td class="text-sm">{{ c.noticeDate ? formatDate(c.noticeDate) : '—' }}</td>
              <td><span class="badge" :class="RATE_STATUS[c.status]?.badge">{{ RATE_STATUS[c.status]?.label }}</span></td>
              <td>
                <div class="btn-actions justify-end">
                  <button v-if="['scheduled', 'applied'].includes(c.status)" type="button" class="btn-action" title="Surat pemberitahuan" :disabled="shareBusy" @click="shareNotice(c, 'open')"><ArrowTopRightOnSquareIcon class="w-4 h-4" /></button>
                  <button v-if="c.status === 'scheduled'" type="button" class="btn-action-danger" title="Batalkan" @click="cancelRate(c)"><XMarkIcon class="w-4 h-4" /></button>
                </div>
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>
    <div v-else-if="tab === 'biaya'" class="panel">
      <div class="panel-header"><span class="panel-title">Biaya & margin per {{ per }}</span></div>
      <div class="overflow-x-auto">
        <table class="table-std">
          <thead><tr><th>Item</th><th class="text-right">Tarif</th><th class="text-right">Biaya internal</th><th class="text-right">Margin</th></tr></thead>
          <tbody>
            <tr v-for="it in sub.items" :key="it.id">
              <td>{{ it.name }}</td><td class="num">{{ formatIDR(it.amount) }}</td><td class="num">{{ formatIDR(it.costAmount) }}</td>
              <td class="num" :class="it.amount < it.costAmount ? 'text-red-600' : ''">{{ formatIDR(it.amount - it.costAmount) }}</td>
            </tr>
            <tr class="bg-ink-50 font-semibold"><td>Total</td><td class="num">{{ formatIDR(sub.amount) }}</td><td class="num">{{ formatIDR(sub.cost) }}</td><td class="num" :class="margin < 0 ? 'text-red-600' : ''">{{ formatIDR(margin) }}</td></tr>
          </tbody>
        </table>
      </div>
      <p class="px-4 py-2 text-xs text-ink-500 border-t border-ink-100">Biaya internal hanya perkiraan untuk menghitung margin dan tidak tampil ke klien. Ubah lewat {{ sub.periodsBilled ? 'Ubah tarif' : 'Ubah langganan' }}.</p>
    </div>

    <ClientOnly v-else-if="tab === 'server'">
      <SubscriptionServicePanel
        :subscription="sub" :sv="sv" :loading="serviceStatus === 'pending'"
        @changed="refreshAll" @reload="refreshService" @pay="paying = openInvoice" @open-invoice="shareInvoice(openInvoice, 'open')"
      />
    </ClientOnly>

    <form v-else class="panel" @submit.prevent="put({ notes: notesDraft }, 'Catatan disimpan')">
      <div class="panel-header"><span class="panel-title">Catatan internal</span></div>
      <div class="p-4 space-y-3">
        <textarea v-model="notesDraft" class="input" rows="6" aria-label="Catatan internal" placeholder="mis. kesepakatan khusus, siapa yang dihubungi, jadwal bayar" />
        <div class="flex items-center justify-between gap-3">
          <p class="text-xs text-ink-500">Hanya terlihat di OCN, tidak tampil di dokumen klien.</p>
          <button type="submit" class="btn-primary" :disabled="saving || notesDraft === (sub.notes || '')">Simpan</button>
        </div>
      </div>
    </form>

    <SubscriptionPayModal v-if="paying" :invoice="paying" @close="paying = null" @paid="onPaid" />

    <AppModal v-if="rateForm" title="Ubah tarif" size="lg" @close="rateForm = null">
      <form class="space-y-3" @submit.prevent="saveRate">
        <p class="text-sm text-ink-600">
          Tarif baru berlaku mulai jatuh tempo periode yang belum ditagih. Invoice yang sudah terbit tidak berubah.
          Surat pemberitahuan minimal {{ NOTICE_MIN_DAYS }} hari sebelum tanggal berlaku.
        </p>
        <div class="grid grid-cols-2 gap-3">
          <div><label class="label">Tanggal pemberitahuan</label><DateInput v-model="rateForm.noticeDate" /></div>
          <div>
            <label class="label">Berlaku mulai</label>
            <AppSelect v-model="rateForm.effectiveFrom" :options="(sub.rateChangeOptions || []).map((d) => ({ value: d, label: formatDate(d) }))" placeholder="Pilih tanggal" required />
          </div>
        </div>
        <SubscriptionItemsEditor v-model="rateForm.items" :cycle-word="per" />
        <div class="text-sm">
          {{ formatIDR(sub.amount) }} → <b class="num">{{ formatIDR(newTotal) }}</b>
          <span :class="newTotal >= sub.amount ? 'text-emerald-700' : 'text-red-600'">({{ newTotal >= sub.amount ? '+' : '−' }}{{ formatIDR(Math.abs(newTotal - sub.amount)) }})</span>
        </div>
        <div><label class="label">Alasan (tampil di surat)</label><input v-model="rateForm.reason" class="input" placeholder="mis. Kenaikan biaya server & lisensi" /></div>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="rateForm = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving || !rateForm.effectiveFrom"><ArrowTrendingUpIcon class="w-4 h-4" />Jadwalkan</button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="editing" title="Ubah langganan" size="lg" @close="editing = null">
      <form class="space-y-3" @submit.prevent="saveEdit">
        <div class="grid grid-cols-1 sm:grid-cols-2 gap-3">
          <div class="sm:col-span-2"><label class="label">Nama layanan</label><input v-model="editing.name" class="input" required /></div>
          <div><label class="label">Klien</label><input v-model="editing.customerName" class="input" required /></div>
          <div><label class="label">Kontak</label><input v-model="editing.customerContact" class="input" /></div>
          <template v-if="editing.items">
            <div>
              <label class="label">Siklus</label>
              <AppSelect v-model="editing.cycle" :options="CYCLE_OPTIONS" />
            </div>
            <div><label class="label">Jatuh tempo pertama</label><DateInput v-model="editing.anchorDate" /></div>
          </template>
          <div><label class="label">Berakhir (opsional)</label><DateInput v-model="editing.endDate" /></div>
        </div>
        <SubscriptionItemsEditor v-if="editing.items" v-model="editing.items" :cycle-word="cycleLabel(editing.cycle)" />
        <p v-else class="text-xs text-ink-500">Item & tarif sudah pernah ditagih — gunakan <b>Ubah tarif</b> agar perubahan berlaku periode berikutnya dan tercatat di riwayat.</p>
        <div><label class="label">Catatan internal</label><textarea v-model="editing.notes" class="input" rows="2" /></div>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="editing = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving">Simpan</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
