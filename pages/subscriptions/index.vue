<script setup>
import { ArrowPathIcon, CheckIcon, MagnifyingGlassIcon, PlusIcon, ReceiptPercentIcon } from '@heroicons/vue/24/outline'
import { daysBetween, relativeDay, shortDate } from '~/utils/dateText.js'
import { SUBSCRIPTION_STATUSES, CYCLE_OPTIONS, addDays, cycleLabel, monthlyEquivalent } from '~/utils/subscriptions.js'

useHead({ title: 'Langganan' })

const route = useRoute()
const router = useRouter()
const tab = computed({
  get: () => (route.query.tab === 'tagihan' ? 'tagihan' : 'langganan'),
  set: (v) => router.replace({ query: { ...route.query, tab: v } })
})

const { data: subs, refresh } = await useFetch('/api/subscriptions', { default: () => [] })
const { data: invoices, refresh: refreshInvoices } = await useFetch('/api/subscription-invoices', { default: () => [] })
const refreshAll = () => Promise.all([refresh(), refreshInvoices()])

const today = todayStr()

// Status tampilan per langganan: invoice belum dibayar mengalahkan status dasar.
function rowState(s) {
  if (s.status !== 'active' && !s.openInvoice) return { key: s.status, label: SUBSCRIPTION_STATUSES[s.status]?.label, badge: SUBSCRIPTION_STATUSES[s.status]?.badge }
  const inv = s.openInvoice
  if (inv) {
    const late = daysBetween(inv.dueDate, today)
    if (late > 0) return { key: 'late', label: 'Terlambat', badge: 'bg-red-100 text-red-700', late }
    return { key: 'invoiced', label: 'Invoice terbit', badge: 'bg-amber-100 text-amber-700' }
  }
  return { key: 'active', label: 'Aktif', badge: SUBSCRIPTION_STATUSES.active.badge }
}

const rows = computed(() => (subs.value || []).map((s) => ({ ...s, state: rowState(s) })))

const active = computed(() => rows.value.filter((s) => s.status === 'active'))
const reviews = computed(() => active.value.filter((s) => s.review && s.review.reviewDate <= today))
const sum = (list, get) => list.reduce((t, x) => t + (get(x) || 0), 0)
const lateNote = (list, name, date) => `${new Set(list.map((x) => name(x).trim().toLowerCase())).size} klien, ${Math.max(...list.map((x) => daysBetween(date(x), today)))} hari`

const invoiceCards = computed(() => {
  const unpaid = invoices.value.filter((i) => i.status === 'unpaid')
  const late = unpaid.filter((i) => i.overdue)
  const due = unpaid.filter((i) => !i.overdue && i.dueDate <= addDays(today, 7))
  const paid = invoices.value.filter((i) => i.status === 'paid' && String(i.paidAt || '').slice(0, 7) === today.slice(0, 7))
  const card = (label, list, note, tone) => ({ label, value: formatIDR(sum(list, (i) => i.total)), note: list.length ? note || `${list.length} invoice` : 'tidak ada', tone: list.length ? tone : '' })
  return [
    card('Belum dibayar', unpaid),
    card('Terlambat', late, late.length ? lateNote(late, (i) => i.customerName, (i) => i.dueDate) : '', 'text-red-600'),
    card('Jatuh tempo 7 hari', due),
    card('Dibayar bulan ini', paid, '', 'text-emerald-700')
  ]
})

const subCards = computed(() => {
  const monthly = sum(active.value, (s) => monthlyEquivalent(s.amount, s.cycle))
  const cost = sum(active.value, (s) => monthlyEquivalent(s.cost, s.cycle))
  const paused = rows.value.filter((s) => s.status === 'paused').length
  const yearly = active.value.filter((s) => s.cycle === 'yearly').length
  const [, late, due] = invoiceCards.value
  return [
    { label: 'Pendapatan bulanan', value: formatIDR(monthly), note: `laba ${formatIDR(monthly - cost)}` },
    { label: 'Aktif', value: `${active.value.length} langganan`, note: [yearly && `${yearly} tahunan`, paused && `${paused} dijeda`].filter(Boolean).join(', ') || 'semua bulanan' },
    { ...due, onClick: rows.value.some((s) => s.state.key === 'invoiced') ? () => show('invoiced') : undefined },
    { ...late, onClick: late.tone ? () => show('late') : undefined }
  ]
})
const FILTERS = [
  { value: 'all', label: 'Semua', test: () => true },
  { value: 'active', label: 'Aktif', test: (s) => s.status === 'active' },
  { value: 'invoiced', label: 'Invoice terbit', test: (s) => s.state.key === 'invoiced' },
  { value: 'late', label: 'Terlambat', test: (s) => s.state.key === 'late' },
  { value: 'suspended', label: 'Ditangguhkan', test: (s) => s.service?.key === 'suspended' },
  { value: 'scheduled', label: 'Perubahan terjadwal', test: (s) => !!s.scheduledChange },
  { value: 'review', label: 'Perlu review', test: (s) => s.status === 'active' && s.review && s.review.reviewDate <= today },
  { value: 'paused', label: 'Dijeda', test: (s) => s.status === 'paused' },
  { value: 'ended', label: 'Berakhir', test: (s) => s.status === 'ended' }
]
const filterCounts = computed(() => Object.fromEntries(FILTERS.map((f) => [f.value, rows.value.filter(f.test).length])))
const visibleFilters = computed(() => FILTERS.filter((f) => ['all', 'active'].includes(f.value) || filterCounts.value[f.value]))

