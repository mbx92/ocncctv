<script setup>
import { PlusIcon, BoltIcon, MagnifyingGlassIcon } from '@heroicons/vue/24/outline'
import { SUBSCRIPTION_STATUSES, cycleLabel, monthlyEquivalent } from '~/utils/subscriptions.js'

useHead({ title: 'Langganan' })

const route = useRoute()
const router = useRouter()
const tab = computed({
  get: () => (route.query.tab === 'tagihan' ? 'tagihan' : 'langganan'),
  set: (v) => router.replace({ query: { ...route.query, tab: v } })
})

const { data: subs, refresh } = await useFetch('/api/subscriptions', { default: () => [] })
const invoicesRef = ref(null)

const today = new Date().toISOString().slice(0, 10)
const kpis = computed(() => {
  const active = (subs.value || []).filter((s) => s.status === 'active')
  const soon = active.filter((s) => s.nextDueDate && s.nextDueDate <= addDays(today, 30))
  return {
    activeCount: active.length,
    mrr: active.reduce((sum, s) => sum + monthlyEquivalent(s.amount, s.cycle), 0),
    mrrCost: active.reduce((sum, s) => sum + monthlyEquivalent(s.cost, s.cycle), 0),
    dueSoon: soon.length,
    dueSoonValue: soon.reduce((sum, s) => sum + s.amount, 0),
    reviews: active.filter((s) => s.review && s.review.reviewDate <= today).length
  }
})

function addDays(ymd, days) {
  const d = new Date(`${ymd}T00:00:00Z`)
  d.setUTCDate(d.getUTCDate() + days)
  return d.toISOString().slice(0, 10)
}

