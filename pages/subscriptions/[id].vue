<script setup>
import {
  ArrowLeftIcon, PencilSquareIcon, TrashIcon, PauseIcon, PlayIcon, StopIcon,
  ArrowTrendingUpIcon, ShareIcon, ArrowTopRightOnSquareIcon, XMarkIcon, BoltIcon
} from '@heroicons/vue/24/outline'
import { SUBSCRIPTION_STATUSES, SUB_INVOICE_STATUSES, NOTICE_MIN_DAYS, CYCLE_OPTIONS, cycleLabel } from '~/utils/subscriptions.js'

const route = useRoute()
const id = computed(() => route.params.id)
const { data: sub, refresh, error } = await useFetch(() => `/api/subscriptions/${id.value}`)
if (error.value) throw createError({ statusCode: error.value.statusCode || 404, statusMessage: 'Langganan tidak ditemukan', fatal: true })

useHead({ title: () => sub.value?.name || 'Langganan' })

const isAdmin = computed(() => useState('authUser').value?.role === 'admin')
const today = new Date().toISOString().slice(0, 10)
const per = computed(() => cycleLabel(sub.value?.cycle))
const scheduled = computed(() => (sub.value?.rateChanges || []).find((c) => c.status === 'scheduled') || null)
const margin = computed(() => (sub.value ? sub.value.amount - sub.value.cost : 0))
const { busy: shareBusy, share } = useSystemShare()
const saving = ref(false)

