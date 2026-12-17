<script setup>
import { ArrowRightIcon, BanknotesIcon, DocumentTextIcon } from '@heroicons/vue/24/outline'
import { systemQuoteStatusLabel } from '~/utils/systemQuote.js'
import { monthlyEquivalent } from '~/utils/subscriptions.js'

// Panel kanan Proyek Sistem: keuangan, tagihan (termin berikutnya) dan
// rencana langganan setelah serah terima.
const props = defineProps({ project: { type: Object, required: true } })
const emit = defineEmits(['go', 'handover'])

const exec = computed(() => props.project.execution)
const s = computed(() => exec.value?.summary || {})
const contract = computed(() => !!exec.value?.contractCreated)

const activeQuote = computed(() => {
  const qs = props.project.quotes || []
  return qs.find((q) => q.status === 'approved') || qs.find((q) => q.status !== 'replaced') || null
})

const margin = computed(() => (s.value.contractValue > 0 ? Math.round((s.value.grossProfit / s.value.contractValue) * 100) : 0))

function localToday() {
  const d = new Date()
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}

// Termin berikutnya: yang sudah ditagih (jatuh tempo terdekat), kalau tidak ada
// termin rencana pertama.
const nextPayment = computed(() => {
  const pays = exec.value?.payments || []
  const invoiced = pays.filter((p) => p.status === 'invoiced')
    .sort((a, b) => String(a.dueDate || '9999').localeCompare(String(b.dueDate || '9999')))[0]
  return invoiced || pays.find((p) => p.status === 'planned') || null
})
const nextOverdue = computed(() => nextPayment.value?.status === 'invoiced' && nextPayment.value.dueDate && nextPayment.value.dueDate < localToday())
const fullyPaid = computed(() => contract.value && s.value.contractValue > 0 && s.value.remaining <= 0)

const cycleWord = computed(() => (exec.value?.approvedQuote?.recurringCycle === 'yearly' ? 'tahun' : 'bulan'))
const recurringItems = computed(() => exec.value?.approvedQuote?.recurringItems || [])
const activeSub = computed(() => (props.project.subscriptions || []).find((x) => x.status !== 'ended') || null)
</script>

