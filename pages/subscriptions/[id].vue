<script setup>
import {
  ArrowTrendingUpIcon, ArrowTopRightOnSquareIcon, BellIcon, CalendarIcon, CheckIcon, PauseIcon, PencilSquareIcon, PlayIcon,
  ReceiptPercentIcon, ShareIcon, StopIcon, TrashIcon, XMarkIcon
} from '@heroicons/vue/24/outline'
import { shortDate } from '~/utils/dateText.js'
import { SUBSCRIPTION_STATUSES, NOTICE_MIN_DAYS, INVOICE_LEAD_DAYS, CYCLE_OPTIONS, addDays, cycleLabel, diffDays } from '~/utils/subscriptions.js'
import { waNumber } from '~/utils/serviceBlock.js'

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
    customerId: s.customerId ?? null,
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
    useToast().success(r.lines ? `Tagihan disiapkan${r.created.length ? `: ${r.created.join(', ')}` : ' (digabung ke invoice klien)'}` : 'Belum ada periode yang jatuh tempo dalam 7 hari.')
    await refreshAll()
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal membuat tagihan')
  } finally {
    billing.value = false
  }
}

const RATE_STATUS = {
  scheduled: { label: 'Terjadwal', badge: 'bg-accent-100 text-accent-700' },
  applied: { label: 'Berlaku', badge: 'bg-emerald-100 text-emerald-700' },
  ended: { label: 'Berakhir', badge: 'bg-ink-100 text-ink-600' },
  cancelled: { label: 'Dibatalkan', badge: 'bg-ink-100 text-ink-600' }
}

