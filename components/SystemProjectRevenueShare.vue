<script setup>
import { PlusIcon, PencilSquareIcon, CheckIcon, XMarkIcon, BanknotesIcon, WrenchScrewdriverIcon, LockClosedIcon, LockOpenIcon, UsersIcon } from '@heroicons/vue/24/outline'
import { systemCostKindLabel } from '~/utils/revenueShare.js'

// Bagi hasil dengan rekan kerja: hak rekan dari pembayaran klien yang sudah masuk,
// cadangan maintenance, dan pembayaran ke rekan (dicatat sebagai pengeluaran proyek).
const props = defineProps({ project: { type: Object, required: true } })
const emit = defineEmits(['changed', 'go'])

const r = computed(() => props.project.revenueShare)
const partner = computed(() => r.value?.partnerName || 'rekan')
const ownPercent = computed(() => (r.value ? Math.round((100 - r.value.sharePercent) * 100) / 100 : 0))
const rows = computed(() => (props.project.execution?.expenses || []).filter((e) => e.systemCostKind))

function today() {
  return new Date().toISOString().slice(0, 10)
}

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
    ? `Tutup cadangan maintenance? Sisa ${formatIDR(r.value.reserveBalance)} akan dibagi ${r.value.sharePercent}% ke ${partner.value}.`
    : 'Buka lagi cadangan maintenance? Sisa cadangan tidak lagi ikut dibagi sampai ditutup kembali.'
  if (!(await useConfirm().confirm(msg, { title: closing ? 'Tutup cadangan' : 'Buka cadangan', confirmText: closing ? 'Tutup & bagi' : 'Buka lagi', variant: 'primary' }))) return
  try {
    const { partnerName, sharePercent, reserve, reserveUntil, notes } = r.value
    await putConfig({ partnerName, sharePercent, reserve, reserveUntil, notes, reserveClosedAt: closing ? today() : null },
      closing ? 'Cadangan ditutup — sisa ikut dibagi.' : 'Cadangan dibuka lagi.')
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
    date: today(),
    amount: Math.max(r.value.partnerOwed, 0),
    description: `Bagi hasil ${partner.value} — ${props.project.name}`
  }
}
function openMaintenance() {
  costForm.value = { kind: 'maintenance', date: today(), amount: 0, description: '' }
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
    useToast().success(f.kind === 'partner_payout' ? 'Pembayaran ke rekan dicatat di Pengeluaran.' : 'Biaya maintenance dicatat.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyimpan')
  } finally {
    savingCost.value = false
  }
}
</script>

