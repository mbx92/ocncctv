<script setup>
import { PencilSquareIcon, TrashIcon, CheckIcon } from '@heroicons/vue/24/outline'
import {
  RETURN_KINDS, returnKindLabel, SHARE_BASES, HOSTING_OPTIONS, DEFAULT_SCHEME,
  normalizeScheme, schemeText, schemePayment, buyoutPrice
} from '~/utils/systemInvestment.js'
import { shortDate } from '~/utils/dateText.js'

// Ringkasan proyek investasi: modal (biaya kas + nilai kerja tim), hasil dari partner,
// balik modal, skema kesepakatan, dan daftar setoran.
const props = defineProps({ project: { type: Object, required: true }, today: { type: String, required: true } })
const emit = defineEmits(['changed', 'edit', 'go'])

const s = computed(() => props.project.investment?.summary || {})
const returns = computed(() => props.project.investment?.returns || [])
const isAdmin = computed(() => useState('authUser').value?.role === 'admin')

const form = ref(null)
const saving = ref(false)

// Skema tersimpan (isian template), bila ada.
const scheme = computed(() => normalizeScheme(props.project.partnerScheme))
const buyout = computed(() => buyoutPrice(scheme.value, s.value))
const hasShare = computed(() => (scheme.value?.sharePercent || 0) > 0)

function openAdd() {
  const last = returns.value[0]
  const sc = scheme.value
  form.value = {
    id: null,
    date: props.today,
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
  form.value.notes = c.note.replace(' → minimum ', ', dipakai minimum ')
})