// ---------- Tab ----------
const tabs = computed(() => [
  { id: 'ringkasan', label: 'Ringkasan' },
  { id: 'invoice', label: 'Invoice', count: sub.value.periods.length },
  { id: 'tarif', label: 'Riwayat tarif' },
  { id: 'biaya', label: 'Biaya' },
  ...(hasService.value ? [{ id: 'server', label: 'Server dan blokir' }] : []),
  { id: 'catatan', label: 'Catatan' }
])
const tab = computed({
  get: () => (tabs.value.some((t) => t.id === route.query.tab) ? route.query.tab : 'ringkasan'),
  set: (v) => navigateTo({ query: { ...route.query, tab: v === 'ringkasan' ? undefined : v } }, { replace: true })
})
// Di layar sempit, tab yang aktif digulir supaya terlihat.
const tabBar = ref(null)
function showActiveTab() {
  const el = tabBar.value?.querySelector('.tab--active')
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
const billCard = computed(() => {
  const inv = openInvoice.value
  const s = sub.value
  if (inv) {
    return {
      title: 'Tagihan berjalan',
      rows: [
        ['Nomor', inv.number],
        ['Jatuh tempo', formatDate(inv.dueDate)],
        lateDays.value && ['Terlambat', `${lateDays.value} hari`],
        ['Jumlah', formatIDR(inv.total)],
        unpaidCount.value > 1 && [`Total ${unpaidCount.value} invoice`, formatIDR(receivable.value)]
      ].filter(Boolean)
    }
  }
  return {
    title: 'Tagihan berikutnya',
    rows: s.nextDueDate
      ? [['Jatuh tempo', formatDate(s.nextDueDate)], ['Invoice terbit', formatDate(addDays(s.nextDueDate, -INVOICE_LEAD_DAYS))], ['Jumlah', formatIDR(scheduled.value && scheduled.value.effectiveFrom <= s.nextDueDate ? scheduled.value.newAmount : s.amount)]]
      : []
  }
})
const rules = computed(() => {
  const s = sub.value
  const yearly = s.cycle === 'yearly'
  const v = sv.value
  return [
    ['Siklus', `${yearly ? 'Tahunan' : 'Bulanan'}, dibayar di muka`],
    ['Jatuh tempo', `Setiap ${yearly ? formatDate(s.anchorDate).replace(/ \d{4}$/, '') : `tanggal ${Number(s.anchorDate.slice(8, 10))}`}`],
    ['Terbit sebelum tempo', `${INVOICE_LEAD_DAYS} hari`],
    v?.apps.length && ['Masa tenggang', `${v.config.suspendDays} hari`],
    v?.apps.length && ['Tangguhkan otomatis', v.config.enabled ? 'Ya' : 'Tidak']
  ].filter(Boolean)
})
const info = computed(() => {
  const s = sub.value
  return [
    ['Kontak', s.customerContact || '–'],
    s.project && ['Proyek', s.project.name, `/system-projects/${s.project.id}`],
    s.project?.handoverAt && ['Serah terima', formatDate(s.project.handoverAt)],
    ['Jatuh tempo pertama', formatDate(s.anchorDate)],
    s.endDate && ['Berakhir', formatDate(s.endDate)],
    s.review && ['Tinjau tarif', formatDate(s.review.reviewDate), null, s.review.reviewDate <= today.value]
  ].filter(Boolean)
})
const headerMenu = computed(() => {
  const s = sub.value
  const inv = openInvoice.value
  return [
    inv && remindUrl.value && { label: 'Kirim pengingat', icon: BellIcon, hint: 'Lewat WhatsApp', onClick: () => window.open(remindUrl.value, '_blank', 'noopener') },
    inv && { label: 'Bagikan invoice', icon: ShareIcon, disabled: shareBusy.value, onClick: () => shareInvoice(inv, 'share') },
    { label: 'Ubah langganan', icon: PencilSquareIcon, onClick: openEdit },
    s.status !== 'ended' && { label: 'Ubah tarif', icon: ArrowTrendingUpIcon, onClick: openRate },
    s.status === 'active' && { label: 'Tagih sekarang', icon: ReceiptPercentIcon, disabled: billing.value, onClick: billNow },
    s.status === 'active' && { label: 'Jeda langganan', icon: PauseIcon, onClick: () => setStatus('paused', 'Jeda langganan? Tagihan baru tidak dibuat selama dijeda.', 'Langganan dijeda') },
    s.status === 'paused' && { label: 'Lanjutkan langganan', icon: PlayIcon, onClick: () => setStatus('active', 'Lanjutkan langganan? Periode yang terlewat selama jeda akan ikut ditagih.', 'Langganan aktif lagi') },
    s.status !== 'ended' && { label: 'Hentikan langganan', icon: StopIcon, danger: true, onClick: () => setStatus('ended', 'Akhiri langganan mulai hari ini?', 'Langganan diakhiri') },
    isAdmin.value && s.periodsBilled === 0 && { label: 'Hapus langganan', icon: TrashIcon, danger: true, onClick: remove }
  ]
})
const periodEvents = {
  open: (p) => shareInvoice(invoiceOf(p), 'open'),
  share: (p) => shareInvoice(invoiceOf(p), 'share'),
  receipt: (p) => shareInvoice(invoiceOf(p), 'open', 'receipt'),
  pay: (p) => { paying.value = invoiceOf(p) }
}
const received = computed(() => sub.value.periods.filter((p) => p.invoiceStatus === 'paid').reduce((t, p) => t + p.amount, 0))

// Riwayat tarif ditutup tarif awal. Yang berlaku hanya perubahan terakhir yang sudah diterapkan.
const rateHistory = computed(() => {
  const list = sub.value.rateChanges
  const valid = list.filter((c) => c.status !== 'cancelled')
  const first = valid[valid.length - 1]
  const all = [...list, { id: 'awal', status: 'initial', effectiveFrom: sub.value.anchorDate, newAmount: first ? first.oldAmount : sub.value.amount }]
  const live = all.find((c) => ['applied', 'initial'].includes(c.status))
  return all.map((c, i) => {
    const next = [...all.slice(0, i)].reverse().find((n) => n.status !== 'cancelled')
    const from = formatDate(c.effectiveFrom)
    const ended = next && c.status !== 'scheduled' && c.status !== 'cancelled'
    return {
      ...c,
      show: c.status === 'scheduled' || c.status === 'cancelled' ? c.status : c === live ? 'applied' : 'ended',
      range: c.status === 'cancelled' ? `Rencananya mulai ${from}` : c.status === 'scheduled' ? `Mulai ${from}` : ended ? `${from} sampai ${formatDate(addDays(next.effectiveFrom, -1))}` : `Sejak ${from}`
    }
  })
})
const rateActions = (c) => [
  ['scheduled', 'applied'].includes(c.status) && { label: 'Lihat surat', icon: ArrowTopRightOnSquareIcon, disabled: shareBusy.value, onClick: () => shareNotice(c, 'open') },
  c.status === 'scheduled' && { label: 'Kirim pemberitahuan', icon: ShareIcon, disabled: shareBusy.value, onClick: () => shareNotice(c, 'share') },
  c.status === 'scheduled' && { label: 'Batalkan', icon: XMarkIcon, danger: true, onClick: () => cancelRate(c) }
]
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
function nextNote(it) {
  if (!nextItems.value) return ''
  const next = nextItems.value.byId.get(it.id)
  if (next === it.amount) return ''
  const when = shortDate(scheduled.value.effectiveFrom, today.value)
  return next == null ? `berakhir ${when}` : `jadi ${formatIDR(next)} mulai ${when}`
}
const noticeDeadline = computed(() => (scheduled.value ? addDays(scheduled.value.effectiveFrom, -NOTICE_MIN_DAYS) : null))

const notesDraft = ref(sub.value.notes || '')
watch(() => sub.value?.notes, (v) => { notesDraft.value = v || '' })

</script>

<template>
  <div v-if="sub" class="space-y-3 md:space-y-4">
    <div>
      <NuxtLink to="/subscriptions" class="link-action">‹ Langganan</NuxtLink>
      <div class="mt-0.5 flex items-start justify-between gap-3">
        <h1 class="page-title min-w-0 break-words">{{ sub.customerName }}</h1>
        <div class="flex shrink-0 items-center gap-2">
          <template v-if="openInvoice">
            <a v-if="remindUrl" :href="remindUrl" target="_blank" rel="noopener" class="btn-secondary hidden md:inline-flex"><BellIcon />Kirim pengingat</a>
            <button v-else type="button" class="btn-secondary hidden md:inline-flex" title="Kontak klien belum berisi nomor WhatsApp, jadi yang dibagikan tautan invoicenya" :disabled="shareBusy" @click="shareInvoice(openInvoice, 'share')"><ShareIcon />Bagikan invoice</button>
            <button type="button" class="btn-primary" @click="paying = openInvoice"><CheckIcon /><span class="hidden sm:inline">Tandai lunas</span><span class="sm:hidden">Lunas</span></button>
          </template>
          <button v-else-if="sub.status !== 'ended'" type="button" class="btn-secondary" @click="openRate"><ArrowTrendingUpIcon />Ubah tarif</button>
          <RowMenu :items="headerMenu" label="Aksi langganan" />
        </div>
      </div>
      <div class="mt-1 flex flex-wrap items-center gap-2 text-sm text-ink-500">
        <span>{{ sub.name }}, {{ sub.cycle === 'yearly' ? 'tahunan' : 'bulanan' }}</span>
        <span v-if="sub.status !== 'active'" class="badge" :class="SUBSCRIPTION_STATUSES[sub.status]?.badge">{{ SUBSCRIPTION_STATUSES[sub.status]?.label }}</span>
        <span v-if="lateDays" class="badge bg-red-100 text-red-700">Terlambat {{ lateDays }} hari</span>
        <span v-else-if="sub.status === 'active' && !suspended" class="badge bg-emerald-100 text-emerald-700">Aktif</span>
        <span v-if="suspended" class="badge bg-amber-100 text-amber-700">Aplikasi ditangguhkan</span>
        <span v-else-if="sv?.key === 'exempt'" class="badge bg-accent-100 text-accent-700">Tidak diblokir sampai {{ shortDate(sv.config.exemptUntil, today) }}</span>
      </div>
    </div>

    <div ref="tabBar" class="tab-bar relative" role="group" aria-label="Bagian langganan">
      <button v-for="t in tabs" :key="t.id" type="button" class="tab" :class="tab === t.id ? 'tab--active' : ''" :aria-pressed="tab === t.id" @click="tab = t.id">
        {{ t.label }}<span v-if="t.count" class="text-xs font-medium" :class="tab === t.id ? 'text-accent-500' : 'text-ink-500'">{{ t.count }}</span>
      </button>
    </div>

    <!-- Ringkasan -->
    <div v-if="tab === 'ringkasan'" class="grid grid-cols-1 lg:grid-cols-3 gap-3 md:gap-4 items-start">
      <div class="lg:col-span-2 space-y-3 md:space-y-4 min-w-0">
        <section class="panel p-4 md:p-6">
          <div class="flex items-center justify-between gap-3">
            <h2 class="panel-title">Yang ditagih</h2>
            <button v-if="sub.status !== 'ended'" type="button" class="link-action" @click="sub.periodsBilled ? openRate() : openEdit()">Ubah</button>
          </div>
          <ul class="mt-1 divide-y divide-ink-200">
            <li v-for="it in sub.items" :key="it.id" class="flex items-center gap-3 py-3">
              <div class="min-w-0 flex-1">
                <p class="text-sm font-semibold break-words">{{ it.name }}</p>
                <p v-if="it.description" class="text-xs text-ink-500">{{ it.description }}</p>
                <p v-if="nextNote(it)" class="text-xs text-accent-600">{{ nextNote(it) }}</p>
              </div>
              <span class="shrink-0 text-sm font-medium">{{ formatIDR(it.amount) }}</span>
            </li>
            <li v-for="(it, i) in nextItems?.added || []" :key="`baru-${i}`" class="flex items-center gap-3 py-3">
              <div class="min-w-0 flex-1"><p class="text-sm font-semibold break-words">{{ it.name }}</p><p class="text-xs text-accent-600">item baru mulai {{ shortDate(scheduled.effectiveFrom, today) }}</p></div>
              <span class="shrink-0 text-sm font-medium text-accent-600">{{ formatIDR(it.amount) }}</span>
            </li>
          </ul>
          <dl class="mt-2 sum-box"><div class="sum-box__total !pt-0"><dt>Total per {{ per }}</dt><dd>{{ formatIDR(sub.amount) }}</dd></div></dl>
        </section>

        <section class="panel p-4 md:p-6">
          <div class="flex items-center justify-between gap-3">
            <h2 class="panel-title">Perubahan terjadwal</h2>
            <button v-if="!scheduled && sub.status !== 'ended'" type="button" class="link-action" @click="openRate">Jadwalkan</button>
          </div>
          <template v-if="scheduled">
            <div class="mt-3 flex items-start justify-between gap-3">
              <div class="min-w-0">
                <p class="text-sm font-semibold">Tarif {{ scheduled.newAmount >= scheduled.oldAmount ? 'naik' : 'turun' }} jadi {{ formatIDR(scheduled.newAmount) }}</p>
                <p class="text-xs text-ink-500">Berlaku {{ formatDate(scheduled.effectiveFrom) }}, sekarang {{ formatIDR(scheduled.oldAmount) }}<template v-if="scheduled.reason">. {{ scheduled.reason }}</template></p>
              </div>
              <span class="badge shrink-0" :class="RATE_STATUS.scheduled.badge">{{ RATE_STATUS.scheduled.label }}</span>
            </div>
            <div class="mt-4 flex flex-wrap gap-2">
              <button type="button" class="btn-secondary" :disabled="shareBusy" @click="shareNotice(scheduled, 'share')"><ShareIcon />Kirim pemberitahuan</button>
              <button type="button" class="btn-secondary" :disabled="shareBusy" @click="shareNotice(scheduled, 'open')">Lihat surat</button>
              <button type="button" class="btn-danger" @click="cancelRate(scheduled)">Batalkan</button>
            </div>
            <p class="mt-3 text-xs text-ink-500">Kirim paling lambat {{ formatDate(noticeDeadline) }}, {{ NOTICE_MIN_DAYS }} hari sebelum berlaku.</p>
          </template>
          <p v-else class="mt-2 text-sm text-ink-500">Tidak ada. Tarif tetap {{ formatIDR(sub.amount) }} per {{ per }}.</p>
        </section>

        <section class="panel p-4 md:p-6">
          <div class="flex items-center justify-between gap-3">
            <h2 class="panel-title">Invoice terakhir</h2>
            <button v-if="sub.periods.length" type="button" class="link-action" @click="tab = 'invoice'">Semua</button>
          </div>
          <SubscriptionPeriodTable compact :periods="sub.periods.slice(0, 3)" :today="today" :busy="shareBusy" :anchor-date="sub.anchorDate" v-on="periodEvents" />
        </section>
      </div>

      <div class="space-y-3 md:space-y-4 min-w-0">
        <section class="panel-dark p-4 md:p-6">
          <div class="flex items-center justify-between gap-3">
            <h2 class="text-[1.0625rem] leading-6 font-semibold tracking-[-0.01em]">{{ billCard.title }}</h2>
            <button v-if="openInvoice" type="button" class="text-sm font-medium text-accent-400 hover:text-accent-300" :disabled="shareBusy" @click="shareInvoice(openInvoice, 'open')">Buka invoice</button>
          </div>
          <dl v-if="billCard.rows.length" class="mt-3 space-y-2.5 text-sm">
            <div v-for="[k, v] in billCard.rows" :key="k" class="flex justify-between gap-3"><dt class="text-ink-300">{{ k }}</dt><dd class="text-right font-medium">{{ v }}</dd></div>
          </dl>
          <p v-else class="mt-2 text-sm text-ink-300">Tidak ada tagihan baru.</p>
        </section>
        <section v-for="box in [{ title: 'Aturan', rows: rules }, { title: 'Info', rows: info }]" :key="box.title" class="panel p-4 md:p-6">
          <div class="flex items-center justify-between gap-3">
            <h2 class="panel-title">{{ box.title }}</h2>
            <button v-if="box.title === 'Info'" type="button" class="link-action" @click="openEdit">Ubah</button>
            <button v-else-if="sv?.apps.length" type="button" class="link-action" @click="tab = 'server'">Ubah</button>
          </div>
          <dl class="mt-3 space-y-2.5 text-sm">
            <div v-for="[k, v, to, warn] in box.rows" :key="k" class="flex justify-between gap-3">
              <dt class="text-ink-500">{{ k }}</dt>
              <dd class="min-w-0 break-words text-right font-medium" :class="warn ? 'text-amber-700' : ''"><NuxtLink v-if="to" :to="to" class="text-accent-500 hover:text-accent-700">{{ v }}</NuxtLink><template v-else>{{ v }}</template></dd>
            </div>
          </dl>
          <p v-if="box.title === 'Aturan'" class="mt-3 text-xs text-ink-500">Perubahan item dan tarif berlaku mulai periode berikutnya. Invoice yang sudah terbit tidak berubah.</p>
        </section>
      </div>
    </div>

    <template v-else-if="tab === 'invoice'">
      <SubscriptionPeriodTable :periods="sub.periods" :today="today" :busy="shareBusy" :anchor-date="sub.anchorDate" v-on="periodEvents" />
      <p class="text-xs text-ink-500">Batalkan invoice atau pembayaran lewat <NuxtLink to="/subscriptions?tab=tagihan" class="link-action !text-xs">halaman Tagihan</NuxtLink>. Satu invoice bisa berisi beberapa langganan klien yang sama.</p>
    </template>

    <section v-else-if="tab === 'tarif'" class="panel p-4 md:p-6">
      <div class="flex items-center justify-between gap-3">
        <h2 class="panel-title">Riwayat tarif</h2>
        <button v-if="sub.status !== 'ended'" type="button" class="link-action" @click="openRate">Ubah tarif</button>
      </div>
      <ul class="mt-1 divide-y divide-ink-200">
        <li v-for="c in rateHistory" :key="c.id" class="flex items-center gap-2 py-3">
          <div class="min-w-0 flex-1">
            <p class="text-sm font-semibold">{{ formatIDR(c.newAmount) }} per {{ per }}</p>
            <p class="text-xs text-ink-500">{{ c.range }}</p>
            <p v-if="c.reason || c.noticeDate" class="text-xs text-ink-500">{{ [c.reason, c.noticeDate && `diberitahukan ${shortDate(c.noticeDate, today)}`].filter(Boolean).join(', ') }}</p>
          </div>
          <span class="badge shrink-0" :class="RATE_STATUS[c.show].badge">{{ RATE_STATUS[c.show].label }}</span>
          <span v-if="rateHistory.length > 1" class="w-9 shrink-0 -mr-2"><RowMenu :items="rateActions(c)" :label="`Aksi tarif ${formatIDR(c.newAmount)}`" /></span>
        </li>
      </ul>
    </section>

    <div v-else-if="tab === 'biaya'" class="grid grid-cols-1 lg:grid-cols-3 gap-3 md:gap-4 items-start">
      <section class="panel p-4 md:p-6 lg:col-span-2 min-w-0">
        <div class="flex items-center justify-between gap-3">
          <h2 class="panel-title">Biaya per {{ per }}</h2>
          <button v-if="sub.status !== 'ended'" type="button" class="link-action" @click="sub.periodsBilled ? openRate() : openEdit()">Ubah</button>
        </div>
        <ul class="mt-1 divide-y divide-ink-200">
          <li v-for="it in sub.items" :key="it.id" class="flex items-center gap-3 py-3">
            <div class="min-w-0 flex-1">
              <p class="text-sm font-semibold break-words">{{ it.name }}</p>
              <p class="text-xs" :class="it.amount < it.costAmount ? 'text-red-600' : 'text-ink-500'">tarif {{ formatIDR(it.amount) }}, {{ it.amount < it.costAmount ? 'rugi' : 'laba' }} {{ formatIDR(Math.abs(it.amount - it.costAmount)) }}</p>
            </div>
            <span class="shrink-0 text-sm font-medium">{{ formatIDR(it.costAmount) }}</span>
          </li>
        </ul>
        <p class="mt-2 text-xs text-ink-500">Biaya hanya perkiraan untuk menghitung laba dan tidak tampil ke klien.</p>
      </section>
      <section class="panel p-4 md:p-6">
        <h2 class="panel-title">Hasil per {{ per }}</h2>
        <dl class="mt-3 space-y-2.5 text-sm">
          <div class="flex justify-between gap-3"><dt class="text-ink-500">Tarif</dt><dd class="font-medium">{{ formatIDR(sub.amount) }}</dd></div>
          <div class="flex justify-between gap-3"><dt class="text-ink-500">Biaya</dt><dd class="font-medium">{{ formatIDR(sub.cost) }}</dd></div>
          <div class="flex justify-between gap-3"><dt class="text-ink-500">Laba<template v-if="sub.amount">, margin {{ Math.round((margin / sub.amount) * 100) }}%</template></dt><dd class="font-medium" :class="margin < 0 ? 'text-red-600' : ''">{{ formatIDR(margin) }}</dd></div>
          <div class="flex justify-between gap-3 border-t border-ink-200 pt-2.5"><dt class="text-ink-500">Sudah diterima</dt><dd class="font-medium">{{ formatIDR(received) }}</dd></div>
        </dl>
      </section>
    </div>

    <ClientOnly v-else-if="tab === 'server'">
      <SubscriptionServicePanel
        :subscription="sub" :sv="sv" :loading="serviceStatus === 'pending'"
        @changed="refreshAll" @reload="refreshService" @open-invoice="shareInvoice(openInvoice, 'open')"
      />
    </ClientOnly>

    <form v-else class="panel p-4 md:p-6 space-y-3" @submit.prevent="put({ notes: notesDraft }, 'Catatan disimpan')">
      <h2 class="panel-title">Catatan internal</h2>
      <textarea v-model="notesDraft" class="input" rows="6" aria-label="Catatan internal" placeholder="Kesepakatan khusus, siapa yang dihubungi, jadwal bayar" />
      <div class="flex flex-wrap items-center gap-3">
        <button type="submit" class="btn-primary" :disabled="saving || notesDraft === (sub.notes || '')"><CheckIcon />Simpan</button>
        <p class="text-xs text-ink-500">Tidak tampil di dokumen klien.</p>
      </div>
    </form>

    <SubscriptionPayModal v-if="paying" :invoice="paying" @close="paying = null" @paid="onPaid" />

    <AppModal v-if="rateForm" title="Ubah tarif" subtitle="Berlaku mulai periode yang belum ditagih. Invoice yang sudah terbit tidak berubah." size="lg" @close="rateForm = null">
      <form class="space-y-4" @submit.prevent="saveRate">
        <div class="grid grid-cols-2 gap-4">
          <div class="date-field min-w-0"><span class="label">Tanggal pemberitahuan</span><DateInput v-model="rateForm.noticeDate" required /><p class="mt-1 text-xs text-ink-500">Paling lambat {{ NOTICE_MIN_DAYS }} hari sebelum berlaku</p></div>
          <div class="min-w-0">
            <span class="label">Berlaku mulai</span>
            <AppSelect v-model="rateForm.effectiveFrom" :options="(sub.rateChangeOptions || []).map((d) => ({ value: d, label: formatDate(d) }))" placeholder="Pilih tanggal" required aria-label="Berlaku mulai" />
          </div>
        </div>
        <SubscriptionItemsEditor v-model="rateForm.items" :cycle-word="per" :current="sub.amount" />
        <label class="block"><span class="label">Alasan, tampil di surat</span><input v-model="rateForm.reason" class="input" placeholder="Kenaikan biaya server" /></label>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="rateForm = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving || !rateForm.effectiveFrom"><CalendarIcon />Jadwalkan</button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="editing" title="Ubah langganan" size="lg" @close="editing = null">
      <form class="space-y-4" @submit.prevent="saveEdit">
        <label class="block"><span class="label">Nama layanan</span><input v-model="editing.name" class="input" required /></label>
        <div class="grid grid-cols-2 gap-4">
          <div class="min-w-0"><span class="label">Klien</span><CustomerPicker v-model:name="editing.customerName" v-model:id="editing.customerId" required /></div>
          <label class="block min-w-0"><span class="label">Kontak klien</span><input v-model="editing.customerContact" class="input" placeholder="Nomor WhatsApp" /></label>
          <template v-if="editing.items">
            <div class="min-w-0"><span class="label">Siklus</span><AppSelect v-model="editing.cycle" :options="CYCLE_OPTIONS" aria-label="Siklus" /></div>
            <div class="date-field min-w-0"><span class="label">Jatuh tempo pertama</span><DateInput v-model="editing.anchorDate" required /></div>
          </template>
          <div class="date-field min-w-0"><span class="label">Berakhir</span><DateInput v-model="editing.endDate" placeholder="Opsional" /></div>
        </div>
        <SubscriptionItemsEditor v-if="editing.items" v-model="editing.items" :cycle-word="cycleLabel(editing.cycle)" />
        <p v-else class="note-box bg-accent-100 text-accent-700">Item dan tarif sudah pernah ditagih. Pakai Ubah tarif supaya perubahan berlaku periode berikutnya dan tercatat di riwayat.</p>
        <label class="block"><span class="label">Catatan internal</span><textarea v-model="editing.notes" class="input" rows="2" placeholder="Opsional" /></label>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="editing = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving"><CheckIcon />Simpan</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