const statusFilter = ref('all')
const statusOptions = computed(() => visibleFilters.value.map((f) => ({ value: f.value, label: f.value === 'all' ? 'Semua status' : f.label, hint: String(filterCounts.value[f.value]) })))
function show(filter) {
  statusFilter.value = filter
  page.value = 1
}
const search = ref('')
const filtered = computed(() => {
  const q = search.value.trim().toLowerCase()
  const test = FILTERS.find((f) => f.value === statusFilter.value)?.test || (() => true)
  return rows.value
    .filter((s) => test(s) && (!q || `${s.name} ${s.customerName} ${s.projectName || ''} ${(s.items || []).map((i) => i.name).join(' ')}`.toLowerCase().includes(q)))
    .sort((a, b) => {
      const da = a.openInvoice?.dueDate || a.nextDueDate || '9999'
      const db = b.openInvoice?.dueDate || b.nextDueDate || '9999'
      return da.localeCompare(db)
    })
})
const { page, pageSize, paged, total, totalPages, rangeStart, rangeEnd } = usePagination(filtered)

function serviceLabel(s) {
  const names = (s.items || []).map((i) => i.name)
  if (!names.length) return '–'
  return names.length > 2 ? `${names.slice(0, 2).join(', ')}, ${names.length - 2} lagi` : names.join(', ')
}

// Kolom Aplikasi hanya muncul bila ada langganan yang terhubung ke Coolify.
const showService = computed(() => rows.value.some((s) => s.service && s.service.key !== 'none'))
const APP_TEXT = { none: '–', active: 'Berjalan', warning: 'Peringatan', suspended: 'Ditangguhkan', exempt: 'Dikecualikan' }
function serviceNote(sv) {
  if (!sv || sv.key === 'none') return ''
  if (sv.key === 'suspended') return `${sv.partial ? 'sebagian, ' : ''}sejak ${shortDate(sv.suspendedOn, today)}`
  if (sv.key === 'exempt') return `sampai ${shortDate(sv.config.exemptUntil, today)}`
  if (sv.key === 'warning' && sv.suspendOn) return `ditangguhkan ${shortDate(sv.suspendOn, today)}`
  return sv.config.enabled ? '' : 'tanpa blokir'
}
const dueDate = (s) => s.openInvoice?.dueDate || (s.status === 'active' ? s.nextDueDate : null)
function dueNote(s) {
  const late = s.state.late
  if (late) return `telat ${late} hari${s.openInvoice.count > 1 ? `, ${s.openInvoice.count} invoice` : ''}`
  if (dueDate(s)) return relativeDay(dueDate(s), today)
  return s.status === 'paused' ? 'dijeda' : ''
}
const rateNote = (s) => (s.scheduledChange ? `jadi ${formatIDR(s.scheduledChange.newAmount)} mulai ${shortDate(s.scheduledChange.effectiveFrom, today)}` : '')
const cycleText = (s) => (s.cycle === 'yearly' ? 'Tahunan' : 'Bulanan')

// ---------- Tagih sekarang ----------
const billing = ref(false)
async function billNow() {
  billing.value = true
  try {
    const r = await $fetch('/api/subscriptions/bill-now', { method: 'POST', body: {} })
    if (r.invoices) useToast().success(`${r.invoices} invoice disiapkan${r.created.length ? `: ${r.created.join(', ')}` : ''}`)
    else useToast().success('Belum ada periode yang jatuh tempo dalam 7 hari.')
    await refreshAll()
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal membuat tagihan')
  } finally {
    billing.value = false
  }
}