<template>
  <div class="space-y-4">
    <div v-if="!r" class="panel p-6 text-center space-y-3">
      <UsersIcon class="w-8 h-8 mx-auto text-ink-400" />
      <div>
        <div class="font-semibold">Belum ada bagi hasil</div>
        <p class="text-sm text-ink-500 max-w-xl mx-auto">
          Dikerjakan bersama rekan? Atur persentase bagian rekan &amp; cadangan maintenance. Hak rekan dihitung dari setiap
          pembayaran klien yang masuk, setelah cadangan &amp; biaya proyek disisihkan.
        </p>
      </div>
      <button type="button" class="btn-primary" @click="openConfig"><PlusIcon class="w-4 h-4" />Atur bagi hasil</button>
    </div>

    <template v-else>
      <div class="grid grid-cols-2 lg:grid-cols-4 gap-3">
        <div class="panel p-3">
          <div class="text-xs text-ink-500">Diterima dari klien</div>
          <div class="font-bold font-mono tabular-nums">{{ formatIDR(r.received) }}</div>
          <div class="text-[11px] text-ink-500">dari kontrak {{ formatIDR(r.contractValue) }}</div>
        </div>
        <div class="panel p-3">
          <div class="text-xs text-ink-500">Hak {{ partner }} s/d sekarang</div>
          <div class="font-bold font-mono tabular-nums">{{ formatIDR(r.partnerEarned) }}</div>
          <div class="text-[11px] text-ink-500">{{ r.sharePercent }}% × {{ formatIDR(Math.max(r.distributable, 0)) }}</div>
        </div>
        <div class="panel p-3">
          <div class="text-xs text-ink-500">Sudah dibayar ke {{ partner }}</div>
          <div class="font-bold font-mono tabular-nums">{{ formatIDR(r.paidOut) }}</div>
        </div>
        <div class="panel p-3" :class="r.partnerOwed > 0 ? 'ring-1 ring-amber-300 bg-amber-50/50' : ''">
          <div class="text-xs text-ink-500">{{ r.partnerOwed < 0 ? 'Lebih bayar' : 'Belum dibayar' }}</div>
          <div class="font-bold font-mono tabular-nums" :class="r.partnerOwed > 0 ? 'text-amber-700' : r.partnerOwed < 0 ? 'text-red-600' : 'text-emerald-700'">
            {{ formatIDR(Math.abs(r.partnerOwed)) }}
          </div>
          <button v-if="r.partnerOwed > 0" type="button" class="text-[11px] text-accent-700 hover:underline" @click="openPayout">Bayar sekarang</button>
          <div v-else class="text-[11px] text-ink-500">{{ r.partnerOwed < 0 ? 'diperhitungkan di termin berikutnya' : 'lunas' }}</div>
        </div>
      </div>

      <div class="grid grid-cols-1 lg:grid-cols-2 gap-4">
        <div class="panel">
          <div class="panel-header">
            <div>
              <span class="panel-title">Pembagian</span>
              <p class="text-xs text-ink-500">{{ partner }} {{ r.sharePercent }}% · kita {{ ownPercent }}%</p>
            </div>
            <button type="button" class="btn-secondary" @click="openConfig"><PencilSquareIcon class="w-4 h-4" />Atur</button>
          </div>
          <table class="table-std">
            <thead><tr><th></th><th class="text-right">S/d sekarang</th><th class="text-right">Bila lunas</th></tr></thead>
            <tbody>
              <tr><td>Pembayaran klien</td><td class="num">{{ formatIDR(r.received) }}</td><td class="num">{{ formatIDR(r.contractValue) }}</td></tr>
              <tr><td>− Cadangan maintenance</td><td class="num">{{ formatIDR(r.reserveAccrued) }}</td><td class="num">{{ formatIDR(r.reserve) }}</td></tr>
              <tr>
                <td>− Biaya proyek <button type="button" class="text-[11px] text-accent-700 hover:underline" @click="emit('go', 'biaya')">lihat</button></td>
                <td class="num">{{ formatIDR(r.projectCosts) }}</td><td class="num">{{ formatIDR(r.projectCosts) }}</td>
              </tr>
              <tr v-if="r.distributable !== r.received - r.reserveAccrued - r.projectCosts">
                <td>{{ r.reserveClosed ? '+ Sisa cadangan dibagi' : '− Kekurangan cadangan' }}</td>
                <td class="num">{{ formatIDR(r.distributable - (r.received - r.reserveAccrued - r.projectCosts)) }}</td><td class="num text-ink-400">—</td>
              </tr>
              <tr class="font-semibold bg-ink-50"><td class="px-3 py-2">Laba dibagi</td><td class="num px-3 py-2">{{ formatIDR(Math.max(r.distributable, 0)) }}</td><td class="num px-3 py-2">{{ formatIDR(r.finalDistributable) }}</td></tr>
              <tr><td>Bagian {{ partner }} ({{ r.sharePercent }}%)</td><td class="num">{{ formatIDR(r.partnerEarned) }}</td><td class="num">{{ formatIDR(r.partnerFinal) }}</td></tr>
              <tr><td>Bagian kita ({{ ownPercent }}%)</td><td class="num text-emerald-700">{{ formatIDR(r.ownEarned) }}</td><td class="num text-emerald-700">{{ formatIDR(r.ownFinal) }}</td></tr>
            </tbody>
          </table>
          <p v-if="r.notes" class="px-4 py-3 text-sm text-ink-700 whitespace-pre-line border-t border-ink-100">{{ r.notes }}</p>
        </div>

        <div class="panel">
          <div class="panel-header">
            <div>
              <span class="panel-title">Cadangan maintenance</span>
              <p class="text-xs text-ink-500">
                {{ formatIDR(r.reserve) }}<template v-if="r.reserveUntil"> · s/d {{ formatDate(r.reserveUntil) }}</template>
                <template v-if="r.reserveClosed"> · ditutup {{ formatDate(r.reserveClosedAt) }}</template>
              </p>
            </div>
            <button v-if="r.reserve > 0" type="button" class="btn-secondary" @click="toggleReserve">
              <component :is="r.reserveClosed ? LockOpenIcon : LockClosedIcon" class="w-4 h-4" />{{ r.reserveClosed ? 'Buka lagi' : 'Tutup & bagi sisa' }}
            </button>
          </div>
          <div class="p-4 space-y-3">
            <div class="grid grid-cols-3 gap-3 text-sm">
              <div><div class="text-[11px] text-ink-500">Terkumpul</div><div class="font-semibold font-mono tabular-nums">{{ formatIDR(r.reserveAccrued) }}</div></div>
              <div><div class="text-[11px] text-ink-500">Terpakai</div><div class="font-semibold font-mono tabular-nums">{{ formatIDR(r.maintenanceSpent) }}</div></div>
              <div>
                <div class="text-[11px] text-ink-500">Sisa</div>
                <div class="font-semibold font-mono tabular-nums" :class="r.reserveBalance < 0 ? 'text-red-600' : 'text-emerald-700'">{{ formatIDR(r.reserveBalance) }}</div>
              </div>
            </div>
            <div class="h-2 rounded-full bg-ink-100 overflow-hidden">
              <div class="h-full" :class="r.reserveBalance < 0 ? 'bg-red-500' : 'bg-teal-600'" :style="{ width: `${r.reserveAccrued > 0 ? Math.min((r.maintenanceSpent / r.reserveAccrued) * 100, 100) : 0}%` }" />
            </div>
            <p class="text-xs text-ink-500">
              Cadangan terkumpul sesuai pembayaran klien ({{ r.contractValue ? Math.round((r.reserve / r.contractValue) * 1000) / 10 : 0 }}% tiap termin).
              Kekurangan langsung ditanggung bersama; sisa dibagi saat cadangan ditutup.
            </p>
            <button type="button" class="btn-secondary" @click="openMaintenance"><WrenchScrewdriverIcon class="w-4 h-4" />Catat biaya maintenance</button>
          </div>
        </div>
      </div>

      <div class="panel">
        <div class="panel-header">
          <div>
            <span class="panel-title">Riwayat</span>
            <p class="text-xs text-ink-500">Pembayaran ke rekan &amp; biaya maintenance — tercatat di Pengeluaran.</p>
          </div>
          <button type="button" class="btn-primary shrink-0 whitespace-nowrap" @click="openPayout"><BanknotesIcon class="w-4 h-4" />Bayar<span class="hidden sm:inline">&nbsp;ke {{ partner }}</span></button>
        </div>
        <div class="overflow-x-auto">
          <table class="table-std">
            <thead><tr><th>Tanggal</th><th>Jenis</th><th>Keterangan</th><th class="text-right">Jumlah</th></tr></thead>
            <tbody>
              <tr v-for="e in rows" :key="e.id">
                <td class="whitespace-nowrap">{{ formatDate(e.date) }}</td>
                <td>
                  <span class="badge" :class="e.systemCostKind === 'partner_payout' ? 'bg-violet-50 text-violet-700' : 'bg-amber-50 text-amber-700'">{{ systemCostKindLabel(e.systemCostKind) }}</span>
                </td>
                <td>{{ e.description }}</td>
                <td class="num">{{ formatIDR(e.amount) }}</td>
              </tr>
              <tr v-if="!rows.length"><td colspan="4" class="text-center text-ink-500 py-6">Belum ada pembayaran ke rekan atau biaya maintenance.</td></tr>
            </tbody>
          </table>
        </div>
      </div>
    </template>

    <AppModal v-if="configForm" title="Bagi hasil dengan rekan" @close="configForm = null">
      <form class="space-y-3" @submit.prevent="saveConfig">
        <div class="grid grid-cols-1 sm:grid-cols-2 gap-3">
          <div><label class="label">Nama rekan</label><input v-model="configForm.partnerName" class="input" required placeholder="mis. Budi" /></div>
          <div>
            <label class="label">Bagian rekan (%)</label>
            <input v-model.number="configForm.sharePercent" type="number" min="0" max="100" step="0.5" class="input text-right" required />
          </div>
          <div>
            <label class="label">Cadangan maintenance</label>
            <IdrInput v-model="configForm.reserve" />
          </div>
          <div><label class="label">Pemeliharaan s/d (opsional)</label><DateInput v-model="configForm.reserveUntil" /></div>
        </div>
        <div>
          <label class="label">Catatan kesepakatan (opsional)</label>
          <textarea v-model="configForm.notes" class="input" rows="2" placeholder="mis. Jam kerja maintenance tidak dibayar dari cadangan, hanya biaya server & pihak ketiga." />
        </div>
        <div v-if="configPreview" class="rounded-panel bg-ink-50 p-3 text-xs space-y-1">
          <div class="text-ink-500">Bila kontrak lunas &amp; cadangan habis terpakai:</div>
          <div class="flex justify-between"><span>Laba dibagi</span><span class="font-mono tabular-nums">{{ formatIDR(configPreview.dist) }}</span></div>
          <div class="flex justify-between"><span>Bagian {{ configForm.partnerName || 'rekan' }}</span><span class="font-mono tabular-nums">{{ formatIDR(configPreview.partnerPart) }}</span></div>
          <div class="flex justify-between font-semibold"><span>Bagian kita</span><span class="font-mono tabular-nums">{{ formatIDR(configPreview.own) }}</span></div>
        </div>
        <div class="flex items-center gap-2">
          <button v-if="r" type="button" class="btn-secondary text-red-600 mr-auto" @click="removeConfig">Hapus</button>
          <div class="flex gap-2 ml-auto">
            <button type="button" class="btn-secondary" @click="configForm = null"><XMarkIcon class="w-4 h-4" />Batal</button>
            <button type="submit" class="btn-primary" :disabled="savingConfig"><CheckIcon class="w-4 h-4" />Simpan</button>
          </div>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="costForm" :title="costForm.kind === 'partner_payout' ? `Bayar bagian ${partner}` : 'Catat biaya maintenance'" @close="costForm = null">
      <form class="space-y-3" @submit.prevent="saveCost">
        <div class="grid grid-cols-1 sm:grid-cols-2 gap-3">
          <div><label class="label">Tanggal</label><DateInput v-model="costForm.date" required /></div>
          <div><label class="label">Jumlah</label><IdrInput v-model="costForm.amount" required /></div>
        </div>
        <div>
          <label class="label">Keterangan</label>
          <input v-model="costForm.description" class="input" required :placeholder="costForm.kind === 'maintenance' ? 'mis. Perpanjang VPS 3 bulan' : ''" />
        </div>
        <p v-if="costForm.kind === 'partner_payout'" class="text-xs text-ink-500">
          Belum dibayar saat ini {{ formatIDR(Math.max(r.partnerOwed, 0)) }}. Tercatat di Pengeluaran kategori "Bagi hasil rekan".
        </p>
        <p v-else class="text-xs text-ink-500">Diambil dari cadangan (sisa {{ formatIDR(r.reserveBalance) }}). Tercatat di Pengeluaran.</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="costForm = null"><XMarkIcon class="w-4 h-4" />Batal</button>
          <button type="submit" class="btn-primary" :disabled="savingCost || !costForm.amount"><CheckIcon class="w-4 h-4" />Simpan</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