<template>
  <div class="space-y-4">
    <!-- Keuangan -->
    <div v-if="contract" class="panel">
      <div class="panel-header"><span class="panel-title">Keuangan proyek</span></div>
      <dl class="text-sm">
        <div class="flex justify-between gap-3 px-4 py-2">
          <dt class="text-ink-600">Nilai kontrak</dt><dd class="num">{{ formatIDR(s.quoteValue) }}</dd>
        </div>
        <div v-if="s.approvedCrTotal" class="flex justify-between gap-3 px-4 py-2">
          <dt class="text-ink-600">Change request</dt><dd class="num">+ {{ formatIDR(s.approvedCrTotal) }}</dd>
        </div>
        <div class="flex justify-between gap-3 px-4 py-2 border-t border-ink-100 font-semibold">
          <dt>Total tagihan</dt><dd class="num">{{ formatIDR(s.contractValue) }}</dd>
        </div>
        <div class="flex justify-between gap-3 px-4 py-2">
          <dt class="text-ink-600">Biaya tercatat</dt>
          <dd class="num" :class="s.expenseTotal ? 'text-red-600' : 'text-ink-400'">{{ s.expenseTotal ? '− ' : '' }}{{ formatIDR(s.expenseTotal) }}</dd>
        </div>
        <div class="flex items-baseline justify-between gap-3 px-4 py-2 border-t border-ink-100">
          <dt class="text-ink-600">Perkiraan laba</dt>
          <dd class="text-xl font-bold font-mono tabular-nums" :class="s.grossProfit >= 0 ? 'text-emerald-700' : 'text-red-600'">{{ formatIDR(s.grossProfit) }}</dd>
        </div>
        <div class="flex justify-between gap-3 px-4 pb-2">
          <dt class="text-ink-600">Margin</dt><dd class="font-mono text-sm tabular-nums text-emerald-700">{{ margin }}%</dd>
        </div>
        <div v-if="s.estimatedCost" class="flex justify-between gap-3 px-4 pb-2 text-xs text-ink-500">
          <dt>Estimasi biaya tim (penawaran)</dt><dd class="font-mono tabular-nums">{{ formatIDR(s.estimatedCost) }}</dd>
        </div>
        <div class="px-4 pb-3">
          <button type="button" class="text-xs text-accent-700 hover:underline inline-flex items-center gap-1" @click="emit('go', 'biaya')">
            Lihat biaya proyek ({{ exec.expenses.length }})<ArrowRightIcon class="w-3 h-3" />
          </button>
        </div>
      </dl>
    </div>

    <div v-else class="panel p-4 space-y-1">
      <div class="text-[11px] font-semibold uppercase tracking-wide text-ink-500">Nilai proyek</div>
      <div class="text-2xl font-bold font-mono tabular-nums">{{ formatIDR(activeQuote?.total ?? project.estimatedValue ?? 0) }}</div>
      <div v-if="activeQuote" class="text-xs text-ink-500">{{ activeQuote.number }} v{{ activeQuote.version }} · {{ systemQuoteStatusLabel(activeQuote.status) }}</div>
      <div v-else-if="project.estimatedValue" class="text-xs text-ink-500">Perkiraan awal</div>
      <div v-else class="text-xs text-ink-500">Belum ada penawaran</div>
      <div v-if="activeQuote?.recurringTotal" class="text-sm pt-2">
        + <span class="font-mono tabular-nums">{{ formatIDR(activeQuote.recurringTotal) }}</span> / {{ activeQuote.recurringCycle === 'yearly' ? 'tahun' : 'bulan' }} setelah serah terima
      </div>
    </div>

    <!-- Tagihan -->
    <div v-if="contract" class="panel overflow-hidden">
      <div class="panel-header">
        <span class="panel-title">Tagihan</span>
        <span class="badge" :class="fullyPaid ? 'bg-emerald-50 text-emerald-700' : s.overdue ? 'bg-red-50 text-red-700' : 'bg-amber-50 text-amber-700'">
          {{ fullyPaid ? 'Lunas' : s.overdue ? 'Lewat jatuh tempo' : 'Belum lunas' }}
        </span>
      </div>
      <dl class="text-sm px-4 py-2 space-y-1.5">
        <div class="flex justify-between gap-3"><dt class="text-ink-600">Terbayar</dt><dd class="num">{{ formatIDR(s.paid) }}</dd></div>
        <div class="flex justify-between gap-3 font-semibold"><dt>Sisa tagihan</dt><dd class="num">{{ formatIDR(s.remaining) }}</dd></div>
      </dl>
      <div class="px-4 pb-3">
        <div class="h-1.5 rounded-full bg-ink-100 overflow-hidden">
          <div class="h-full" :class="fullyPaid ? 'bg-emerald-700' : 'bg-teal-600'" :style="{ width: `${Math.min(s.paidPercent, 100)}%` }" />
        </div>
        <div class="text-[11px] text-ink-500 mt-1">{{ s.paidPercent }}% dari total tagihan<span v-if="s.unscheduled"> · {{ formatIDR(s.unscheduled) }} belum dijadwalkan</span></div>
      </div>
      <div v-if="nextPayment" class="border-t border-ink-100 bg-ink-50/70 px-4 py-3 space-y-2">
        <div class="flex items-start justify-between gap-3">
          <div class="min-w-0">
            <div class="text-sm font-semibold">{{ nextPayment.label }}<span v-if="nextPayment.trigger" class="font-normal text-ink-500"> · {{ nextPayment.trigger }}</span></div>
            <div class="text-xs" :class="nextOverdue ? 'text-red-600' : 'text-ink-500'">
              <template v-if="nextPayment.status === 'invoiced'">
                <span class="font-mono">{{ nextPayment.invoiceNumber }}</span><span v-if="nextPayment.dueDate"> · jatuh tempo {{ formatDate(nextPayment.dueDate) }}</span>
              </template>
              <template v-else>Rencana — belum ditagihkan</template>
            </div>
          </div>
          <span class="font-mono text-sm tabular-nums shrink-0">{{ formatIDR(nextPayment.amount) }}</span>
        </div>
        <div class="flex flex-wrap gap-2">
          <button
            v-if="nextPayment.status === 'invoiced'"
            type="button"
            class="btn-secondary"
            @click="emit('go', 'termin', `pay-${nextPayment.id}`)"
          >
            <BanknotesIcon class="w-4 h-4" />Catat pembayaran
          </button>
          <button v-else type="button" class="btn-secondary" @click="emit('go', 'termin', `invoice-${nextPayment.id}`)">
            <DocumentTextIcon class="w-4 h-4" />Tagihkan
          </button>
          <button type="button" class="btn-secondary" @click="emit('go', 'termin')">Semua termin</button>
        </div>
      </div>
    </div>

    <!-- Setelah serah terima -->
    <div v-if="activeSub || recurringItems.length" class="panel">
      <div class="panel-header">
        <span class="panel-title">Setelah serah terima</span>
        <span class="badge" :class="activeSub ? 'bg-emerald-50 text-emerald-700' : 'bg-ink-100 text-ink-600'">{{ activeSub ? 'Aktif' : 'Belum aktif' }}</span>
      </div>
      <template v-if="activeSub">
        <dl class="text-sm px-4 py-2 space-y-1.5">
          <div class="flex justify-between gap-3"><dt class="text-ink-600">Tarif</dt><dd class="num">{{ formatIDR(activeSub.amount) }}/{{ activeSub.cycle === 'yearly' ? 'thn' : 'bln' }}</dd></div>
          <div v-if="activeSub.nextDueDate" class="flex justify-between gap-3"><dt class="text-ink-600">Jatuh tempo berikutnya</dt><dd>{{ formatDate(activeSub.nextDueDate) }}</dd></div>
          <div v-if="activeSub.cycle === 'yearly'" class="flex justify-between gap-3 text-xs text-ink-500"><dt>Setara per bulan</dt><dd class="font-mono">{{ formatIDR(monthlyEquivalent(activeSub.amount, 'yearly')) }}</dd></div>
        </dl>
        <div class="px-4 pb-3">
          <NuxtLink :to="`/subscriptions/${activeSub.id}`" class="text-xs text-accent-700 hover:underline inline-flex items-center gap-1">
            Buka langganan<ArrowRightIcon class="w-3 h-3" />
          </NuxtLink>
        </div>
      </template>
      <template v-else>
        <dl class="text-sm">
          <div v-for="(r, i) in recurringItems" :key="i" class="flex justify-between gap-3 px-4 py-1.5">
            <dt class="text-ink-600 truncate">{{ r.name }}</dt><dd class="num">{{ formatIDR(r.amount) }}</dd>
          </div>
          <div class="flex justify-between gap-3 px-4 py-2 border-t border-ink-100 font-semibold">
            <dt>Total per {{ cycleWord }}</dt><dd class="num">{{ formatIDR(s.recurringTotal) }}</dd>
          </div>
        </dl>
        <p class="px-4 pb-3 text-xs text-ink-500">Langganan dibuat saat BAST dicatat. Jatuh tempo ikut tanggal serah terima, dibayar di muka.</p>
      </template>
    </div>
  </div>
</template>
