<script setup>
import { PlusIcon, PencilSquareIcon, TrashIcon, CheckIcon, XMarkIcon, ArrowTopRightOnSquareIcon, DocumentTextIcon, CalculatorIcon } from '@heroicons/vue/24/outline'
import {
  RETURN_KINDS, returnKindLabel, SHARE_BASES, HOSTING_OPTIONS, DEFAULT_SCHEME,
  normalizeScheme, schemeText, schemePayment, buyoutPrice
} from '~/utils/systemInvestment.js'

// Ringkasan proyek investasi: modal (biaya kas + nilai kerja tim), hasil dari partner,
// balik modal, skema kesepakatan, dan daftar setoran.
const props = defineProps({ project: { type: Object, required: true } })
const emit = defineEmits(['changed', 'edit', 'go'])

const s = computed(() => props.project.investment?.summary || {})
const returns = computed(() => props.project.investment?.returns || [])
const isAdmin = computed(() => useState('authUser').value?.role === 'admin')

const form = ref(null)
const saving = ref(false)

function today() {
  return new Date().toISOString().slice(0, 10)
}
// Skema tersimpan (isian template), bila ada.
const scheme = computed(() => normalizeScheme(props.project.partnerScheme))
const buyout = computed(() => buyoutPrice(scheme.value, s.value))
const hasShare = computed(() => (scheme.value?.sharePercent || 0) > 0)

function openAdd() {
  const last = returns.value[0]
  const sc = scheme.value
  form.value = {
    id: null,
    date: today(),
    amount: sc ? sc.minMonthly || last?.amount || 0 : last?.amount || 0,
    kind: sc ? (sc.minMonthly > 0 ? 'fixed' : 'profit_share') : last?.kind || 'profit_share',
    period: '',
    notes: '',
    base: null
  }
}
function openEdit(r) {
  form.value = { id: r.id, date: r.date, amount: r.amount, kind: r.kind, period: r.period || '', notes: r.notes || '', base: null }
}

// Hitung setoran dari omzet/laba partner sesuai skema: yang lebih besar antara minimum & bagi hasil.
const calc = computed(() => (form.value && hasShare.value && form.value.base ? schemePayment(scheme.value, form.value.base) : null))
watch(calc, (c) => {
  if (!c || !form.value) return
  form.value.amount = c.amount
  form.value.kind = c.kind
  form.value.notes = c.note
})

async function save() {
  saving.value = true
  try {
    const { id, base, ...body } = form.value
    if (id) await $fetch(`/api/system-investment-returns/${id}`, { method: 'PUT', body })
    else await $fetch(`/api/system-projects/${props.project.id}/returns`, { method: 'POST', body })
    form.value = null
    emit('changed')
    useToast().success(id ? 'Hasil diperbarui.' : 'Hasil dicatat — masuk Laporan & kas.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyimpan')
  } finally {
    saving.value = false
  }
}
async function remove(r) {
  if (!(await useConfirm().confirm(`Hapus catatan hasil ${formatIDR(r.amount)} tanggal ${formatDate(r.date)}?`, { title: 'Hapus hasil' }))) return
  try {
    await $fetch(`/api/system-investment-returns/${r.id}`, { method: 'DELETE' })
    emit('changed')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus')
  }
}

// Saran isi "Periode" dari tanggal, mis. "Des 2026".
const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des']
const periodHint = computed(() => {
  const d = form.value?.date
  if (!/^\d{4}-\d{2}/.test(d || '')) return ''
  return `${MONTHS[Number(d.slice(5, 7)) - 1]} ${d.slice(0, 4)}`
})