// ---------- Langganan manual ----------
const form = ref(null)
const saving = ref(false)
function openAdd() {
  form.value = { name: '', customerId: null, customerName: '', customerContact: '', cycle: 'monthly', anchorDate: today, notes: '', items: [{ name: '', amount: 0, costAmount: 0 }] }
}
async function save() {
  saving.value = true
  try {
    const created = await $fetch('/api/subscriptions', { method: 'POST', body: form.value })
    form.value = null
    await navigateTo(`/subscriptions/${created.id}`)
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyimpan')
  } finally {
    saving.value = false
  }
}
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <div class="flex items-start justify-between gap-3">
      <div class="min-w-0">
        <h1 class="page-title">Langganan</h1>
        <p class="mt-0.5 text-sm text-ink-500">Pemeliharaan, hosting, dan sewa sistem</p>
      </div>
      <div class="flex shrink-0 items-center gap-2">
        <button type="button" class="btn-secondary hidden md:inline-flex" :disabled="billing" @click="billNow">{{ billing ? 'Memproses…' : 'Buat tagihan sekarang' }}</button>
        <button type="button" class="btn-primary" @click="openAdd"><PlusIcon />Tambah<span class="hidden sm:inline -ml-1">langganan</span></button>
        <RowMenu class="md:hidden" :items="[{ label: 'Buat tagihan sekarang', icon: ReceiptPercentIcon, hint: 'Untuk jatuh tempo 7 hari ke depan', disabled: billing, onClick: billNow }]" label="Aksi langganan" />
      </div>
    </div>

    <StatStrip :cards="tab === 'tagihan' ? invoiceCards : subCards" />

    <div v-if="reviews.length && tab === 'langganan'" class="rounded-card bg-amber-50 p-4 sm:px-6 flex flex-col gap-2 sm:flex-row sm:items-center sm:gap-6 text-sm text-amber-900" role="status">
      <p class="flex-1">{{ reviews.length }} langganan mendekati ulang tahun kontrak. Tinjau tarifnya sekarang supaya surat pemberitahuan terkirim 30 hari sebelum berlaku.</p>
      <button type="button" class="link-action self-start sm:self-auto" @click="show('review')">Tinjau</button>
    </div>

    <SubscriptionInvoices v-if="tab === 'tagihan'" :invoices="invoices" :today="today" @changed="refreshAll">
      <SubscriptionTabs v-model="tab" :subs="rows.length" :invoices="invoices.length" />
    </SubscriptionInvoices>

    <template v-else>
      <div class="flex flex-col gap-2 lg:flex-row lg:items-center lg:justify-between">
        <SubscriptionTabs v-model="tab" class="order-last lg:order-first" :subs="rows.length" :invoices="invoices.length" />
        <div class="flex gap-2">
          <div class="relative flex-1 min-w-0 md:order-last lg:w-56 lg:flex-none">
            <MagnifyingGlassIcon class="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-ink-400 pointer-events-none" />
            <input v-model="search" class="input pl-9" type="search" enterkeyhint="search" autocomplete="off" placeholder="Klien atau sistem" aria-label="Cari langganan" @input="page = 1" />
          </div>
          <AppSelect v-model="statusFilter" class="w-40 shrink-0" :options="statusOptions" aria-label="Filter status" @change="page = 1" />
        </div>
      </div>

      <EmptyState v-if="!total" :icon="ArrowPathIcon" :filtered="rows.length > 0" title="Belum ada langganan" none="Tidak ada langganan yang cocok" text="Langganan dibuat saat serah terima proyek sistem, atau tambah manual." action="Tambah langganan" @action="openAdd" @reset="search = ''; statusFilter = 'all'" />

      <div v-else class="panel overflow-hidden">
        <div class="hidden md:block overflow-x-auto">
          <table class="table-std table-roomy">
            <thead>
              <tr>
                <th>Klien</th>
                <th>Layanan</th>
                <th>Siklus</th>
                <th>Jatuh tempo</th>
                <th v-if="showService">Aplikasi</th>
                <th>Status</th>
                <th class="text-right !pr-6">Tarif</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="s in paged" :key="s.id" class="cursor-pointer hover:bg-ink-50/60" @click="navigateTo(`/subscriptions/${s.id}`)">
                <td>
                  <NuxtLink :to="`/subscriptions/${s.id}`" class="font-medium hover:text-accent-600" @click.stop>{{ s.customerName }}</NuxtLink>
                  <p class="text-xs text-ink-500">{{ s.projectName || s.name }}</p>
                </td>
                <td class="max-w-[16rem]">{{ serviceLabel(s) }}</td>
                <td>{{ cycleText(s) }}</td>
                <td class="whitespace-nowrap">
                  {{ dueDate(s) ? shortDate(dueDate(s), today) : '–' }}
                  <p v-if="dueNote(s)" class="text-xs" :class="s.state.late ? 'text-red-600' : 'text-ink-500'">{{ dueNote(s) }}</p>
                </td>
                <td v-if="showService" class="whitespace-nowrap">{{ APP_TEXT[s.service?.key || 'none'] }}<p v-if="serviceNote(s.service)" class="text-xs text-ink-500">{{ serviceNote(s.service) }}</p></td>
                <td><span class="badge whitespace-nowrap" :class="s.state.badge">{{ s.state.label }}</span></td>
                <td class="num !pr-6 font-medium">{{ formatIDR(s.amount) }}<p v-if="rateNote(s)" class="text-xs font-normal text-accent-600">{{ rateNote(s) }}</p></td>
              </tr>
            </tbody>
          </table>
        </div>
        <ul class="md:hidden divide-y divide-ink-200 px-4">
          <li v-for="s in paged" :key="s.id">
            <NuxtLink :to="`/subscriptions/${s.id}`" class="block py-3.5">
              <span class="flex items-start justify-between gap-3">
                <span class="min-w-0">
                  <span class="block text-sm font-semibold break-words">{{ s.customerName }}</span>
                  <span class="block text-xs text-ink-500">{{ s.projectName || s.name }}</span>
                </span>
                <span class="shrink-0 text-right">
                  <span class="block text-sm font-semibold">{{ formatIDR(s.amount) }}</span>
                  <span class="badge mt-1" :class="s.state.badge">{{ s.state.label }}</span>
                </span>
              </span>
              <span class="mt-1.5 block text-xs text-ink-600">
                {{ [serviceLabel(s), cycleText(s), dueDate(s) && `Tempo ${shortDate(dueDate(s), today)}`].filter(Boolean).join(' / ') }}<template v-if="dueNote(s)"> / <span :class="s.state.late ? 'text-red-600' : ''">{{ dueNote(s) }}</span></template><template v-if="s.service && !['none', 'active'].includes(s.service.key)"> / {{ APP_TEXT[s.service.key] }}</template>
              </span>
              <span v-if="rateNote(s)" class="mt-0.5 block text-xs text-accent-600">{{ rateNote(s) }}</span>
            </NuxtLink>
          </li>
        </ul>
        <AppPagination v-model:page="page" v-model:page-size="pageSize" :total="total" :total-pages="totalPages" :range-start="rangeStart" :range-end="rangeEnd" />
      </div>
      <p class="text-xs text-ink-500">Invoice dibuat otomatis 7 hari sebelum jatuh tempo dan digabung per klien. Pengingat dikirim 3 hari sebelum dan 1 hari sesudah jatuh tempo.</p>
    </template>

    <AppModal v-if="form" title="Langganan manual" subtitle="Klien dan jatuh tempo yang sama digabung dalam satu invoice" size="lg" @close="form = null">
      <form class="space-y-4" @submit.prevent="save">
        <label class="block"><span class="label">Nama layanan</span><input v-model="form.name" class="input" required placeholder="Pemeliharaan sistem kasir" /></label>
        <div class="grid grid-cols-2 gap-4">
          <div class="min-w-0"><span class="label">Klien</span><CustomerPicker v-model:name="form.customerName" v-model:id="form.customerId" required /></div>
          <label class="block min-w-0"><span class="label">Kontak klien</span><input v-model="form.customerContact" class="input" placeholder="Nomor WhatsApp" /></label>
          <div class="min-w-0"><span class="label">Siklus</span><AppSelect v-model="form.cycle" :options="CYCLE_OPTIONS" aria-label="Siklus" /></div>
          <div class="date-field min-w-0"><span class="label">Jatuh tempo pertama</span><DateInput v-model="form.anchorDate" required aria-label="Jatuh tempo pertama" /></div>
        </div>
        <SubscriptionItemsEditor v-model="form.items" :cycle-word="cycleLabel(form.cycle)" />
        <label class="block"><span class="label">Catatan internal</span><textarea v-model="form.notes" class="input" rows="2" placeholder="Opsional" /></label>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="form = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving"><CheckIcon />{{ saving ? 'Menyimpan…' : 'Simpan' }}</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
