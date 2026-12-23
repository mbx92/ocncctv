<script setup>
import { PlusIcon, CheckIcon, BanknotesIcon } from '@heroicons/vue/24/outline'
import { systemCostKindLabel } from '~/utils/revenueShare.js'
import { shortDate } from '~/utils/dateText.js'

// Bagi hasil dengan rekan kerja: hak rekan dari pembayaran klien yang sudah masuk,
// cadangan maintenance, dan pembayaran ke rekan (dicatat sebagai pengeluaran proyek).
const props = defineProps({ project: { type: Object, required: true }, today: { type: String, required: true } })
const emit = defineEmits(['changed', 'go'])

const r = computed(() => props.project.revenueShare)
const partner = computed(() => r.value?.partnerName || 'rekan')
const ownPercent = computed(() => (r.value ? Math.round((100 - r.value.sharePercent) * 100) / 100 : 0))
const rows = computed(() => (props.project.execution?.expenses || []).filter((e) => e.systemCostKind))

// ---------- Pengaturan ----------
const configForm = ref(null)
const savingConfig = ref(false)
function openConfig() {
  const c = r.value
  configForm.value = {
    partnerName: c?.partnerName || '',
    sharePercent: c?.sharePercent ?? 50,
    reserve: c?.reserve ?? 0,
    reserveUntil: c?.reserveUntil || '',
    reserveClosedAt: c?.reserveClosedAt || null,
    notes: c?.notes || ''
  }
}
async function putConfig(revenueShare, message) {
  await $fetch(`/api/system-projects/${props.project.id}`, { method: 'PUT', body: { revenueShare } })
  emit('changed')
  useToast().success(message)
}
async function saveConfig() {
  savingConfig.value = true
  try {
    await putConfig(configForm.value, 'Pengaturan bagi hasil disimpan.')
    configForm.value = null
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyimpan')
  } finally {
    savingConfig.value = false
  }
}
async function removeConfig() {
  if (!(await useConfirm().confirm('Hapus pengaturan bagi hasil? Catatan pembayaran ke rekan tetap ada di Pengeluaran.', { title: 'Hapus bagi hasil' }))) return
  try {
    await putConfig(null, 'Bagi hasil dihapus.')
    configForm.value = null
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus')
  }
}
const configPreview = computed(() => {
  const f = configForm.value
  const s = props.project.execution?.summary
  if (!f || !s) return null
  const pct = Math.min(Math.max(Number(f.sharePercent) || 0, 0), 100)
  const dist = Math.max(s.contractValue - (Number(f.reserve) || 0) - (r.value?.projectCosts ?? s.expenseTotal), 0)
  const partnerPart = Math.round((dist * pct) / 100)
  return { dist, partnerPart, own: dist - partnerPart }
})

// ---------- Tutup / buka cadangan ----------
async function toggleReserve() {
  const closing = !r.value.reserveClosedAt
  const msg = closing
    ? `Tutup cadangan pemeliharaan? Sisa ${formatIDR(r.value.reserveBalance)} akan dibagi ${r.value.sharePercent}% ke ${partner.value}.`
    : 'Buka lagi cadangan pemeliharaan? Sisa cadangan tidak lagi ikut dibagi sampai ditutup kembali.'
  if (!(await useConfirm().confirm(msg, { title: closing ? 'Tutup cadangan' : 'Buka cadangan', confirmText: closing ? 'Tutup dan bagi' : 'Buka lagi', variant: 'primary' }))) return
  try {
    const { partnerName, sharePercent, reserve, reserveUntil, notes } = r.value
    await putConfig({ partnerName, sharePercent, reserve, reserveUntil, notes, reserveClosedAt: closing ? props.today : null },
      closing ? 'Cadangan ditutup, sisa ikut dibagi.' : 'Cadangan dibuka lagi.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyimpan')
  }
}

// ---------- Bayar ke rekan / biaya maintenance ----------
const costForm = ref(null)
const savingCost = ref(false)
function openPayout() {
  costForm.value = {
    kind: 'partner_payout',
    date: props.today,
    amount: Math.max(r.value.partnerOwed, 0),
    description: `Bagi hasil ${partner.value}, ${props.project.name}`
  }
}
function openMaintenance() {
  costForm.value = { kind: 'maintenance', date: props.today, amount: 0, description: '' }
}
async function saveCost() {
  savingCost.value = true
  try {
    const f = costForm.value
    await $fetch('/api/expenses', {
      method: 'POST',
      body: {
        date: f.date,
        amount: f.amount,
        description: f.description,
        category: f.kind === 'partner_payout' ? 'partner_share' : 'other',
        systemProjectId: props.project.id,
        systemCostKind: f.kind
      }
    })
    costForm.value = null
    emit('changed')
    useToast().success(f.kind === 'partner_payout' ? 'Pembayaran ke rekan dicatat di Pengeluaran.' : 'Biaya pemeliharaan dicatat.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyimpan')
  } finally {
    savingCost.value = false
  }
}