async function put(body, done) {
  saving.value = true
  try {
    await $fetch(`/api/subscriptions/${id.value}`, { method: 'PUT', body })
    await refresh()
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
  await put(status === 'ended' ? { status, endDate: today } : { status }, done)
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
    noticeDate: today,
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
function shareInvoice(p, mode) {
  return share(`/api/subscription-invoices/${p.invoiceId}/share`, { mode, body: { kind: 'invoice' }, title: `Invoice ${p.invoiceNumber}` })
}

const billing = ref(false)
async function billNow() {
  billing.value = true
  try {
    const r = await $fetch('/api/subscriptions/bill-now', { method: 'POST', body: { subscriptionIds: [Number(id.value)] } })
    useToast().success(r.lines ? `Tagihan disiapkan${r.created.length ? `: ${r.created.join(', ')}` : ' (digabung ke invoice klien)'}` : 'Belum ada periode yang masuk H-7.')
    await refresh()
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal membuat tagihan')
  } finally {
    billing.value = false
  }
}

const RATE_STATUS = {
  scheduled: { label: 'Terjadwal', badge: 'bg-amber-50 text-amber-700' },
  applied: { label: 'Berlaku', badge: 'bg-emerald-50 text-emerald-700' },
  cancelled: { label: 'Dibatalkan', badge: 'bg-ink-100 text-ink-500' }
}
</script>

<template>
  <div v-if="sub" class="space-y-4">
    <div class="flex items-start justify-between gap-3 flex-wrap">
      <div class="min-w-0">
        <NuxtLink to="/subscriptions" class="text-sm text-ink-500 hover:text-ink-800 inline-flex items-center gap-1"><ArrowLeftIcon class="w-4 h-4" />Langganan</NuxtLink>
        <div class="flex items-center gap-2 flex-wrap mt-1">
          <h1 class="text-xl font-bold">{{ sub.name }}</h1>
          <span class="badge" :class="SUBSCRIPTION_STATUSES[sub.status]?.badge">{{ SUBSCRIPTION_STATUSES[sub.status]?.label }}</span>
        </div>
        <p class="text-sm text-ink-500">
          {{ sub.customerName }}<span v-if="sub.customerContact"> · {{ sub.customerContact }}</span>
          <template v-if="sub.project"> · <NuxtLink :to="`/system-projects/${sub.project.id}`" class="hover:underline">{{ sub.project.name }}</NuxtLink></template>
        </p>
      </div>
      <div class="flex flex-wrap gap-2">
        <button v-if="sub.status === 'active'" type="button" class="btn-secondary" :disabled="billing" @click="billNow"><BoltIcon class="w-4 h-4" />Tagih sekarang</button>
        <button v-if="sub.status !== 'ended'" type="button" class="btn-secondary" @click="openRate"><ArrowTrendingUpIcon class="w-4 h-4" />Ubah tarif</button>
        <button type="button" class="btn-secondary" @click="openEdit"><PencilSquareIcon class="w-4 h-4" />Ubah</button>
        <button v-if="sub.status === 'active'" type="button" class="btn-secondary" @click="setStatus('paused', 'Jeda langganan? Tagihan baru tidak dibuat selama dijeda.', 'Langganan dijeda')"><PauseIcon class="w-4 h-4" />Jeda</button>
        <button v-if="sub.status === 'paused'" type="button" class="btn-secondary" @click="setStatus('active', 'Lanjutkan langganan? Periode yang terlewat selama jeda akan ikut ditagih.', 'Langganan aktif lagi')"><PlayIcon class="w-4 h-4" />Lanjutkan</button>
        <button v-if="sub.status !== 'ended'" type="button" class="btn-secondary" @click="setStatus('ended', 'Akhiri langganan mulai hari ini?', 'Langganan diakhiri')"><StopIcon class="w-4 h-4" />Akhiri</button>
        <button v-if="isAdmin && sub.periodsBilled === 0" type="button" class="btn-action-danger" title="Hapus" @click="remove"><TrashIcon class="w-4 h-4" /></button>
      </div>
    </div>

    <div class="grid grid-cols-2 lg:grid-cols-4 gap-3">
      <div class="panel p-3">
        <div class="text-xs text-ink-500">Tarif / {{ per }}</div>
        <div class="text-lg font-bold font-mono tabular-nums">{{ formatIDR(sub.amount) }}</div>
        <div class="text-xs text-ink-400">margin {{ formatIDR(margin) }}</div>
      </div>
      <div class="panel p-3">
        <div class="text-xs text-ink-500">Jatuh tempo berikutnya</div>
        <div class="text-lg font-bold">{{ sub.nextDueDate ? formatDate(sub.nextDueDate) : '—' }}</div>
        <div class="text-xs text-ink-400">invoice dibuat H-7</div>
      </div>
      <div class="panel p-3">
        <div class="text-xs text-ink-500">Review tarif</div>
        <div class="text-lg font-bold" :class="sub.review && sub.review.reviewDate <= today ? 'text-amber-600' : ''">{{ sub.review ? formatDate(sub.review.reviewDate) : '—' }}</div>
        <div v-if="sub.review" class="text-xs text-ink-400">ulang tahun kontrak {{ formatDate(sub.review.anniversary) }}</div>
      </div>
      <div class="panel p-3">
        <div class="text-xs text-ink-500">Periode ditagih</div>
        <div class="text-lg font-bold font-mono tabular-nums">{{ sub.periodsBilled }}</div>
        <div class="text-xs text-ink-400">per {{ per }} sejak {{ formatDate(sub.anchorDate) }}</div>
      </div>
    </div>

    <div v-if="scheduled" class="panel p-3 flex flex-wrap items-center justify-between gap-3 bg-amber-50 border-amber-200">
      <div class="text-sm text-amber-800">
        Tarif berubah <b class="num">{{ formatIDR(scheduled.oldAmount) }}</b> → <b class="num">{{ formatIDR(scheduled.newAmount) }}</b> / {{ per }}
        mulai <b>{{ formatDate(scheduled.effectiveFrom) }}</b>. Kirim surat pemberitahuan ke klien.
      </div>
      <div class="flex gap-2">
        <button type="button" class="btn-secondary" :disabled="shareBusy" @click="shareNotice(scheduled, 'open')"><ArrowTopRightOnSquareIcon class="w-4 h-4" />Surat</button>
        <button type="button" class="btn-primary" :disabled="shareBusy" @click="shareNotice(scheduled, 'share')"><ShareIcon class="w-4 h-4" />Bagikan</button>
      </div>
    </div>

    <SubscriptionServicePanel :subscription="sub" @changed="refresh" />

    <div class="grid grid-cols-1 lg:grid-cols-3 gap-4">
      <div class="lg:col-span-2 space-y-4">
        <div class="panel">
          <div class="panel-header"><span class="panel-title">Periode & invoice</span></div>
          <div class="overflow-x-auto">
            <table class="table-std">
              <thead>
                <tr><th>Periode</th><th>Invoice</th><th class="text-right">Nilai</th><th>Status</th><th class="text-right">Aksi</th></tr>
              </thead>
              <tbody>
                <tr v-for="p in sub.periods" :key="`${p.periodIndex}-${p.invoiceId}`">
                  <td class="text-sm">{{ formatDate(p.periodStart) }} – {{ formatDate(p.periodEnd) }}</td>
                  <td class="font-mono text-xs">{{ p.invoiceNumber }}</td>
                  <td class="num">{{ formatIDR(p.amount) }}</td>
                  <td>
                    <span class="badge" :class="p.invoiceStatus === 'unpaid' && p.dueDate < today ? 'bg-red-50 text-red-700' : SUB_INVOICE_STATUSES[p.invoiceStatus]?.badge">
                      {{ p.invoiceStatus === 'unpaid' && p.dueDate < today ? 'Lewat jatuh tempo' : SUB_INVOICE_STATUSES[p.invoiceStatus]?.label }}
                    </span>
                  </td>
                  <td>
                    <div v-if="p.invoiceStatus !== 'void'" class="btn-actions justify-end">
                      <button type="button" class="btn-action" title="Buka invoice" :disabled="shareBusy" @click="shareInvoice(p, 'open')"><ArrowTopRightOnSquareIcon class="w-4 h-4" /></button>
                      <button type="button" class="btn-action" title="Bagikan" :disabled="shareBusy" @click="shareInvoice(p, 'share')"><ShareIcon class="w-4 h-4" /></button>
                    </div>
                  </td>
                </tr>
                <tr v-if="!sub.periods.length">
                  <td colspan="5" class="text-center text-ink-500 py-6">
                    Belum ada invoice. Invoice pertama dibuat otomatis 7 hari sebelum {{ formatDate(sub.anchorDate) }}.
                  </td>
                </tr>
              </tbody>
            </table>
          </div>
          <div class="px-4 py-2 text-xs text-ink-500 border-t border-ink-100">
            Bayar & kwitansi dicatat di <NuxtLink to="/subscriptions?tab=tagihan" class="text-accent-700 hover:underline">Langganan → Tagihan</NuxtLink> (invoice bisa gabungan beberapa langganan klien yang sama).
          </div>
        </div>

        <div class="panel">
          <div class="panel-header"><span class="panel-title">Riwayat tarif</span></div>
          <div class="overflow-x-auto">
            <table class="table-std">
              <thead>
                <tr><th>Berlaku mulai</th><th class="text-right">Lama</th><th class="text-right">Baru</th><th>Pemberitahuan</th><th>Status</th><th class="text-right">Aksi</th></tr>
              </thead>
              <tbody>
                <tr v-for="c in sub.rateChanges" :key="c.id">
                  <td class="text-sm">{{ formatDate(c.effectiveFrom) }}<div v-if="c.reason" class="text-xs text-ink-500">{{ c.reason }}</div></td>
                  <td class="num">{{ formatIDR(c.oldAmount) }}</td>
                  <td class="num">{{ formatIDR(c.newAmount) }}</td>
                  <td class="text-sm">{{ formatDate(c.noticeDate) }}</td>
                  <td><span class="badge" :class="RATE_STATUS[c.status]?.badge">{{ RATE_STATUS[c.status]?.label }}</span></td>
                  <td>
                    <div class="btn-actions justify-end">
                      <button v-if="c.status !== 'cancelled'" type="button" class="btn-action" title="Surat pemberitahuan" :disabled="shareBusy" @click="shareNotice(c, 'open')"><ArrowTopRightOnSquareIcon class="w-4 h-4" /></button>
                      <button v-if="c.status === 'scheduled'" type="button" class="btn-action-danger" title="Batalkan" @click="cancelRate(c)"><XMarkIcon class="w-4 h-4" /></button>
                    </div>
                  </td>
                </tr>
                <tr v-if="!sub.rateChanges.length">
                  <td colspan="6" class="text-center text-ink-500 py-6">Belum pernah ada perubahan tarif.</td>
                </tr>
              </tbody>
            </table>
          </div>
        </div>
      </div>

      <div class="space-y-4">
        <div class="panel">
          <div class="panel-header"><span class="panel-title">Item tagihan</span></div>
          <div class="p-4 space-y-2 text-sm">
            <div v-for="it in sub.items" :key="it.id" class="flex justify-between gap-3">
              <div class="min-w-0">
                <div>{{ it.name }}</div>
                <div v-if="it.costAmount" class="text-xs text-ink-500">biaya internal {{ formatIDR(it.costAmount) }}</div>
              </div>
              <div class="num shrink-0">{{ formatIDR(it.amount) }}</div>
            </div>
            <div class="flex justify-between gap-3 pt-2 border-t border-ink-100 font-semibold">
              <span>Total / {{ per }}</span><span class="num">{{ formatIDR(sub.amount) }}</span>
            </div>
          </div>
        </div>
        <div class="panel">
          <div class="panel-header"><span class="panel-title">Info</span></div>
          <dl class="p-4 space-y-2 text-sm">
            <div class="flex justify-between gap-3"><dt class="text-ink-500">Siklus</dt><dd>Per {{ per }}</dd></div>
            <div class="flex justify-between gap-3"><dt class="text-ink-500">Jatuh tempo pertama</dt><dd>{{ formatDate(sub.anchorDate) }}</dd></div>
            <div v-if="sub.endDate" class="flex justify-between gap-3"><dt class="text-ink-500">Berakhir</dt><dd>{{ formatDate(sub.endDate) }}</dd></div>
            <div v-if="sub.notes" class="pt-2 border-t border-ink-100">
              <div class="text-xs font-semibold text-ink-500 uppercase tracking-wide mb-1">Catatan internal</div>
              <p class="whitespace-pre-line text-ink-600">{{ sub.notes }}</p>
            </div>
          </dl>
        </div>
      </div>
    </div>

    <AppModal v-if="rateForm" title="Ubah tarif" size="lg" @close="rateForm = null">
      <form class="space-y-3" @submit.prevent="saveRate">
        <p class="text-sm text-ink-600">
          Tarif baru berlaku mulai jatuh tempo periode yang belum ditagih. Invoice yang sudah terbit tidak berubah.
          Surat pemberitahuan minimal {{ NOTICE_MIN_DAYS }} hari sebelum tanggal berlaku.
        </p>
        <div class="grid grid-cols-2 gap-3">
          <div><label class="label">Tanggal pemberitahuan</label><DateInput v-model="rateForm.noticeDate" /></div>
          <div>
            <label class="label">Berlaku mulai</label>
            <AppSelect v-model="rateForm.effectiveFrom" :options="(sub.rateChangeOptions || []).map((d) => ({ value: d, label: formatDate(d) }))" placeholder="Pilih tanggal" required />
          </div>
        </div>
        <SubscriptionItemsEditor v-model="rateForm.items" :cycle-word="per" />
        <div class="text-sm">
          {{ formatIDR(sub.amount) }} → <b class="num">{{ formatIDR(newTotal) }}</b>
          <span :class="newTotal >= sub.amount ? 'text-emerald-700' : 'text-red-600'">({{ newTotal >= sub.amount ? '+' : '−' }}{{ formatIDR(Math.abs(newTotal - sub.amount)) }})</span>
        </div>
        <div><label class="label">Alasan (tampil di surat)</label><input v-model="rateForm.reason" class="input" placeholder="mis. Kenaikan biaya server & lisensi" /></div>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="rateForm = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving || !rateForm.effectiveFrom"><ArrowTrendingUpIcon class="w-4 h-4" />Jadwalkan</button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="editing" title="Ubah langganan" size="lg" @close="editing = null">
      <form class="space-y-3" @submit.prevent="saveEdit">
        <div class="grid grid-cols-1 sm:grid-cols-2 gap-3">
          <div class="sm:col-span-2"><label class="label">Nama layanan</label><input v-model="editing.name" class="input" required /></div>
          <div><label class="label">Klien</label><input v-model="editing.customerName" class="input" required /></div>
          <div><label class="label">Kontak</label><input v-model="editing.customerContact" class="input" /></div>
          <template v-if="editing.items">
            <div>
              <label class="label">Siklus</label>
              <AppSelect v-model="editing.cycle" :options="CYCLE_OPTIONS" />
            </div>
            <div><label class="label">Jatuh tempo pertama</label><DateInput v-model="editing.anchorDate" /></div>
          </template>
          <div><label class="label">Berakhir (opsional)</label><DateInput v-model="editing.endDate" /></div>
        </div>
        <SubscriptionItemsEditor v-if="editing.items" v-model="editing.items" :cycle-word="cycleLabel(editing.cycle)" />
        <p v-else class="text-xs text-ink-500">Item & tarif sudah pernah ditagih — gunakan <b>Ubah tarif</b> agar perubahan berlaku periode berikutnya dan tercatat di riwayat.</p>
        <div><label class="label">Catatan internal</label><textarea v-model="editing.notes" class="input" rows="2" /></div>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="editing = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving">Simpan</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
