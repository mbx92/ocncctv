<script setup>
import { PlusIcon, PencilSquareIcon, TrashIcon, CheckIcon, XMarkIcon, ArrowTopRightOnSquareIcon } from '@heroicons/vue/24/outline'
import { RETURN_KINDS, returnKindLabel } from '~/utils/systemInvestment.js'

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
function openAdd() {
  const last = returns.value[0]
  form.value = { id: null, date: today(), amount: last?.amount || 0, kind: last?.kind || 'profit_share', period: '', notes: '' }
}
function openEdit(r) {
  form.value = { id: r.id, date: r.date, amount: r.amount, kind: r.kind, period: r.period || '', notes: r.notes || '' }
}
async function save() {
  saving.value = true
  try {
    const { id, ...body } = form.value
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
        <button type="button" class="btn-secondary" @click="emit('edit')"><PencilSquareIcon class="w-4 h-4" />Ubah</button>
      </div>
      <div class="p-4 text-sm">
        <p v-if="project.partnerTerms" class="whitespace-pre-line text-ink-800">{{ project.partnerTerms }}</p>
        <p v-else class="text-ink-500">
          Belum dicatat. Isi saat kesepakatan sudah jelas — mis. bagi hasil 5% omzet minimal Rp 1 jt/bln, siapa yang menanggung server &amp; maintenance, kepemilikan kode, jangka waktu.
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
  </div>
</template>