const statusFilter = ref('active')
const search = ref('')
const filtered = computed(() => {
  const q = search.value.trim().toLowerCase()
  return (subs.value || []).filter((s) => {
    if (statusFilter.value !== 'all' && s.status !== statusFilter.value) return false
    if (q && !`${s.name} ${s.customerName} ${s.projectName || ''}`.toLowerCase().includes(q)) return false
    return true
  })
})
const { page, pageSize, paged, total, totalPages, rangeStart, rangeEnd } = usePagination(filtered)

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
    <div class="flex items-center justify-between gap-2 flex-wrap">
      <div>
        <h1 class="text-xl font-bold">Langganan</h1>
        <p class="text-sm text-ink-500">Biaya berulang klien: jatuh tempo ikut tanggal BAST, invoice otomatis H-7 & digabung per klien.</p>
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
      <div class="panel p-3">
        <div class="text-xs text-ink-500">Pendapatan berulang / bulan</div>
        <div class="text-lg font-bold font-mono tabular-nums">{{ formatIDR(kpis.mrr) }}</div>
        <div class="text-xs text-ink-400">margin {{ formatIDR(kpis.mrr - kpis.mrrCost) }}</div>
      </div>
      <div class="panel p-3">
        <div class="text-xs text-ink-500">Langganan aktif</div>
        <div class="text-lg font-bold font-mono tabular-nums">{{ kpis.activeCount }}</div>
      </div>
      <div class="panel p-3">
        <div class="text-xs text-ink-500">Jatuh tempo 30 hari</div>
        <div class="text-lg font-bold font-mono tabular-nums">{{ formatIDR(kpis.dueSoonValue) }}</div>
        <div class="text-xs text-ink-400">{{ kpis.dueSoon }} langganan</div>
      </div>
      <div class="panel p-3">
        <div class="text-xs text-ink-500">Perlu review tarif</div>
        <div class="text-lg font-bold font-mono tabular-nums" :class="kpis.reviews ? 'text-amber-600' : ''">{{ kpis.reviews }}</div>
        <div class="text-xs text-ink-400">H-45 ulang tahun kontrak</div>
      </div>
    </div>

    <div class="flex gap-1 border-b border-ink-200">
      <button
        v-for="t in [{ id: 'langganan', label: 'Langganan' }, { id: 'tagihan', label: 'Tagihan' }]"
        :key="t.id"
        type="button"
        class="px-3 py-2 text-sm border-b-2 -mb-px"
        :class="tab === t.id ? 'border-accent-600 text-accent-700 font-medium' : 'border-transparent text-ink-500 hover:text-ink-800'"
        @click="tab = t.id"
      >
        {{ t.label }}
      </button>
    </div>

    <SubscriptionInvoices v-if="tab === 'tagihan'" ref="invoicesRef" @changed="refresh" />

    <template v-else>
      <div class="flex flex-wrap items-center gap-2">
        <button
          v-for="opt in [{ value: 'active', label: 'Aktif' }, { value: 'paused', label: 'Dijeda' }, { value: 'ended', label: 'Berakhir' }, { value: 'all', label: 'Semua' }]"
          :key="opt.value"
          type="button"
          class="px-3 py-1 rounded-full text-xs font-medium border"
          :class="statusFilter === opt.value ? 'bg-ink-900 text-white border-ink-900' : 'bg-white text-ink-600 border-ink-200 hover:border-ink-400'"
          @click="statusFilter = opt.value; page = 1"
        >
          {{ opt.label }}
        </button>
        <div class="relative ml-auto w-full sm:w-64">
          <MagnifyingGlassIcon class="w-4 h-4 absolute left-2.5 top-1/2 -translate-y-1/2 text-ink-400" />
          <input v-model="search" class="input pl-8" placeholder="Cari layanan, klien…" @input="page = 1" />
        </div>
      </div>

      <div class="md:hidden space-y-2">
        <NuxtLink v-for="s in paged" :key="s.id" :to="`/subscriptions/${s.id}`" class="panel p-3 block space-y-1">
          <div class="flex items-start justify-between gap-2">
            <div class="font-medium">{{ s.name }}</div>
            <span class="badge shrink-0" :class="SUBSCRIPTION_STATUSES[s.status]?.badge">{{ SUBSCRIPTION_STATUSES[s.status]?.label }}</span>
          </div>
          <div class="text-xs text-ink-500">{{ s.customerName }}</div>
          <div class="text-xs text-ink-600">
            <span class="num">{{ formatIDR(s.amount) }}</span>/{{ cycleLabel(s.cycle, true) }}
            <span v-if="s.nextDueDate"> · berikutnya {{ formatDate(s.nextDueDate) }}</span>
          </div>
        </NuxtLink>
        <p v-if="!total" class="panel p-6 text-center text-sm text-ink-500">Belum ada langganan. Langganan dibuat saat BAST proyek sistem, atau tambah manual.</p>
      </div>

      <div class="panel hidden md:block">
        <div class="overflow-x-auto">
          <table class="table-std">
            <thead>
              <tr>
                <th>Layanan</th>
                <th>Siklus</th>
                <th class="text-right">Tarif</th>
                <th>Jatuh tempo berikutnya</th>
                <th>Review tarif</th>
                <th>Status</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="s in paged" :key="s.id">
                <td>
                  <NuxtLink :to="`/subscriptions/${s.id}`" class="font-medium hover:underline">{{ s.name }}</NuxtLink>
                  <div class="text-xs text-ink-500">{{ s.customerName }}<span v-if="s.projectName"> · {{ s.projectName }}</span></div>
                </td>
                <td class="text-sm">Per {{ cycleLabel(s.cycle) }}<div class="text-xs text-ink-500">mulai {{ formatDate(s.anchorDate) }}</div></td>
                <td class="num">
                  {{ formatIDR(s.amount) }}
                  <div v-if="s.scheduledChange" class="text-xs text-amber-700">→ {{ formatIDR(s.scheduledChange.newAmount) }} mulai {{ formatDate(s.scheduledChange.effectiveFrom) }}</div>
                </td>
                <td class="text-sm">{{ s.nextDueDate ? formatDate(s.nextDueDate) : '—' }}</td>
                <td class="text-sm">
                  <template v-if="s.review">
                    <span :class="s.review.reviewDate <= today ? 'text-amber-700 font-medium' : 'text-ink-600'">{{ formatDate(s.review.reviewDate) }}</span>
                    <div class="text-xs text-ink-500">ulang tahun {{ formatDate(s.review.anniversary) }}</div>
                  </template>
                  <span v-else class="text-ink-400">—</span>
                </td>
                <td><span class="badge" :class="SUBSCRIPTION_STATUSES[s.status]?.badge">{{ SUBSCRIPTION_STATUSES[s.status]?.label }}</span></td>
              </tr>
              <tr v-if="!total">
                <td colspan="6" class="text-center text-ink-500 py-6">Belum ada langganan. Langganan dibuat saat BAST proyek sistem, atau tambah manual.</td>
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
    </template>

    <AppModal v-if="form" title="Langganan manual" size="lg" @close="form = null">
      <form class="space-y-3" @submit.prevent="save">
        <div class="grid grid-cols-1 sm:grid-cols-2 gap-3">
          <div class="sm:col-span-2"><label class="label">Nama layanan</label><input v-model="form.name" class="input" required placeholder="Pemeliharaan sistem kasir" /></div>
          <div><label class="label">Klien</label><input v-model="form.customerName" class="input" required /></div>
          <div><label class="label">Kontak klien</label><input v-model="form.customerContact" class="input" /></div>
          <div>
            <label class="label">Siklus</label>
            <select v-model="form.cycle" class="input">
              <option value="monthly">Bulanan</option>
              <option value="yearly">Tahunan</option>
            </select>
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
