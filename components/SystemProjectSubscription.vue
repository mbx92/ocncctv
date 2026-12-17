<script setup>
import { ArrowRightIcon, DocumentCheckIcon } from '@heroicons/vue/24/outline'
import { cycleLabel, periodDueDate } from '~/utils/subscriptions.js'

// Tab Langganan Proyek Sistem: rencana biaya berulang (dari penawaran
// disetujui) sebelum BAST, atau langganan yang sudah aktif sesudahnya.
const props = defineProps({ project: { type: Object, required: true } })
const emit = defineEmits(['handover'])

const exec = computed(() => props.project.execution)
const subs = computed(() => props.project.subscriptions || [])
const items = computed(() => exec.value?.approvedQuote?.recurringItems || [])
const cycle = computed(() => exec.value?.approvedQuote?.recurringCycle || 'monthly')
const total = computed(() => items.value.reduce((s, r) => s + (r.amount || 0), 0))
const cost = computed(() => items.value.reduce((s, r) => s + (r.costAmount || 0), 0))
const canHandover = computed(() => exec.value?.contractCreated && !props.project.handoverAt && !['lost', 'cancelled'].includes(props.project.stage))

// Perkiraan jadwal: jatuh tempo pertama = tanggal BAST (atau target serah terima).
const anchor = computed(() => props.project.handoverAt || props.project.targetHandoverAt || null)
const schedule = computed(() => (anchor.value ? [0, 1, 2].map((i) => periodDueDate(anchor.value, cycle.value, i)) : []))

const STATUS = {
  active: { label: 'Aktif', badge: 'bg-emerald-50 text-emerald-700' },
  paused: { label: 'Dijeda', badge: 'bg-amber-50 text-amber-700' },
  ended: { label: 'Berakhir', badge: 'bg-ink-100 text-ink-600' }
}
</script>

<template>
  <div class="space-y-4">
    <div v-if="subs.length" class="panel">
      <div class="panel-header"><span class="panel-title">Langganan proyek ini</span></div>
      <ul class="divide-y divide-ink-100">
        <li v-for="sub in subs" :key="sub.id" class="flex flex-wrap items-center gap-3 px-4 py-3">
          <div class="min-w-0 flex-1">
            <NuxtLink :to="`/subscriptions/${sub.id}`" class="font-medium hover:underline">{{ sub.name }}</NuxtLink>
            <div class="text-xs text-ink-500">
              Per {{ cycleLabel(sub.cycle) }} · mulai {{ formatDate(sub.anchorDate) }} · {{ sub.itemCount }} item
              <span v-if="sub.nextDueDate"> · jatuh tempo berikutnya {{ formatDate(sub.nextDueDate) }}</span>
            </div>
          </div>
          <span class="badge" :class="STATUS[sub.status]?.badge">{{ STATUS[sub.status]?.label || sub.status }}</span>
          <span class="font-mono tabular-nums text-sm">{{ formatIDR(sub.amount) }}/{{ cycleLabel(sub.cycle, true) }}</span>
          <NuxtLink :to="`/subscriptions/${sub.id}`" class="text-sm text-accent-700 hover:underline inline-flex items-center gap-1">
            Detail<ArrowRightIcon class="w-3.5 h-3.5" />
          </NuxtLink>
        </li>
      </ul>
    </div>

    <template v-else>
      <div class="panel">
        <div class="panel-header">
          <span class="panel-title">Rencana biaya berulang</span>
          <span class="badge bg-ink-100 text-ink-600">Belum aktif</span>
        </div>
        <div v-if="items.length" class="overflow-x-auto">
          <table class="table-std">
            <thead>
              <tr>
                <th>Item</th>
                <th class="text-right">Tarif / {{ cycleLabel(cycle) }}</th>
                <th class="text-right">Biaya internal</th>
                <th class="text-right">Margin</th>
              </tr>
            </thead>
            <tbody>
              <tr v-for="(r, i) in items" :key="i">
                <td>
                  <div>{{ r.name }}</div>
                  <div v-if="r.description" class="text-xs text-ink-500">{{ r.description }}</div>
                </td>
                <td class="num">{{ formatIDR(r.amount) }}</td>
                <td class="num text-ink-500">{{ formatIDR(r.costAmount) }}</td>
                <td class="num text-emerald-700">{{ formatIDR(r.amount - r.costAmount) }}</td>
              </tr>
              <tr class="font-semibold">
                <td>Total per {{ cycleLabel(cycle) }}</td>
                <td class="num">{{ formatIDR(total) }}</td>
                <td class="num text-ink-500">{{ formatIDR(cost) }}</td>
                <td class="num text-emerald-700">{{ formatIDR(total - cost) }}<span v-if="total" class="text-xs font-normal"> · {{ Math.round(((total - cost) / total) * 100) }}%</span></td>
              </tr>
            </tbody>
          </table>
        </div>
        <p v-else class="px-4 py-6 text-center text-sm text-ink-500">
          {{ exec?.approvedQuote ? 'Penawaran disetujui tidak punya biaya berulang.' : 'Belum ada penawaran disetujui. Biaya berulang diambil dari penawaran yang disetujui.' }}
        </p>
      </div>

      <div class="grid grid-cols-1 md:grid-cols-2 gap-4 items-start">
        <div class="panel p-4 space-y-2 text-sm">
          <div class="text-[11px] font-semibold uppercase tracking-wide text-ink-500">Aturan tagihan</div>
          <ul class="space-y-1.5 text-ink-700 list-disc pl-4">
            <li>Jatuh tempo pertama mengikuti tanggal serah terima (BAST), dibayar di muka.</li>
            <li>Tanpa prorata — tiap periode ditagih penuh.</li>
            <li>Invoice dibuat otomatis H-7 dan digabung per klien.</li>
            <li>Perubahan tarif dilakukan manual dengan surat pemberitahuan ≥ 30 hari sebelumnya.</li>
          </ul>
        </div>
        <div v-if="items.length" class="panel p-4 space-y-2 text-sm">
          <div class="text-[11px] font-semibold uppercase tracking-wide text-ink-500">Perkiraan jadwal tagihan</div>
          <template v-if="schedule.length">
            <ul class="space-y-1">
              <li v-for="(d, i) in schedule" :key="d" class="flex justify-between gap-3">
                <span>Periode {{ i + 1 }} · {{ formatDate(d) }}</span>
                <span class="font-mono tabular-nums">{{ formatIDR(total) }}</span>
              </li>
            </ul>
            <p class="text-xs text-ink-500">{{ project.handoverAt ? 'Dari tanggal BAST.' : 'Dari target serah terima — tanggal pasti mengikuti BAST.' }}</p>
          </template>
          <p v-else class="text-ink-500">Isi target serah terima untuk melihat perkiraan jadwal.</p>
          <button v-if="canHandover" type="button" class="btn-primary mt-1" @click="emit('handover')">
            <DocumentCheckIcon class="w-4 h-4" />Catat BAST
          </button>
        </div>
      </div>
    </template>
  </div>
</template>