async function save() {
  saving.value = true
  try {
    const { id, base, ...body } = form.value
    if (id) await $fetch(`/api/system-investment-returns/${id}`, { method: 'PUT', body })
    else await $fetch(`/api/system-projects/${props.project.id}/returns`, { method: 'POST', body })
    form.value = null
    emit('changed')
    useToast().success(id ? 'Hasil diperbarui.' : 'Hasil dicatat, masuk Laporan dan kas.')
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

const baseWord = computed(() => (scheme.value?.shareBase === 'profit' ? 'laba' : 'omzet'))
const pctText = (n) => formatNumber(n, n % 1 ? 2 : 0).replace(/,(\d)0$/, ',$1')
const terms = computed(() => {
  const sc = scheme.value
  if (!sc) return []
  return [
    ['Setoran minimum', sc.minMonthly ? formatIDR(sc.minMonthly) : 'Tidak ada', sc.minMonthly ? 'per bulan' : ''],
    ['Bagi hasil', sc.sharePercent ? `${pctText(sc.sharePercent)}% ${baseWord.value}` : 'Tidak ada', sc.sharePercent && sc.minMonthly ? 'diambil yang lebih besar' : ''],
    ['Jatuh tempo', `Tanggal ${sc.dueDay}`, 'bulan berikutnya'],
    ['Harga beli putus', sc.buyoutMultiplier ? formatIDR(buyout.value) : 'Tidak ada', sc.buyoutMultiplier ? 'bila hari ini' : '']
  ]
})
const payback = computed(() => {
  const v = s.value
  return [
    ['Rata-rata setoran', v.avgMonthly ? formatIDR(v.avgMonthly) : '–'],
    v.net >= 0 ? ['Untung bersih', formatIDR(v.net)] : ['Masih kurang', formatIDR(-v.net)],
    ['Perkiraan', v.paidBack ? 'Sudah balik modal' : v.monthsToPayback ? `${v.monthsToPayback} bulan lagi` : 'Belum bisa dihitung']
  ]
})
const cashCosts = computed(() => props.project.execution?.expenses || [])
const info = computed(() => {
  const p = props.project
  return [
    ['Kontak', p.customerContact], ['Alamat', p.customerAddress], ['Jenis', p.kind], ['PIC internal', p.picName], ['Tim', p.team],
    ['Perjanjian', p.contractNumber], ['Mulai', p.startedAt && formatDate(p.startedAt)],
    p.handoverAt ? ['Serah terima', formatDate(p.handoverAt)] : ['Target selesai', p.targetHandoverAt && formatDate(p.targetHandoverAt)],
    ['Langkah berikutnya', [p.nextAction, p.nextActionDate && shortDate(p.nextActionDate, props.today)].filter(Boolean).join(', ')]
  ].filter(([, v]) => v)
})
const kindBadge = (k) => (k === 'fixed' ? 'bg-accent-100 text-accent-700' : k === 'buyout' ? 'bg-violet-100 text-violet-700' : 'bg-emerald-100 text-emerald-700')
const returnTitle = (r) => r.period || returnKindLabel(r.kind)
const returnActions = (r) => [{ label: 'Ubah', icon: PencilSquareIcon, onClick: () => openEdit(r) }, isAdmin.value && { label: 'Hapus', icon: TrashIcon, danger: true, onClick: () => remove(r) }]

defineExpose({ openAdd })
</script>

<template>
  <div class="grid grid-cols-1 lg:grid-cols-3 gap-3 md:gap-4 items-start">
    <div class="lg:col-span-2 space-y-3 md:space-y-4 min-w-0">
      <section class="panel p-4 md:p-6">
        <div class="flex items-center justify-between gap-3">
          <h2 class="panel-title">Skema dengan partner</h2>
          <button type="button" class="link-action" @click="openScheme">{{ scheme ? 'Atur skema' : 'Susun skema' }}</button>
        </div>
        <dl v-if="terms.length" class="mt-3 grid grid-cols-2 lg:grid-cols-4 gap-4 border-b border-ink-200 pb-4">
          <div v-for="[k, v, note] in terms" :key="k" class="min-w-0"><dt class="text-xs text-ink-500">{{ k }}</dt><dd class="mt-0.5 text-sm font-semibold">{{ v }}<span v-if="note" class="block text-xs font-normal text-ink-500">{{ note }}</span></dd></div>
        </dl>
        <p v-if="project.partnerTerms" class="mt-3 whitespace-pre-line break-words text-sm text-ink-600">{{ project.partnerTerms }}</p>
        <p v-else class="mt-3 text-sm text-ink-500">Kesepakatannya belum dicatat. Susun skema untuk mengisi setoran minimum, bagi hasil, dan harga beli putus.</p>
        <button v-if="project.partnerTerms" type="button" class="link-action mt-3" @click="emit('edit')">Ubah teks</button>
      </section>

      <div class="flex items-baseline justify-between gap-3 px-1 pt-1"><h2 class="panel-title">Hasil dari partner</h2><span v-if="returns.length" class="text-sm text-ink-500">{{ returns.length }} setoran, {{ formatIDR(s.returned) }}</span></div>
      <p v-if="!returns.length" class="panel px-4 py-10 text-center text-sm text-ink-500">Belum ada hasil yang diterima.</p>
      <div v-else class="panel overflow-hidden">
        <table class="hidden md:table table-std table-roomy">
          <thead><tr><th>Periode</th><th>Diterima</th><th>Jenis</th><th class="text-right">Nominal</th><th><span class="sr-only">Aksi</span></th></tr></thead>
          <tbody>
            <tr v-for="r in returns" :key="r.id">
              <td><span class="font-medium">{{ returnTitle(r) }}</span><p v-if="r.notes" class="text-xs text-ink-500">{{ r.notes }}</p></td>
              <td class="whitespace-nowrap">{{ shortDate(r.date, today) }}</td>
              <td><span class="badge" :class="kindBadge(r.kind)">{{ returnKindLabel(r.kind) }}</span></td>
              <td class="num font-medium">{{ formatIDR(r.amount) }}</td>
              <td class="text-right"><RowMenu :items="returnActions(r)" :label="`Aksi ${returnTitle(r)}`" /></td>
            </tr>
          </tbody>
        </table>
        <ul class="md:hidden divide-y divide-ink-200 px-4">
          <li v-for="r in returns" :key="r.id" class="flex items-start gap-2 py-3.5">
            <div class="min-w-0 flex-1"><p class="text-sm font-semibold break-words">{{ returnTitle(r) }}</p><p v-if="r.notes" class="text-xs text-ink-500">{{ r.notes }}</p><p class="mt-1.5 text-xs text-ink-600">{{ shortDate(r.date, today) }}</p></div>
            <div class="shrink-0 text-right"><p class="text-sm font-medium">{{ formatIDR(r.amount) }}</p><span class="badge mt-1" :class="kindBadge(r.kind)">{{ returnKindLabel(r.kind) }}</span></div>
            <RowMenu class="-mr-2 -mt-1.5" :items="returnActions(r)" :label="`Aksi ${returnTitle(r)}`" />
          </li>
        </ul>
      </div>
      <p class="px-1 text-xs text-ink-500">Tiap hasil dicatat sebagai pendapatan dan kas masuk pada tanggal diterima.</p>
    </div>

    <div class="space-y-3 md:space-y-4 min-w-0">
      <section class="panel p-4 md:p-6">
        <h2 class="panel-title">Kapan balik modal</h2>
        <dl class="mt-3 space-y-2.5 text-sm"><div v-for="[k, v] in payback" :key="k" class="flex justify-between gap-3"><dt class="text-ink-500">{{ k }}</dt><dd class="text-right font-medium">{{ v }}</dd></div></dl>
      </section>
      <section class="panel p-4 md:p-6">
        <div class="flex items-center justify-between gap-3"><h2 class="panel-title">Modal kas</h2><button type="button" class="link-action" @click="emit('go', 'biaya')">Buka biaya</button></div>
        <dl v-if="cashCosts.length" class="mt-3 space-y-2.5 text-sm">
          <div v-for="e in cashCosts.slice(0, 5)" :key="e.id" class="flex justify-between gap-3"><dt class="min-w-0 break-words text-ink-500">{{ e.description }}</dt><dd class="shrink-0 font-medium">{{ formatIDR(e.amount) }}</dd></div>
          <div v-if="cashCosts.length > 5" class="flex justify-between gap-3"><dt class="text-ink-500">{{ cashCosts.length - 5 }} biaya lain</dt><dd class="font-medium">{{ formatIDR(cashCosts.slice(5).reduce((t, e) => t + e.amount, 0)) }}</dd></div>
        </dl>
        <p v-else class="mt-2 text-sm text-ink-500">Belum ada biaya yang ditautkan ke proyek ini.</p>
      </section>
      <section v-if="info.length" class="panel p-4 md:p-6">
        <div class="flex items-center justify-between gap-3"><h2 class="panel-title">Info proyek</h2><button type="button" class="link-action" @click="emit('edit')">Ubah</button></div>
        <dl class="mt-3 space-y-2.5 text-sm"><div v-for="[k, v] in info" :key="k" class="flex justify-between gap-3"><dt class="shrink-0 text-ink-500">{{ k }}</dt><dd class="min-w-0 break-words text-right font-medium">{{ v }}</dd></div></dl>
      </section>
      <section v-for="box in [['Kebutuhan', project.description], ['Catatan internal', project.notes]].filter(([, v]) => v)" :key="box[0]" class="panel p-4 md:p-6"><h2 class="panel-title">{{ box[0] }}</h2><p class="mt-2 whitespace-pre-line break-words text-sm text-ink-600">{{ box[1] }}</p></section>
      <p class="note-box bg-accent-100 text-accent-700">Nilai kerja tim dicatat sebagai informasi, tidak ikut hitungan balik modal.</p>
    </div>

    <AppModal v-if="form" :title="form.id ? 'Ubah hasil' : 'Catat hasil dari partner'" :subtitle="`${project.name}, ${project.customerName}`" @close="form = null">
      <form class="space-y-4" @submit.prevent="save">
        <template v-if="hasShare && form.kind !== 'buyout'">
          <label class="block"><span class="label">{{ scheme.shareBase === 'profit' ? 'Laba bersih' : 'Omzet' }} partner periode ini</span><IdrInput v-model="form.base" /><span class="mt-1 block text-xs text-ink-500">Opsional, untuk menghitung setoran otomatis.</span></label>
          <dl v-if="calc" class="sum-box">
            <div><dt>{{ pctText(scheme.sharePercent) }}% dari {{ baseWord }}</dt><dd>{{ formatIDR(calc.share) }}</dd></div>
            <div v-if="scheme.minMonthly"><dt>Setoran minimum</dt><dd>{{ formatIDR(scheme.minMonthly) }}</dd></div>
            <div class="sum-box__total"><dt>Setoran</dt><dd class="text-emerald-700">{{ formatIDR(calc.amount) }}</dd></div>
          </dl>
        </template>
        <div class="grid grid-cols-2 gap-4">
          <div class="min-w-0"><span class="label">Jenis</span><AppSelect v-model="form.kind" :options="RETURN_KINDS" required aria-label="Jenis" /></div>
          <label class="block min-w-0"><span class="label">Nominal</span><IdrInput v-model="form.amount" required /></label>
          <div class="date-field min-w-0"><span class="label">Tanggal diterima</span><DateInput v-model="form.date" required /></div>
          <label class="block min-w-0"><span class="label">Periode</span><input v-model="form.period" class="input" :placeholder="periodHint" /></label>
        </div>
        <label class="block"><span class="label">Catatan</span><input v-model="form.notes" class="input" placeholder="Opsional" /></label>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="form = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving || !form.amount"><CheckIcon />Simpan</button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="schemeForm" title="Skema investasi" :subtitle="`${project.name}, ${project.customerName}`" size="lg" @close="schemeForm = null">
      <form class="space-y-4" @submit.prevent="saveScheme">
        <div class="grid grid-cols-2 gap-4">
          <label class="block min-w-0"><span class="label">Setoran minimum per bulan</span><IdrInput v-model="schemeForm.minMonthly" /><span class="mt-1 block text-xs text-ink-500">0 berarti tanpa minimum</span></label>
          <label class="block min-w-0"><span class="label">Bagi hasil</span><span class="unit-input"><input v-model.number="schemeForm.sharePercent" type="number" min="0" max="100" step="0.5" /><span>%</span></span><span class="mt-1 block text-xs text-ink-500">0 berarti setoran tetap</span></label>
          <div class="min-w-0"><span class="label">Dihitung dari</span><AppSelect v-model="schemeForm.shareBase" :options="SHARE_BASES" required aria-label="Dihitung dari" /></div>
          <label class="block min-w-0"><span class="label">Jatuh tempo, tanggal</span><input v-model.number="schemeForm.dueDay" type="number" min="1" max="28" class="input" /></label>
          <div class="col-span-2"><span class="label">Biaya server dan domain</span><AppSelect v-model="schemeForm.hostingBy" :options="HOSTING_OPTIONS" required aria-label="Biaya server dan domain" /></div>
        </div>
        <div class="grid grid-cols-2 sm:grid-cols-3 gap-4 items-end">
          <label class="block min-w-0"><span class="label">Beli putus, kali modal</span><span class="unit-input"><input v-model.number="schemeForm.buyoutMultiplier" type="number" min="0" max="20" step="0.25" /><span>kali</span></span></label>
          <label class="block min-w-0"><span class="label">Jangka waktu</span><span class="unit-input"><input v-model.number="schemeForm.contractYears" type="number" min="0" max="50" /><span>tahun</span></span></label>
          <label class="block min-w-0"><span class="label">Tangguhkan bila telat</span><span class="unit-input"><input v-model.number="schemeForm.lateMonths" type="number" min="0" max="24" /><span>bulan</span></span></label>
        </div>
        <div class="space-y-3 text-sm font-medium">
          <label class="flex cursor-pointer items-start gap-3"><input v-model="schemeForm.buyoutDeductReturns" type="checkbox" class="h-5 w-5 shrink-0 accent-accent-500" />Harga beli putus dikurangi hasil yang sudah diterima</label>
          <label class="flex cursor-pointer items-start gap-3"><input v-model="schemeForm.codeOwnedByUs" type="checkbox" class="h-5 w-5 shrink-0 accent-accent-500" /><span>Kode sumber tetap milik kami<span class="block text-xs font-normal text-ink-500">Partner hanya punya hak pakai</span></span></label>
          <label class="flex cursor-pointer items-start gap-3"><input v-model="schemeForm.bugfixFree" type="checkbox" class="h-5 w-5 shrink-0 accent-accent-500" />Perbaikan bug gratis, fitur baru ditagih terpisah</label>
        </div>
        <label class="block"><span class="label">Ketentuan tambahan</span><textarea v-model="schemeForm.extra" class="input" rows="2" placeholder="Opsional" /></label>
        <dl class="sum-box">
          <div><dt>Minimum terlampaui saat {{ schemeForm.shareBase === 'profit' ? 'laba' : 'omzet' }}</dt><dd>{{ previewPayment ? formatIDR(previewPayment) : '–' }}</dd></div>
          <div><dt>Beli putus bila hari ini</dt><dd>{{ schemeForm.buyoutMultiplier ? formatIDR(previewBuyout) : '–' }}</dd></div>
        </dl>
        <div><span class="label">Pratinjau perjanjian</span><p class="max-h-56 overflow-y-auto whitespace-pre-line rounded-panel border border-ink-200 p-3 text-sm text-ink-600">{{ schemePreview }}</p></div>
        <label class="flex cursor-pointer items-start gap-3 text-sm font-medium"><input v-model="overwriteText" type="checkbox" class="h-5 w-5 shrink-0 accent-accent-500" /><span>Ganti teks skema dengan pratinjau ini<span v-if="project.partnerTerms && !overwriteText" class="block text-xs font-normal text-ink-500">Teks lama tetap dipakai. Isian di atas hanya untuk hitungan.</span></span></label>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="schemeForm = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="savingScheme"><CheckIcon />Simpan skema</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
