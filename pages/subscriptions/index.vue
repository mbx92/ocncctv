<script setup>
import { PlusIcon, BoltIcon, MagnifyingGlassIcon } from '@heroicons/vue/24/outline'
import { SERVICE_STATUSES } from '~/utils/serviceBlock.js'
import { SUBSCRIPTION_STATUSES, CYCLE_OPTIONS, cycleLabel, monthlyEquivalent } from '~/utils/subscriptions.js'

useHead({ title: 'Langganan' })

const route = useRoute()
const router = useRouter()
const tab = computed({
  get: () => (route.query.tab === 'tagihan' ? 'tagihan' : 'langganan'),
  set: (v) => router.replace({ query: { ...route.query, tab: v } })
})

const { data: subs, refresh } = await useFetch('/api/subscriptions', { default: () => [] })
const invoicesRef = ref(null)

function localToday() {
  const d = new Date()
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}
const today = localToday()

function addDays(ymd, days) {
  const d = new Date(`${ymd}T00:00:00Z`)
  d.setUTCDate(d.getUTCDate() + days)
  return d.toISOString().slice(0, 10)
}
function lateDays(ymd) {
  return Math.round((Date.parse(`${today}T00:00:00Z`) - Date.parse(`${ymd}T00:00:00Z`)) / 86400000)
}

// Status tampilan per langganan: invoice belum dibayar mengalahkan status dasar.
function rowState(s) {
  if (s.status !== 'active' && !s.openInvoice) return { key: s.status, label: SUBSCRIPTION_STATUSES[s.status]?.label, badge: SUBSCRIPTION_STATUSES[s.status]?.badge }
  const inv = s.openInvoice
  if (inv) {
    const late = lateDays(inv.dueDate)
    if (late > 0) return { key: 'late', label: `Terlambat ${late} hr`, badge: 'bg-red-50 text-red-700', late }
    return { key: 'invoiced', label: 'Invoice terbit', badge: 'bg-amber-50 text-amber-700' }
  }
  return { key: 'active', label: 'Aktif', badge: SUBSCRIPTION_STATUSES.active.badge }
}

const rows = computed(() => (subs.value || []).map((s) => ({ ...s, state: rowState(s) })))

