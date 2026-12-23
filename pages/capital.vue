<script setup>
import { CheckIcon, PencilSquareIcon, PlusIcon, TrashIcon } from '@heroicons/vue/24/outline'
import { shortDate } from '~/utils/dateText.js'
import { PERIOD_OPTIONS, inPeriod } from '~/utils/period.js'

const authUser = useState('authUser')
const isAdmin = computed(() => authUser.value?.role === 'admin')
const today = todayStr()

const { data, refresh } = await useFetch('/api/capital')
const { data: machines } = await useFetch('/api/machines', { default: () => [] })
const summary = computed(() => data.value?.summary || {})

const type = ref('')
const period = ref('')
const dateFrom = ref('')
const dateTo = ref('')
const TYPES = [
  { value: 'deposit', label: 'Setoran', badge: 'bg-emerald-100 text-emerald-700', sign: '+' },
  { value: 'withdrawal', label: 'Penarikan', badge: 'bg-amber-100 text-amber-700', sign: '-' }
]
const typeOf = (t) => TYPES.find((x) => x.value === t.type) || TYPES[0]
const rows = computed(() =>
  (data.value?.transactions || [])
    .filter((t) => (!type.value || t.type === type.value) && inPeriod(t.date, period.value, { today, from: dateFrom.value, to: dateTo.value }))
    .map((t) => ({ ...t, kind: typeOf(t), title: t.notes || `${typeOf(t).label} modal`, source: t.expenseId ? 'Dari pengeluaran pribadi, ubah di Pengeluaran' : '' }))
)
const { page, pageSize, paged, total, totalPages, rangeStart, rangeEnd, reset } = usePagination(rows, 10)
watch([type, period, dateFrom, dateTo], reset)

const ownedCount = computed(() => (machines.value || []).filter((m) => m.acquisition !== 'purchased').reduce((a, m) => a + (Number(m.quantity) || 1), 0))
const cards = computed(() => {
  const s = summary.value
  return [
    { label: 'Modal disetor', value: formatIDR(s.totalDeposit), note: `${s.depositCount || 0} setoran` },
    { label: 'Ditarik', value: formatIDR(s.totalWithdrawal), note: `${s.withdrawalCount || 0} penarikan` },
    { label: 'Aset peralatan', value: formatIDR(s.equipmentAssets), note: `${ownedCount.value} alat, kelola`, onClick: () => navigateTo('/machines') },
    { label: 'Estimasi kas', value: formatIDR(s.estimatedCash), note: s.estimatedCash < 0 ? 'minus, periksa catatan' : 'per hari ini', tone: s.estimatedCash < 0 ? 'text-red-600' : 'text-green-600' }
  ]
})

const signed = (v, sign) => `${sign} ${formatIDR(v)}`
const cashRows = computed(() => {
  const s = summary.value
  return [
    { label: 'Modal bersih', value: formatIDR(s.netCapital) },
    { label: 'Penjualan diterima', value: signed(s.salesRevenue, '+') },
    ...(s.serviceRevenue ? [{ label: 'Proyek Sistem, langganan, investasi', value: signed(s.serviceRevenue, '+') }] : []),
    { label: 'Pengeluaran', value: signed(s.totalExpenses, '-') },
    ...(s.personalDraw ? [{ label: 'Penarikan yang sudah ada di pengeluaran', value: signed(s.personalDraw, '+') }] : [])
  ]
})

function rowActions(t) {
  if (!isAdmin.value || t.expenseId) return []
  return [
    { label: 'Ubah mutasi', icon: PencilSquareIcon, onClick: () => openEdit(t) },
    { label: 'Hapus mutasi', icon: TrashIcon, danger: true, onClick: () => remove(t) }
  ]
}

const showForm = ref(false)
const editing = ref(null)
const form = ref({})
const errorMsg = ref('')
const saving = ref(false)
watch(() => form.value.amount, () => (errorMsg.value = ''))