const owedStatus = computed(() => {
  const owed = r.value?.partnerOwed || 0
  if (owed > 0) return { label: r.value.paidOut ? 'Kurang bayar' : 'Belum dibayar', badge: 'bg-amber-100 text-amber-700' }
  if (owed < 0) return { label: 'Lebih bayar', badge: 'bg-red-100 text-red-700' }
  return r.value?.partnerEarned ? { label: 'Lunas', badge: 'bg-emerald-100 text-emerald-700' } : { label: 'Belum ada hak', badge: 'bg-ink-100 text-ink-600' }
})
// Penyesuaian cadangan yang ikut masuk hitungan sampai sekarang.
const reserveAdjust = computed(() => (r.value ? r.value.distributable - (r.value.received - r.value.reserveAccrued - r.value.projectCosts) : 0))
const split = computed(() => (!r.value ? [] : [
  { label: 'Pembayaran klien', now: r.value.received, full: r.value.contractValue },
  { label: 'Dikurangi cadangan', now: -r.value.reserveAccrued, full: -r.value.reserve },
  { label: 'Dikurangi biaya proyek', now: -r.value.projectCosts, full: -r.value.projectCosts, link: true },
  reserveAdjust.value && { label: r.value.reserveClosed ? 'Sisa cadangan dibagi' : 'Kekurangan cadangan', now: reserveAdjust.value, full: null },
  { label: 'Laba dibagi', now: Math.max(r.value.distributable, 0), full: r.value.finalDistributable, bold: true }
].filter(Boolean)))
const money = (n) => (n == null ? '–' : n < 0 ? `-${formatIDR(-n)}` : formatIDR(n))
const kindBadge = (k) => (k === 'partner_payout' ? 'bg-violet-100 text-violet-700' : 'bg-amber-100 text-amber-700')
</script>