const kpis = computed(() => {
  const all = rows.value
  const active = all.filter((s) => s.status === 'active')
  const due7 = all.filter((s) => s.state.key === 'invoiced' && s.openInvoice.dueDate <= addDays(today, 7))
  const late = all.filter((s) => s.state.key === 'late')
  return {
    activeCount: active.length,
    monthlyCount: active.filter((s) => s.cycle !== 'yearly').length,
    yearlyCount: active.filter((s) => s.cycle === 'yearly').length,
    mrr: active.reduce((sum, s) => sum + monthlyEquivalent(s.amount, s.cycle), 0),
    mrrCost: active.reduce((sum, s) => sum + monthlyEquivalent(s.cost, s.cycle), 0),
    due7: due7.length,
    due7Value: due7.reduce((sum, s) => sum + s.openInvoice.amount, 0),
    late: late.length,
    lateValue: late.reduce((sum, s) => sum + s.openInvoice.amount, 0),
    lateCustomers: new Set(late.map((s) => s.customerName.trim().toLowerCase())).size,
    reviews: active.filter((s) => s.review && s.review.reviewDate <= today)
  }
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
  if (!names.length) return '—'
  return names.length > 2 ? `${names.slice(0, 2).join(', ')} +${names.length - 2}` : names.join(' + ')
}

// Kolom "Layanan app" hanya muncul bila ada langganan yang terhubung ke Coolify.
const showService = computed(() => rows.value.some((s) => s.service && s.service.key !== 'none'))
function serviceNote(sv) {
  if (sv.key === 'suspended') return `${sv.partial ? 'sebagian · ' : ''}sejak ${formatDate(sv.suspendedOn)}`
  if (sv.key === 'exempt') return `sampai ${formatDate(sv.config.exemptUntil)}`
  if (sv.key === 'warning' && sv.suspendOn) return `ditangguhkan ${formatDate(sv.suspendOn)}`
  return `${sv.apps.length} aplikasi${sv.config.enabled ? '' : ' · tanpa blokir'}`
}

// ---------- Tagih sekarang ----------
const billing = ref(false)
async function billNow() {
  billing.value = true
  try {
    const r = await $fetch('/api/subscriptions/bill-now', { method: 'POST', body: {} })
    if (r.invoices) useToast().success(`${r.invoices} invoice disiapkan (${r.lines} baris)${r.created.length ? `: ${r.created.join(', ')}` : ''}`)
    else useToast().success('Belum ada periode yang masuk H-7.')
    await refresh()
    await invoicesRef.value?.refresh()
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
  form.value = { name: '', customerName: '', customerContact: '', cycle: 'monthly', anchorDate: today, notes: '', items: [{ name: '', amount: 0, costAmount: 0 }] }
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
  <div class="space-y-4">
    <div class="flex items-start justify-between gap-2 flex-wrap">
      <div>
        <h1 class="text-xl font-bold">Langganan &amp; Maintenance</h1>
        <p class="text-sm text-ink-500">Pendapatan berulang dari sistem yang sudah live: hosting, lisensi, dan kontrak dukungan.</p>
      </div>
      <div class="flex gap-2">
        <button class="btn-secondary" :disabled="billing" title="Siapkan invoice untuk periode yang jatuh tempo ≤ 7 hari lagi" @click="billNow">
          <BoltIcon class="w-4 h-4" /><span class="hidden sm:inline">{{ billing ? 'Memproses…' : 'Buat tagihan sekarang' }}</span>
        </button>
        <button class="btn-primary" @click="openAdd">
          <PlusIcon class="w-4 h-4" /><span class="hidden sm:inline">Langganan manual</span><span class="sm:hidden">Tambah</span>
        </button>
      </div>
    </div>

    <div class="grid grid-cols-2 lg:grid-cols-4 gap-3">
      <div class="panel p-3 sm:p-4">
        <div class="text-[11px] font-semibold uppercase tracking-wide text-ink-500">MRR</div>
        <div class="text-lg sm:text-2xl font-bold font-mono tabular-nums mt-1">{{ formatIDR(kpis.mrr) }}</div>
        <div class="text-xs text-ink-500 mt-1">margin {{ formatIDR(kpis.mrr - kpis.mrrCost) }} / bulan</div>
      </div>
      <div class="panel p-3 sm:p-4">
        <div class="text-[11px] font-semibold uppercase tracking-wide text-ink-500">Langganan aktif</div>
        <div class="text-lg sm:text-2xl font-bold font-mono tabular-nums mt-1">{{ kpis.activeCount }}</div>
        <div class="text-xs text-ink-500 mt-1">{{ kpis.monthlyCount }} bulanan · {{ kpis.yearlyCount }} tahunan</div>
      </div>
      <button type="button" class="panel p-3 sm:p-4 text-left hover:border-ink-300" @click="statusFilter = 'invoiced'; page = 1">
        <div class="text-[11px] font-semibold uppercase tracking-wide text-ink-500">Jatuh tempo 7 hari</div>
        <div class="text-lg sm:text-2xl font-bold font-mono tabular-nums mt-1">{{ formatIDR(kpis.due7Value) }}</div>
        <div class="text-xs text-ink-500 mt-1">{{ kpis.due7 }} langganan · invoice terbit H-7</div>
      </button>
      <button type="button" class="panel p-3 sm:p-4 text-left hover:border-ink-300" @click="statusFilter = 'late'; page = 1">
        <div class="text-[11px] font-semibold uppercase tracking-wide text-ink-500">Terlambat</div>
        <div class="text-lg sm:text-2xl font-bold font-mono tabular-nums mt-1" :class="kpis.late ? 'text-red-600' : ''">{{ formatIDR(kpis.lateValue) }}</div>
        <div class="text-xs mt-1" :class="kpis.late ? 'text-red-600' : 'text-ink-500'">{{ kpis.late ? `${kpis.lateCustomers} klien · kirim pengingat` : 'tidak ada' }}</div>
      </button>
    </div>

    <div v-if="kpis.reviews.length" class="rounded-lg border border-amber-200 bg-amber-50 px-4 py-2.5 flex flex-wrap items-center gap-2 text-sm text-amber-900">
      <span class="flex-1 min-w-0">
        {{ kpis.reviews.length }} langganan masuk ulang tahun kontrak dalam 45 hari. Tinjau tarif sekarang agar surat pemberitahuan bisa dikirim ≥ 30 hari sebelumnya.
      </span>
      <button type="button" class="font-semibold hover:underline whitespace-nowrap" @click="tab = 'langganan'; statusFilter = 'review'; page = 1">Tinjau →</button>
    </div>

    <div class="flex gap-1 border-b border-ink-200">
      <button
        v-for="t in [{ id: 'langganan', label: 'Langganan' }, { id: 'tagihan', label: 'Tagihan' }]"
        :key="t.id"
        type="button"
        class="px-3 py-2 text-sm border-b-2 -mb-px"
        :class="tab === t.id ? 'border-accent-600 text-accent-700 font-semibold' : 'border-transparent text-ink-500 hover:text-ink-800'"
        @click="tab = t.id"
      >
        {{ t.label }}
      </button>
    </div>

    <SubscriptionInvoices v-if="tab === 'tagihan'" ref="invoicesRef" @changed="refresh" />

    <template v-else>
      <div class="flex flex-wrap items-center gap-2">
        <div class="flex gap-1 overflow-x-auto rounded-lg bg-ink-200/70 p-1 max-w-full">
          <button
            v-for="opt in visibleFilters"
            :key="opt.value"
            type="button"
            class="shrink-0 rounded-md px-2.5 py-1 text-xs font-medium whitespace-nowrap"
            :class="statusFilter === opt.value ? 'bg-white text-ink-900 shadow-sm' : 'text-ink-600 hover:text-ink-900'"
            @click="statusFilter = opt.value; page = 1"
          >
            {{ opt.label }}<span class="ml-1 font-mono text-[10px] text-ink-400">{{ filterCounts[opt.value] }}</span>
          </button>
        </div>
        <div class="relative ml-auto w-full sm:w-64">
          <MagnifyingGlassIcon class="w-4 h-4 absolute left-2.5 top-1/2 -translate-y-1/2 text-ink-400" />
          <input v-model="search" class="input pl-8" placeholder="Cari klien atau layanan…" @input="page = 1" />
        </div>
      </div>

      <div class="md:hidden space-y-2">
        <NuxtLink v-for="s in paged" :key="s.id" :to="`/subscriptions/${s.id}`" class="panel p-3 block space-y-1">
          <div class="flex items-start justify-between gap-2">
            <div class="min-w-0">
              <div class="font-medium">{{ s.customerName }}</div>
              <div class="text-xs text-ink-500">{{ s.projectName || s.name }}</div>
            </div>
            <span class="badge shrink-0" :class="s.state.badge">{{ s.state.label }}</span>
          </div>
          <div v-if="s.service && !['none', 'active'].includes(s.service.key)" class="flex items-center gap-2 text-xs text-ink-500">
            <span class="badge" :class="SERVICE_STATUSES[s.service.key].badge">App {{ SERVICE_STATUSES[s.service.key].label.toLowerCase() }}</span>{{ serviceNote(s.service) }}
          </div>
          <div class="text-xs text-ink-600">
            <span class="font-mono tabular-nums">{{ formatIDR(s.amount) }}</span>/{{ cycleLabel(s.cycle, true) }}
            <span v-if="s.openInvoice"> · {{ s.openInvoice.number }} jatuh tempo {{ formatDate(s.openInvoice.dueDate) }}</span>
            <span v-else-if="s.nextDueDate"> · berikutnya {{ formatDate(s.nextDueDate) }}</span>
          </div>
        </NuxtLink>
        <p v-if="!total" class="panel p-6 text-center text-sm text-ink-500">Belum ada langganan. Langganan dibuat saat BAST proyek sistem, atau tambah manual.</p>
      </div>

      <div class="panel hidden md:block">
        <div class="overflow-x-auto">
          <table class="table-std">
            <thead>
              <tr>
                <th>Klien / sistem</th>
                <th>Layanan</th>
                <th>Siklus</th>
                <th class="text-right">Tarif</th>
                <th>Jatuh tempo</th>
                <th>Status</th>
                <th v-if="showService">Layanan app</th>
                <th></th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="s in paged" :key="s.id" class="cursor-pointer hover:bg-ink-50" @click="navigateTo(`/subscriptions/${s.id}`)">
                <td>
                  <NuxtLink :to="`/subscriptions/${s.id}`" class="font-medium hover:underline" @click.stop>{{ s.customerName }}</NuxtLink>
                  <div class="text-xs text-ink-500">{{ s.projectName || s.name }}</div>
                </td>
                <td class="text-sm">{{ serviceLabel(s) }}</td>
                <td class="text-sm">{{ s.cycle === 'yearly' ? 'Tahunan' : 'Bulanan' }}</td>
                <td class="num">
                  {{ formatIDR(s.amount) }}
                  <div v-if="s.scheduledChange" class="text-[11px] text-accent-700">→ {{ formatIDR(s.scheduledChange.newAmount) }} · {{ formatDate(s.scheduledChange.effectiveFrom) }}</div>
                </td>
                <td class="text-sm font-mono tabular-nums whitespace-nowrap" :class="s.state.key === 'late' ? 'text-red-600' : ''">
                  <template v-if="s.openInvoice">{{ formatDate(s.openInvoice.dueDate) }}</template>
                  <template v-else-if="s.nextDueDate">{{ formatDate(s.nextDueDate) }}</template>
                  <span v-else class="text-ink-400">—</span>
                </td>
                <td>
                  <span class="badge" :class="s.state.badge">{{ s.state.label }}</span>
                  <div v-if="s.openInvoice?.count > 1" class="text-[11px] text-red-600 mt-0.5">{{ s.openInvoice.count }} invoice belum dibayar</div>
                </td>
                <td v-if="showService">
                  <template v-if="s.service && s.service.key !== 'none'">
                    <span class="badge" :class="SERVICE_STATUSES[s.service.key].badge">{{ SERVICE_STATUSES[s.service.key].label }}</span>
                    <div class="text-[11px] text-ink-500 mt-0.5 whitespace-nowrap">{{ serviceNote(s.service) }}</div>
                  </template>
                  <span v-else class="text-xs text-ink-400">— tidak terhubung</span>
                </td>
                <td class="text-right whitespace-nowrap">
                  <NuxtLink v-if="s.state.key === 'late'" to="/subscriptions?tab=tagihan" class="text-sm font-medium text-accent-700 hover:underline" @click.stop>Tagih</NuxtLink>
                  <NuxtLink v-else-if="s.state.key === 'invoiced'" to="/subscriptions?tab=tagihan" class="text-sm text-accent-700 hover:underline" @click.stop>Lihat</NuxtLink>
                  <NuxtLink v-else :to="`/subscriptions/${s.id}`" class="text-sm text-accent-700 hover:underline" @click.stop>Detail</NuxtLink>
                </td>
              </tr>
              <tr v-if="!total">
                <td colspan="8" class="text-center text-ink-500 py-6">Belum ada langganan. Langganan dibuat saat BAST proyek sistem, atau tambah manual.</td>
              </tr>
            </tbody>
          </table>
        </div>
        <AppPagination
          v-model:page="page"
          v-model:page-size="pageSize"
          :total="total"
          :total-pages="totalPages"
          :range-start="rangeStart"
          :range-end="rangeEnd"
        />
      </div>
      <p class="text-xs text-ink-500">Otomatis: invoice dibuat H-7 dan digabung per klien, pengingat H-3 dan H+1.</p>
    </template>

    <AppModal v-if="form" title="Langganan manual" size="lg" @close="form = null">
      <form class="space-y-3" @submit.prevent="save">
        <div class="grid grid-cols-1 sm:grid-cols-2 gap-3">
          <div class="sm:col-span-2"><label class="label">Nama layanan</label><input v-model="form.name" class="input" required placeholder="Pemeliharaan sistem kasir" /></div>
          <div><label class="label">Klien</label><input v-model="form.customerName" class="input" required /></div>
          <div><label class="label">Kontak klien</label><input v-model="form.customerContact" class="input" /></div>
          <div>
            <label class="label">Siklus</label>
            <AppSelect v-model="form.cycle" :options="CYCLE_OPTIONS" />
          </div>
          <div><label class="label">Jatuh tempo pertama</label><DateInput v-model="form.anchorDate" /></div>
        </div>
        <SubscriptionItemsEditor v-model="form.items" :cycle-word="cycleLabel(form.cycle)" />
        <div><label class="label">Catatan internal</label><textarea v-model="form.notes" class="input" rows="2" /></div>
        <p class="text-xs text-ink-500">Klien dengan nama sama dan jatuh tempo sama digabung dalam satu invoice.</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="form = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving">Simpan</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