function openAdd() {
  editing.value = null
  form.value = { date: today, type: 'deposit', amount: 0, notes: '' }
  errorMsg.value = ''
  showForm.value = true
}
function openEdit(t) {
  editing.value = t
  form.value = { date: t.date, type: t.type, amount: t.amount, notes: t.notes || '' }
  errorMsg.value = ''
  showForm.value = true
}
async function save() {
  errorMsg.value = ''
  if (!(form.value.amount > 0)) {
    errorMsg.value = 'Isi jumlahnya dulu.'
    return
  }
  saving.value = true
  try {
    if (editing.value) await $fetch(`/api/capital/${editing.value.id}`, { method: 'PUT', body: form.value })
    else await $fetch('/api/capital', { method: 'POST', body: form.value })
    showForm.value = false
    await refresh()
    useToast().success(editing.value ? 'Mutasi modal diperbarui.' : 'Mutasi modal dicatat.')
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal menyimpan'
  } finally {
    saving.value = false
  }
}
async function remove(t) {
  if (!(await useConfirm().confirm(`Hapus ${t.kind.label.toLowerCase()} ${formatIDR(t.amount)} ini?`))) return
  try {
    await $fetch(`/api/capital/${t.id}`, { method: 'DELETE' })
    await refresh()
    useToast().success('Mutasi modal dihapus.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus')
  }
}
function clearFilters() {
  type.value = ''
  period.value = ''
}
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <div class="flex items-start justify-between gap-3">
      <div class="min-w-0">
        <h1 class="page-title">Modal Usaha</h1>
        <p class="mt-0.5 text-sm text-ink-500">{{ isAdmin ? 'Setoran, penarikan, dan posisi kas' : 'Hanya admin yang bisa mengubah modal' }}</p>
      </div>
      <button v-if="isAdmin" class="btn-primary shrink-0" @click="openAdd"><PlusIcon />Catat<span class="hidden sm:inline -ml-1">mutasi</span></button>
    </div>

    <StatStrip :cards="cards" />

    <div class="grid grid-cols-1 items-start gap-3 md:gap-4 xl:grid-cols-[minmax(0,1fr)_22.5rem]">
      <div class="min-w-0 space-y-3 md:space-y-4">
        <div class="grid grid-cols-2 gap-2 md:flex md:justify-end">
          <AppSelect v-model="type" class="md:w-44" :options="[{ value: '', label: 'Semua mutasi' }, ...TYPES]" aria-label="Filter jenis" />
          <AppSelect v-model="period" class="md:w-44" :options="PERIOD_OPTIONS" aria-label="Filter tanggal" />
        </div>
        <div v-if="period === 'range'" class="grid max-w-md grid-cols-2 gap-2 md:ml-auto">
          <div class="date-field"><label class="label">Dari</label><DateInput v-model="dateFrom" /></div>
          <div class="date-field"><label class="label">Sampai</label><DateInput v-model="dateTo" /></div>
        </div>

        <div v-if="!total" class="panel px-4 py-10 text-center text-sm text-ink-500">
          <p>{{ type || period ? 'Tidak ada mutasi yang cocok.' : 'Belum ada mutasi modal.' }}</p>
          <button v-if="type || period" type="button" class="link-action mt-2" @click="clearFilters">Lihat semua mutasi</button>
        </div>
        <div v-else class="panel overflow-hidden">
          <div class="hidden md:block overflow-x-auto">
            <table class="table-std table-roomy">
              <thead>
                <tr><th>Mutasi</th><th>Tanggal</th><th>Jenis</th><th class="text-right">Jumlah</th><th v-if="isAdmin"><span class="sr-only">Aksi</span></th></tr>
              </thead>
              <tbody>
                <tr v-for="t in paged" :key="t.id" class="hover:bg-ink-50/60">
                  <td class="min-w-[12rem]">
                    <p class="font-medium break-words">{{ t.title }}</p>
                    <p v-if="t.source" class="text-xs text-ink-500">{{ t.source }}</p>
                  </td>
                  <td class="whitespace-nowrap">{{ shortDate(t.date, today) }}</td>
                  <td><span class="badge" :class="t.kind.badge">{{ t.kind.label }}</span></td>
                  <td class="num font-medium">{{ signed(t.amount, t.kind.sign) }}</td>
                  <td v-if="isAdmin" class="!py-1 text-right"><RowMenu :items="rowActions(t)" :label="`Aksi untuk ${t.title}`" /></td>
                </tr>
              </tbody>
            </table>
          </div>
          <ul class="md:hidden divide-y divide-ink-200 px-4">
            <li v-for="t in paged" :key="t.id" class="flex items-start gap-3 py-3.5">
              <div class="min-w-0 flex-1">
                <p class="text-sm font-semibold break-words">{{ t.title }}</p>
                <p v-if="t.source" class="text-xs text-ink-500">{{ t.source }}</p>
                <div class="mt-1 flex min-h-5 items-center gap-1 text-xs text-ink-600">
                  {{ shortDate(t.date, today) }}<RowMenu class="-my-2" :items="rowActions(t)" :label="`Aksi untuk ${t.title}`" />
                </div>
              </div>
              <div class="shrink-0 text-right">
                <p class="text-sm font-semibold">{{ signed(t.amount, t.kind.sign) }}</p>
                <span class="badge mt-1" :class="t.kind.badge">{{ t.kind.label }}</span>
              </div>
            </li>
          </ul>
          <AppPagination v-model:page="page" v-model:page-size="pageSize" :total-pages="totalPages" :total="total" :range-start="rangeStart" :range-end="rangeEnd" />
        </div>
      </div>

      <section class="panel-dark min-w-0 p-5">
        <h2 class="panel-title !text-white">Dari mana angka kas</h2>
        <dl class="mt-3 space-y-3 text-sm">
          <div v-for="r in cashRows" :key="r.label" class="flex items-baseline justify-between gap-3">
            <dt class="min-w-0 text-ink-300">{{ r.label }}</dt><dd class="shrink-0 font-medium">{{ r.value }}</dd>
          </div>
          <div class="flex items-baseline justify-between gap-3 border-t border-ink-700 pt-3">
            <dt class="min-w-0 font-semibold">Estimasi kas</dt>
            <dd class="shrink-0 text-lg font-semibold tracking-[-0.01em]" :class="summary.estimatedCash < 0 ? 'text-red-400' : ''">{{ formatIDR(summary.estimatedCash) }}</dd>
          </div>
        </dl>
        <details v-if="summary.expensesByCategory?.length" class="mt-4 text-sm">
          <summary class="w-fit cursor-pointer font-medium text-accent-400">Rincian pengeluaran</summary>
          <dl class="mt-3 space-y-2.5">
            <div v-for="c in summary.expensesByCategory" :key="c.category" class="flex items-baseline justify-between gap-3">
              <dt class="min-w-0 text-ink-300">{{ c.name }}, {{ c.percent }}%</dt><dd class="shrink-0">{{ formatIDR(c.amount) }}</dd>
            </div>
          </dl>
        </details>
        <p class="mt-4 text-xs text-ink-300"><template v-if="summary.salesReceivable">Piutang {{ formatIDR(summary.salesReceivable) }} belum dihitung. </template>Alat yang sudah dimiliki dicatat sebagai aset, bukan kas.</p>
      </section>
    </div>

    <AppModal v-if="showForm" :title="editing ? 'Ubah mutasi modal' : 'Catat mutasi modal'" @close="showForm = false">
      <form class="space-y-4" @submit.prevent="save">
        <div>
          <span class="label">Jenis</span>
          <div class="tab-bar !w-full" role="group" aria-label="Jenis mutasi">
            <button v-for="t in TYPES" :key="t.value" type="button" class="tab flex-1 justify-center" :class="form.type === t.value ? 'tab--active' : ''" :aria-pressed="form.type === t.value" @click="form.type = t.value">{{ t.label }}</button>
          </div>
        </div>
        <div class="grid grid-cols-[minmax(0,1fr)_minmax(0,1.3fr)] gap-3 sm:grid-cols-2 sm:gap-4">
          <div class="min-w-0"><span class="label">Jumlah</span><IdrInput v-model="form.amount" required input-class="w-full" aria-label="Jumlah" /></div>
          <div class="date-field"><label class="label">Tanggal</label><DateInput v-model="form.date" required /></div>
        </div>
        <label class="block"><span class="label">Keterangan</span><input v-model="form.notes" class="input" placeholder="Opsional, misalnya modal awal" /></label>
        <p v-if="errorMsg" class="text-sm text-red-600">{{ errorMsg }}</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary max-sm:flex-1" @click="showForm = false">Batal</button>
          <button type="submit" class="btn-primary max-sm:flex-1" :disabled="saving"><CheckIcon />{{ saving ? 'Menyimpan…' : 'Simpan' }}</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
