<script setup>
import { DocumentTextIcon } from '@heroicons/vue/24/outline'
import { SUBSCRIPTION_STATUSES, cycleLabel, periodDueDate } from '~/utils/subscriptions.js'

// Tab Langganan Proyek Sistem: rencana biaya berulang (dari penawaran
// disetujui) sebelum BAST, atau langganan yang sudah aktif sesudahnya.
const props = defineProps({ project: { type: Object, required: true }, today: { type: String, required: true } })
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
const schedule = computed(() => (anchor.value ? [0, 1, 2, 3].map((i) => periodDueDate(anchor.value, cycle.value, i)) : []))

const RULES = [
  'Jatuh tempo pertama mengikuti tanggal serah terima, dibayar di muka.',
  'Tiap periode ditagih penuh, tanpa hitungan per hari.',
  'Invoice terbit 7 hari sebelum jatuh tempo dan digabung per klien.',
  'Perubahan tarif lewat surat pemberitahuan, paling lambat 30 hari sebelumnya.'
]
</script>

<template>
  <section v-if="subs.length" class="panel p-4 md:p-6">
    <h2 class="panel-title">Langganan proyek ini</h2>
    <ul class="mt-1 divide-y divide-ink-200">
      <li v-for="sub in subs" :key="sub.id" class="py-3">
        <NuxtLink :to="`/subscriptions/${sub.id}`" class="group flex items-start gap-3">
          <span class="min-w-0 flex-1">
            <span class="block text-sm font-semibold break-words group-hover:text-accent-600">{{ sub.name }}</span>
            <span class="block text-xs text-ink-500">Mulai {{ formatDate(sub.anchorDate) }}, {{ sub.itemCount }} item<template v-if="sub.nextDueDate && sub.status === 'active'">, tempo berikutnya {{ formatDate(sub.nextDueDate) }}</template></span>
          </span>
          <span class="shrink-0 text-right"><span class="block text-sm font-medium">{{ formatIDR(sub.amount) }} per {{ cycleLabel(sub.cycle) }}</span><span class="badge mt-1" :class="SUBSCRIPTION_STATUSES[sub.status]?.badge">{{ SUBSCRIPTION_STATUSES[sub.status]?.label || sub.status }}</span></span>
        </NuxtLink>
      </li>
    </ul>
  </section>

  <div v-else class="grid grid-cols-1 lg:grid-cols-3 gap-3 md:gap-4 items-start">
    <div class="lg:col-span-2 space-y-3 md:space-y-4 min-w-0">
      <section class="panel p-4 md:p-6">
        <div class="flex items-center justify-between gap-3"><h2 class="panel-title">Rencana biaya berulang</h2><span class="badge bg-ink-100 text-ink-600">Belum aktif</span></div>
        <p class="mt-2 text-sm text-ink-500">{{ items.length ? 'Diambil dari penawaran yang disetujui. Langganan dibuat saat serah terima dicatat.' : exec?.approvedQuote ? 'Penawaran yang disetujui tidak punya biaya berulang.' : 'Belum ada penawaran yang disetujui. Biaya berulang diambil dari sana.' }}</p>
      </section>
      <div v-if="items.length" class="panel overflow-hidden">
        <table class="hidden md:table table-std table-roomy">
          <thead><tr><th>Item</th><th class="text-right">Tarif per {{ cycleLabel(cycle) }}</th><th class="text-right">Biaya internal</th><th class="text-right !pr-6">Margin</th></tr></thead>
          <tbody>
            <tr v-for="(r, i) in items" :key="i">
              <td><span class="font-medium">{{ r.name }}</span><p v-if="r.description" class="text-xs text-ink-500">{{ r.description }}</p></td>
              <td class="num">{{ formatIDR(r.amount) }}</td><td class="num">{{ formatIDR(r.costAmount) }}</td><td class="num !pr-6">{{ formatIDR(r.amount - r.costAmount) }}</td>
            </tr>
            <tr>
              <td><span class="font-semibold">Total per {{ cycleLabel(cycle) }}</span><p v-if="total" class="text-xs text-ink-500">Margin {{ Math.round(((total - cost) / total) * 100) }}%</p></td>
              <td class="num font-semibold">{{ formatIDR(total) }}</td><td class="num font-semibold">{{ formatIDR(cost) }}</td><td class="num !pr-6 font-semibold">{{ formatIDR(total - cost) }}</td>
            </tr>
          </tbody>
        </table>
        <ul class="md:hidden divide-y divide-ink-200 px-4">
          <li v-for="(r, i) in [...items, { name: `Total per ${cycleLabel(cycle)}`, amount: total, costAmount: cost }]" :key="i" class="flex items-start justify-between gap-3 py-3.5">
            <div class="min-w-0"><p class="text-sm font-semibold break-words">{{ r.name }}</p><p class="text-xs text-ink-500">Biaya {{ formatIDR(r.costAmount) }}, margin {{ formatIDR(r.amount - r.costAmount) }}</p></div>
            <span class="shrink-0 text-sm font-medium">{{ formatIDR(r.amount) }}</span>
          </li>
        </ul>
      </div>
      <section class="panel p-4 md:p-6">
        <h2 class="panel-title">Aturan tagihan</h2>
        <ul class="mt-2 space-y-2 text-sm text-ink-600"><li v-for="r in RULES" :key="r">{{ r }}</li></ul>
      </section>
    </div>
    <div class="space-y-3 md:space-y-4 min-w-0">
      <section v-if="items.length" class="panel-dark p-4 md:p-6">
        <h2 class="text-[1.0625rem] leading-6 font-semibold tracking-[-0.01em]">Perkiraan jadwal tagihan</h2>
        <dl v-if="schedule.length" class="mt-3 space-y-2.5 text-sm">
          <div v-for="d in schedule" :key="d" class="flex justify-between gap-3"><dt class="text-ink-300">{{ formatDate(d) }}</dt><dd class="font-medium">{{ formatIDR(total) }}</dd></div>
        </dl>
        <p class="mt-3 text-xs text-ink-300">{{ !schedule.length ? 'Isi target serah terima untuk melihat perkiraan jadwal.' : project.handoverAt ? 'Dihitung dari tanggal BAST.' : 'Dihitung dari target serah terima. Tanggal pasti mengikuti BAST.' }}</p>
      </section>
      <section v-if="canHandover" class="panel p-4 md:p-6">
        <h2 class="panel-title">{{ items.length ? 'Aktifkan langganan' : 'Serah terima' }}</h2>
        <p class="mt-2 text-sm text-ink-500">Catat berita acara serah terima (BAST){{ items.length ? ' supaya langganan mulai berjalan.' : ' saat pekerjaan diserahkan.' }}</p>
        <button type="button" class="btn-primary mt-4" @click="emit('handover')"><DocumentTextIcon />Catat BAST</button>
      </section>
    </div>
  </div>
</template>