// Template skema: isi nilai sendiri, teks perjanjian dibentuk otomatis.
const schemeForm = ref(null)
const overwriteText = ref(true)
const savingScheme = ref(false)
function openScheme() {
  schemeForm.value = { ...DEFAULT_SCHEME, ...(scheme.value || {}) }
  overwriteText.value = true
}
const schemePreview = computed(() => (schemeForm.value ? schemeText(schemeForm.value) : ''))
const previewPayment = computed(() => {
  const sf = schemeForm.value
  if (!sf || !(Number(sf.sharePercent) > 0)) return null
  // Omzet saat bagi hasil mulai melampaui minimum.
  return Number(sf.minMonthly) > 0 ? Math.ceil((Number(sf.minMonthly) * 100) / Number(sf.sharePercent)) : null
})
const previewBuyout = computed(() => (schemeForm.value ? buyoutPrice(schemeForm.value, s.value) : 0))
async function saveScheme() {
  savingScheme.value = true
  try {
    const body = { partnerScheme: schemeForm.value }
    if (overwriteText.value) body.partnerTerms = schemePreview.value
    await $fetch(`/api/system-projects/${props.project.id}`, { method: 'PUT', body })
    schemeForm.value = null
    emit('changed')
    useToast().success('Skema disimpan.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyimpan skema')
  } finally {
    savingScheme.value = false
  }
}

defineExpose({ openAdd })
</script>