<template>
  <div>
    <section v-if="!r" class="panel px-4 py-10 text-center">
      <h2 class="panel-title">Belum ada bagi hasil</h2>
      <p class="mx-auto mt-2 max-w-lg text-sm text-ink-500">Dikerjakan bersama rekan? Atur persentase bagiannya dan cadangan pemeliharaan. Hak rekan dihitung dari setiap pembayaran klien yang masuk.</p>
      <button type="button" class="btn-primary mt-4" @click="openConfig"><PlusIcon />Atur bagi hasil</button>
    </section>

    <div v-else class="grid grid-cols-1 lg:grid-cols-3 gap-3 md:gap-4 items-start">
      <div class="lg:col-span-2 space-y-3 md:space-y-4 min-w-0">
        <div class="panel overflow-hidden">
          <table class="hidden md:table table-std table-roomy">
            <thead><tr><th>Penerima</th><th>Porsi</th><th>Status</th><th class="text-right">Sampai sekarang</th><th class="text-right !pr-6">Bila lunas</th></tr></thead>
            <tbody>
              <tr>
                <td><span class="font-medium">Kas usaha</span><p class="text-xs text-ink-500">Bagian kita</p></td><td>{{ formatNumber(ownPercent, ownPercent % 1 ? 1 : 0) }}%</td>
                <td><span class="badge bg-accent-100 text-accent-700">Masuk kas</span></td><td class="num font-medium">{{ formatIDR(r.ownEarned) }}</td><td class="num !pr-6">{{ formatIDR(r.ownFinal) }}</td>
              </tr>
              <tr>
                <td><span class="font-medium">{{ partner }}</span><p class="text-xs text-ink-500">Sudah dibayar {{ formatIDR(r.paidOut) }}</p></td><td>{{ formatNumber(r.sharePercent, r.sharePercent % 1 ? 1 : 0) }}%</td>
                <td><span class="badge" :class="owedStatus.badge">{{ owedStatus.label }}</span></td><td class="num font-medium">{{ formatIDR(r.partnerEarned) }}</td><td class="num !pr-6">{{ formatIDR(r.partnerFinal) }}</td>
              </tr>
            </tbody>
          </table>
          <ul class="md:hidden divide-y divide-ink-200 px-4">
            <li v-for="x in [{ name: 'Kas usaha', pct: ownPercent, amount: r.ownEarned, full: r.ownFinal, badge: 'bg-accent-100 text-accent-700', label: 'Masuk kas' }, { name: partner, pct: r.sharePercent, amount: r.partnerEarned, full: r.partnerFinal, ...owedStatus }]" :key="x.label" class="py-3.5">
              <div class="flex items-start justify-between gap-3">
                <div class="min-w-0"><p class="text-sm font-semibold break-words">{{ x.name }}</p><p class="text-xs text-ink-500">{{ formatNumber(x.pct, x.pct % 1 ? 1 : 0) }}% dari laba</p></div>
                <div class="shrink-0 text-right"><p class="text-sm font-medium">{{ formatIDR(x.amount) }}</p><span class="badge mt-1" :class="x.badge">{{ x.label }}</span></div>
              </div>
              <p class="mt-1.5 text-xs text-ink-600">Bila kontrak lunas {{ formatIDR(x.full) }}</p>
            </li>
          </ul>
        </div>

        <section class="panel p-4 md:p-6">
          <h2 class="panel-title">Cara menghitung</h2>
          <div class="mt-3 grid grid-cols-[1fr_auto_auto] gap-x-4 sm:gap-x-8 gap-y-2.5 text-sm">
            <span /><span class="text-right text-xs text-ink-500">Sampai sekarang</span><span class="text-right text-xs text-ink-500">Bila lunas</span>
            <template v-for="row in split" :key="row.label">
              <span :class="row.bold ? 'font-semibold' : 'text-ink-500'">{{ row.label }} <button v-if="row.link" type="button" class="link-action !text-xs" @click="emit('go', 'biaya')">Lihat</button></span>
              <span class="text-right whitespace-nowrap" :class="row.bold ? 'font-semibold' : 'font-medium'">{{ money(row.now) }}</span>
              <span class="text-right whitespace-nowrap" :class="row.bold ? 'font-semibold' : 'text-ink-600'">{{ money(row.full) }}</span>
            </template>
          </div>
          <p v-if="r.notes" class="mt-4 border-t border-ink-200 pt-3 text-sm text-ink-600 whitespace-pre-line break-words">{{ r.notes }}</p>
        </section>

        <section class="panel p-4 md:p-6">
          <h2 class="panel-title">Riwayat</h2>
          <ul v-if="rows.length" class="mt-1 divide-y divide-ink-200">
            <li v-for="e in rows" :key="e.id" class="flex items-start justify-between gap-3 py-3">
              <div class="min-w-0"><p class="text-sm font-semibold break-words">{{ e.description }}</p><p class="text-xs text-ink-500">{{ shortDate(e.date, today) }}</p></div>
              <div class="shrink-0 text-right"><p class="text-sm font-medium">{{ formatIDR(e.amount) }}</p><span class="badge mt-1" :class="kindBadge(e.systemCostKind)">{{ systemCostKindLabel(e.systemCostKind) }}</span></div>
            </li>
          </ul>
          <p v-else class="mt-2 text-sm text-ink-500">Belum ada pembayaran ke rekan atau biaya pemeliharaan.</p>
          <p class="mt-2 text-xs text-ink-500">Semua catatan di sini juga masuk Pengeluaran.</p>
        </section>
      </div>

      <div class="space-y-3 md:space-y-4 min-w-0">
        <section class="panel-dark p-4 md:p-6">
          <div class="flex items-center justify-between gap-3">
            <h2 class="text-[1.0625rem] leading-6 font-semibold tracking-[-0.01em]">Hak {{ partner }}</h2>
            <button type="button" class="text-sm font-medium text-accent-400 hover:text-accent-300" @click="openConfig">Atur</button>
          </div>
          <dl class="mt-3 space-y-2.5 text-sm">
            <div class="flex justify-between gap-3"><dt class="text-ink-300">{{ formatNumber(r.sharePercent, r.sharePercent % 1 ? 1 : 0) }}% dari {{ formatIDR(Math.max(r.distributable, 0)) }}</dt><dd class="font-medium">{{ formatIDR(r.partnerEarned) }}</dd></div>
            <div class="flex justify-between gap-3"><dt class="text-ink-300">Sudah dibayar</dt><dd class="font-medium">{{ formatIDR(r.paidOut) }}</dd></div>
            <div class="flex justify-between gap-3"><dt class="text-ink-300">{{ r.partnerOwed < 0 ? 'Lebih bayar' : 'Belum dibayar' }}</dt><dd class="font-medium">{{ formatIDR(Math.abs(r.partnerOwed)) }}</dd></div>
          </dl>
          <button type="button" class="btn-primary mt-4" @click="openPayout"><BanknotesIcon />Bayar {{ partner }}</button>
        </section>
        <p v-if="r.partnerOwed < 0" class="note-box bg-amber-100 text-amber-700">Kelebihan bayar diperhitungkan di termin berikutnya.</p>

        <section class="panel p-4 md:p-6">
          <div class="flex items-center justify-between gap-3">
            <h2 class="panel-title">Cadangan pemeliharaan</h2>
            <button v-if="r.reserve > 0" type="button" class="link-action" @click="toggleReserve">{{ r.reserveClosed ? 'Buka lagi' : 'Tutup' }}</button>
          </div>
          <dl class="mt-3 space-y-2.5 text-sm">
            <div class="flex justify-between gap-3"><dt class="text-ink-500">Terkumpul</dt><dd class="font-medium">{{ formatIDR(r.reserveAccrued) }}</dd></div>
            <div class="flex justify-between gap-3"><dt class="text-ink-500">Terpakai</dt><dd class="font-medium">{{ formatIDR(r.maintenanceSpent) }}</dd></div>
            <div class="flex justify-between gap-3"><dt class="text-ink-500">Sisa</dt><dd class="font-medium" :class="r.reserveBalance < 0 ? 'text-red-600' : ''">{{ money(r.reserveBalance) }}</dd></div>
          </dl>
          <p class="mt-3 text-xs text-ink-500">Rencana {{ formatIDR(r.reserve) }}<template v-if="r.reserveUntil"> sampai {{ formatDate(r.reserveUntil) }}</template><template v-if="r.reserveClosed">, ditutup {{ formatDate(r.reserveClosedAt) }}</template>. Disisihkan {{ r.contractValue ? formatNumber((r.reserve / r.contractValue) * 100, 1) : 0 }}% dari tiap pembayaran klien. Kekurangan ditanggung bersama, sisa dibagi saat cadangan ditutup.</p>
          <button type="button" class="btn-secondary mt-4" @click="openMaintenance"><PlusIcon />Catat biaya</button>
        </section>
      </div>
    </div>

    <AppModal v-if="configForm" title="Bagi hasil dengan rekan" :subtitle="`${project.name}, ${project.customerName}`" @close="configForm = null">
      <form class="space-y-4" @submit.prevent="saveConfig">
        <div class="grid grid-cols-2 gap-4">
          <label class="block min-w-0"><span class="label">Nama rekan</span><input v-model="configForm.partnerName" class="input" required /></label>
          <label class="block min-w-0"><span class="label">Bagian rekan</span><span class="unit-input"><input v-model.number="configForm.sharePercent" type="number" min="0" max="100" step="0.5" required /><span>%</span></span></label>
          <label class="block min-w-0"><span class="label">Cadangan pemeliharaan</span><IdrInput v-model="configForm.reserve" /></label>
          <div class="date-field min-w-0"><span class="label">Pemeliharaan sampai</span><DateInput v-model="configForm.reserveUntil" placeholder="Opsional" /></div>
        </div>
        <label class="block"><span class="label">Catatan kesepakatan</span><textarea v-model="configForm.notes" class="input" rows="2" placeholder="Cadangan hanya untuk biaya server dan pihak ketiga" /></label>
        <div v-if="configPreview">
          <dl class="sum-box">
            <div><dt>Laba dibagi</dt><dd>{{ formatIDR(configPreview.dist) }}</dd></div>
            <div><dt>Bagian {{ configForm.partnerName || 'rekan' }}</dt><dd>{{ formatIDR(configPreview.partnerPart) }}</dd></div>
            <div class="sum-box__total"><dt>Bagian kita</dt><dd>{{ formatIDR(configPreview.own) }}</dd></div>
          </dl>
          <p class="mt-2 text-xs text-ink-500">Perkiraan bila kontrak lunas dan cadangan habis terpakai.</p>
        </div>
        <div class="flex items-center justify-end gap-2">
          <button v-if="r" type="button" class="mr-auto text-sm font-medium text-red-600 hover:text-red-700" @click="removeConfig">Hapus</button>
          <button type="button" class="btn-secondary" @click="configForm = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="savingConfig"><CheckIcon />Simpan</button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="costForm" :title="costForm.kind === 'partner_payout' ? `Bayar bagian ${partner}` : 'Biaya pemeliharaan'" :subtitle="`${project.name}, ${project.customerName}`" @close="costForm = null">
      <form class="space-y-4" @submit.prevent="saveCost">
        <div class="grid grid-cols-2 gap-4">
          <div class="date-field min-w-0"><span class="label">Tanggal</span><DateInput v-model="costForm.date" required /></div>
          <label class="block min-w-0"><span class="label">Jumlah</span><IdrInput v-model="costForm.amount" required /></label>
        </div>
        <label class="block"><span class="label">Keterangan</span><input v-model="costForm.description" class="input" required :placeholder="costForm.kind === 'maintenance' ? 'Perpanjang server 3 bulan' : ''" /></label>
        <p class="note-box bg-accent-100 text-accent-700">
          <template v-if="costForm.kind === 'partner_payout'">Belum dibayar {{ formatIDR(Math.max(r.partnerOwed, 0)) }}. Tercatat di Pengeluaran, kategori Bagi hasil rekan.</template>
          <template v-else>Diambil dari cadangan, sisa {{ money(r.reserveBalance) }}. Tercatat di Pengeluaran.</template>
        </p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="costForm = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="savingCost || !costForm.amount"><CheckIcon />Simpan</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