<template>
  <div class="space-y-4">
    <div class="grid grid-cols-2 lg:grid-cols-4 gap-3">
      <div class="panel p-3">
        <div class="text-xs text-ink-500">Modal kas</div>
        <div class="font-bold font-mono tabular-nums">{{ formatIDR(s.cashInvested) }}</div>
        <button type="button" class="text-[11px] text-accent-700 hover:underline" @click="emit('go', 'biaya')">dari tab Biaya</button>
      </div>
      <div class="panel p-3">
        <div class="text-xs text-ink-500">Nilai kerja tim</div>
        <div class="font-bold font-mono tabular-nums text-ink-600">{{ formatIDR(s.laborValue) }}</div>
        <div class="text-[11px] text-ink-500">non-kas · total {{ formatIDR(s.totalInvested) }}</div>
      </div>
      <div class="panel p-3">
        <div class="text-xs text-ink-500">Hasil diterima</div>
        <div class="font-bold font-mono tabular-nums text-teal-700">{{ formatIDR(s.returned) }}</div>
        <div class="text-[11px] text-ink-500">{{ s.count }} setoran</div>
      </div>
      <div class="panel p-3">
        <div class="text-xs text-ink-500">Balik modal kas</div>
        <div class="font-bold font-mono tabular-nums" :class="s.paidBack ? 'text-emerald-700' : ''">{{ s.paybackPercent }}%</div>
        <div class="text-[11px]" :class="s.net >= 0 ? 'text-emerald-700' : 'text-ink-500'">
          <template v-if="s.paidBack">untung bersih {{ formatIDR(s.net) }}</template>
          <template v-else-if="s.monthsToPayback">± {{ s.monthsToPayback }} bln lagi (rata-rata {{ formatIDR(s.avgMonthly) }}/bln)</template>
          <template v-else>kurang {{ formatIDR(-s.net) }}</template>
        </div>
      </div>
    </div>

    <div class="panel p-3">
      <div class="h-2 rounded-full bg-ink-100 overflow-hidden">
        <div class="h-full" :class="s.paidBack ? 'bg-emerald-600' : 'bg-teal-600'" :style="{ width: `${Math.min(s.paybackPercent || 0, 100)}%` }" />
      </div>
      <div class="mt-1.5 flex justify-between text-xs text-ink-500">
        <span>Kembali {{ formatIDR(s.returned) }}</span>
        <span>dari modal kas {{ formatIDR(s.cashInvested) }}</span>
      </div>
    </div>

    <div class="panel">
      <div class="panel-header">
        <div>
          <span class="panel-title">Skema dengan partner</span>
          <p class="text-xs text-ink-500">{{ project.customerName }}<span v-if="project.customerContact"> · {{ project.customerContact }}</span></p>
        </div>
        <div class="flex gap-2">
          <button type="button" class="btn-secondary" @click="openScheme"><DocumentTextIcon class="w-4 h-4" />{{ scheme ? 'Atur skema' : 'Pakai template' }}</button>
          <button type="button" class="btn-secondary" title="Ubah teks skema" @click="emit('edit')"><PencilSquareIcon class="w-4 h-4" /><span class="hidden sm:inline">Ubah teks</span></button>
        </div>
      </div>
      <div v-if="scheme" class="grid grid-cols-2 lg:grid-cols-4 gap-px bg-ink-100 border-b border-ink-100">
        <div class="bg-white p-3">
          <div class="text-[11px] text-ink-500">Setoran minimum</div>
          <div class="text-sm font-semibold font-mono tabular-nums">{{ scheme.minMonthly ? formatIDR(scheme.minMonthly) : '—' }}<span v-if="scheme.minMonthly" class="text-xs font-normal text-ink-500">/bln</span></div>
        </div>
        <div class="bg-white p-3">
          <div class="text-[11px] text-ink-500">Bagi hasil</div>
          <div class="text-sm font-semibold">{{ scheme.sharePercent ? `${scheme.sharePercent}% ${scheme.shareBase === 'profit' ? 'laba' : 'omzet'}` : '—' }}</div>
        </div>
        <div class="bg-white p-3">
          <div class="text-[11px] text-ink-500">Jatuh tempo</div>
          <div class="text-sm font-semibold">Tgl {{ scheme.dueDay }} bulan berikutnya</div>
        </div>
        <div class="bg-white p-3">
          <div class="text-[11px] text-ink-500">Harga beli putus saat ini</div>
          <div class="text-sm font-semibold font-mono tabular-nums">{{ scheme.buyoutMultiplier ? formatIDR(buyout) : '—' }}</div>
        </div>
      </div>
      <div class="p-4 text-sm">
        <p v-if="project.partnerTerms" class="whitespace-pre-line text-ink-800">{{ project.partnerTerms }}</p>
        <p v-else class="text-ink-500">
          Belum dicatat. Klik <strong>Pakai template</strong> untuk menyusun skema yang disarankan (setoran minimum atau % omzet — mana lebih besar, beli putus, kepemilikan kode) dengan nilai Anda sendiri.
        </p>
      </div>
    </div>

    <div class="panel">
      <div class="panel-header">
        <div>
          <span class="panel-title">Hasil dari partner</span>
          <p class="text-xs text-ink-500">Dicatat sebagai pendapatan &amp; kas masuk pada tanggal diterima.</p>
        </div>
        <button type="button" class="btn-primary" @click="openAdd"><PlusIcon class="w-4 h-4" />Catat hasil</button>
      </div>
      <div class="overflow-x-auto">
        <table class="table-std">
          <thead>
            <tr>
              <th>Tanggal</th>
              <th>Jenis</th>
              <th>Periode / catatan</th>
              <th class="text-right">Nominal</th>
              <th></th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="r in returns" :key="r.id">
              <td class="whitespace-nowrap">{{ formatDate(r.date) }}</td>
              <td><span class="badge bg-teal-50 text-teal-700">{{ returnKindLabel(r.kind) }}</span></td>
              <td class="text-sm">
                <span v-if="r.period">{{ r.period }}</span>
                <div v-if="r.notes" class="text-xs text-ink-500">{{ r.notes }}</div>
                <span v-if="!r.period && !r.notes" class="text-ink-400">—</span>
              </td>
              <td class="num">{{ formatIDR(r.amount) }}</td>
              <td class="text-right whitespace-nowrap">
                <div class="btn-actions justify-end">
                  <button type="button" class="btn-action" title="Ubah" @click="openEdit(r)"><PencilSquareIcon class="w-3.5 h-3.5" /></button>
                  <button v-if="isAdmin" type="button" class="btn-action-danger" title="Hapus" @click="remove(r)"><TrashIcon class="w-3.5 h-3.5" /></button>
                </div>
              </td>
            </tr>
            <tr v-if="!returns.length">
              <td colspan="5" class="text-center text-ink-500 py-6">Belum ada hasil yang diterima.</td>
            </tr>
          </tbody>
          <tfoot v-if="returns.length">
            <tr class="font-semibold bg-ink-50">
              <td colspan="3" class="px-3 py-2">Total</td>
              <td class="num px-3 py-2 text-emerald-700">{{ formatIDR(s.returned) }}</td>
              <td class="px-3 py-2"></td>
            </tr>
          </tfoot>
        </table>
      </div>
    </div>

    <p class="text-xs text-ink-500 flex items-start gap-1.5">
      <ArrowTopRightOnSquareIcon class="w-3.5 h-3.5 mt-0.5 shrink-0" />
      Modal kas diambil dari pengeluaran yang ditautkan ke proyek ini (server, domain, lisensi, jasa pihak ketiga). Nilai kerja tim diisi manual lewat Ubah proyek.
    </p>

    <AppModal v-if="form" :title="form.id ? 'Ubah hasil' : 'Catat hasil dari partner'" @close="form = null">
      <form class="space-y-3" @submit.prevent="save">
        <div v-if="hasShare && form.kind !== 'buyout'" class="rounded-panel bg-ink-50 p-3 space-y-1.5">
          <label class="label flex items-center gap-1.5"><CalculatorIcon class="w-4 h-4" />{{ scheme.shareBase === 'profit' ? 'Laba bersih' : 'Omzet' }} partner periode ini (opsional)</label>
          <IdrInput v-model="form.base" />
          <p class="text-xs text-ink-500">
            <template v-if="calc">{{ calc.note }} → setoran <strong class="text-ink-800">{{ formatIDR(calc.amount) }}</strong></template>
            <template v-else>Isi untuk menghitung otomatis: {{ scheme.sharePercent }}%<template v-if="scheme.minMonthly">, minimal {{ formatIDR(scheme.minMonthly) }}</template>.</template>
          </p>
        </div>
        <div class="grid grid-cols-1 sm:grid-cols-2 gap-3">
          <div><label class="label">Tanggal diterima</label><DateInput v-model="form.date" required /></div>
          <div><label class="label">Jenis</label><AppSelect v-model="form.kind" :options="RETURN_KINDS" /></div>
          <div><label class="label">Nominal</label><IdrInput v-model="form.amount" required /></div>
          <div><label class="label">Periode (opsional)</label><input v-model="form.period" class="input" :placeholder="periodHint || 'mis. Des 2026'" /></div>
        </div>
        <div><label class="label">Catatan (opsional)</label><input v-model="form.notes" class="input" placeholder="mis. 5% dari omzet Rp 24 jt" /></div>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="form = null"><XMarkIcon class="w-4 h-4" />Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving || !form.amount"><CheckIcon class="w-4 h-4" />Simpan</button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="schemeForm" title="Template skema investasi" size="lg" @close="schemeForm = null">
      <form class="space-y-4" @submit.prevent="saveScheme">
        <div class="grid grid-cols-1 sm:grid-cols-3 gap-3">
          <div>
            <label class="label">Setoran minimum / bln</label>
            <IdrInput v-model="schemeForm.minMonthly" />
            <p class="text-[11px] text-ink-500 mt-1">0 = tanpa minimum</p>
          </div>
          <div>
            <label class="label">Bagi hasil (%)</label>
            <input v-model.number="schemeForm.sharePercent" type="number" min="0" max="100" step="0.5" class="input text-right" />
            <p class="text-[11px] text-ink-500 mt-1">0 = setoran tetap saja</p>
          </div>
          <div>
            <label class="label">Dihitung dari</label>
            <AppSelect v-model="schemeForm.shareBase" :options="SHARE_BASES" />
          </div>
          <div>
            <label class="label">Jatuh tempo (tanggal)</label>
            <input v-model.number="schemeForm.dueDay" type="number" min="1" max="28" class="input text-right" />
          </div>
          <div class="sm:col-span-2">
            <label class="label">Biaya server &amp; domain</label>
            <AppSelect v-model="schemeForm.hostingBy" :options="HOSTING_OPTIONS" />
          </div>
          <div>
            <label class="label">Beli putus (× total modal)</label>
            <input v-model.number="schemeForm.buyoutMultiplier" type="number" min="0" max="20" step="0.25" class="input text-right" />
            <p class="text-[11px] text-ink-500 mt-1">0 = tanpa opsi beli putus</p>
          </div>
          <div>
            <label class="label">Jangka waktu (tahun)</label>
            <input v-model.number="schemeForm.contractYears" type="number" min="0" max="50" class="input text-right" />
          </div>
          <div>
            <label class="label">Tangguhkan bila telat (bln)</label>
            <input v-model.number="schemeForm.lateMonths" type="number" min="0" max="24" class="input text-right" />
          </div>
        </div>
        <div class="flex flex-col gap-2 text-sm">
          <label class="flex items-center gap-2"><input v-model="schemeForm.buyoutDeductReturns" type="checkbox" />Harga beli putus dikurangi hasil yang sudah diterima</label>
          <label class="flex items-center gap-2"><input v-model="schemeForm.codeOwnedByUs" type="checkbox" />Kode sumber tetap milik kami (partner hanya hak pakai)</label>
          <label class="flex items-center gap-2"><input v-model="schemeForm.bugfixFree" type="checkbox" />Perbaikan bug gratis, fitur baru ditagih terpisah</label>
        </div>
        <div>
          <label class="label">Ketentuan tambahan (opsional)</label>
          <textarea v-model="schemeForm.extra" class="input" rows="2" placeholder="mis. Partner wajib mencantumkan logo kami di halaman login." />
        </div>

        <div class="grid grid-cols-1 sm:grid-cols-2 gap-3 text-xs">
          <div class="rounded-panel bg-ink-50 p-3">
            <div class="text-ink-500">Bagi hasil mulai melampaui minimum saat omzet</div>
            <div class="font-semibold font-mono tabular-nums text-sm">{{ previewPayment ? `> ${formatIDR(previewPayment)}/bln` : '—' }}</div>
          </div>
          <div class="rounded-panel bg-ink-50 p-3">
            <div class="text-ink-500">Harga beli putus bila hari ini</div>
            <div class="font-semibold font-mono tabular-nums text-sm">{{ schemeForm.buyoutMultiplier ? formatIDR(previewBuyout) : '—' }}</div>
            <div class="text-ink-500">total modal {{ formatIDR(s.totalInvested) }}<template v-if="schemeForm.buyoutDeductReturns"> − hasil {{ formatIDR(s.returned) }}</template></div>
          </div>
        </div>

        <div>
          <div class="label">Pratinjau teks perjanjian</div>
          <pre class="whitespace-pre-wrap font-sans text-sm text-ink-800 rounded-panel border border-ink-200 bg-white p-3 max-h-64 overflow-y-auto">{{ schemePreview }}</pre>
        </div>

        <div class="flex flex-col sm:flex-row sm:items-center gap-3">
          <label class="flex items-start gap-2 text-sm sm:mr-auto">
            <input v-model="overwriteText" type="checkbox" class="mt-0.5" />
            <span>Ganti teks skema dengan pratinjau ini<span v-if="project.partnerTerms && !overwriteText" class="block text-xs text-ink-500">Teks lama tetap dipakai; isian template hanya untuk kalkulasi.</span></span>
          </label>
          <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="schemeForm = null"><XMarkIcon class="w-4 h-4" />Batal</button>
          <button type="submit" class="btn-primary" :disabled="savingScheme"><CheckIcon class="w-4 h-4" />Simpan skema</button>
          </div>
        </div>
      </form>
    </AppModal>
  </div>
</template>
