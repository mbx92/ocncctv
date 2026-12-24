<script setup>
import { PlusIcon, ShareIcon, DocumentDuplicateIcon } from '@heroicons/vue/24/outline'
import { systemQuoteStatusLabel, systemQuoteStatusBadge } from '~/utils/systemQuote.js'
import { shortDate } from '~/utils/dateText.js'

// Tab Penawaran: isi satu versi, ringkasannya, dan status semua versi.
const props = defineProps({
  project: { type: Object, required: true },
  today: { type: String, required: true },
  creating: { type: Boolean, default: false },
  shareBusy: { type: Boolean, default: false }
})
const emit = defineEmits(['create', 'share'])

const quotes = computed(() => props.project.quotes || [])
const ordered = computed(() => [...quotes.value].reverse())
const oneNumber = computed(() => new Set(quotes.value.map((q) => q.number)).size < 2)
const nameOf = (q) => (oneNumber.value ? `Versi ${q.version}` : `${q.number} versi ${q.version}`)
const selectedId = ref(null)
const selected = computed(() => quotes.value.find((q) => q.id === selectedId.value)
  || quotes.value.find((q) => q.status === 'approved') || quotes.value.find((q) => q.status !== 'replaced') || quotes.value[0] || null)

const { data: detail, status } = await useAsyncData(
  () => `system-quote-view-${selected.value?.id || 0}`,
  () => (selected.value ? $fetch(`/api/system-quotes/${selected.value.id}`, { headers: useRequestHeaders(['cookie']) }) : Promise.resolve(null)),
  { watch: [selected] }
)
const d = computed(() => (detail.value?.id === selected.value?.id ? detail.value : null))
const t = computed(() => d.value?.totals || null)
const days = (n) => `${formatNumber(n || 0, (n || 0) % 1 ? 1 : 0)} hari`
const cycle = computed(() => (d.value?.recurringCycle === 'yearly' ? 'tahun' : 'bulan'))
const rolesText = (m) => m.roles.map((r) => `${r.roleName} ${days(r.days)}`).join(', ')
</script>

<template>
  <p v-if="!quotes.length" class="panel px-4 py-10 text-center text-sm text-ink-500">
    Belum ada penawaran. Susun dari template modul atau dari modul kosong.
    <span class="mt-3 block"><button type="button" class="btn-primary" :disabled="creating" @click="emit('create')"><PlusIcon />Buat penawaran</button></span>
  </p>
  <div v-else class="grid grid-cols-1 lg:grid-cols-3 gap-3 md:gap-4 items-start">
    <div class="lg:col-span-2 space-y-3 md:space-y-4 min-w-0">
      <div class="flex flex-col gap-2 sm:flex-row sm:items-center sm:justify-between">
        <div class="tab-bar min-w-0" role="group" aria-label="Versi penawaran">
          <button v-for="q in ordered" :key="q.id" type="button" class="tab" :class="q.id === selected.id ? 'tab--active' : ''" :aria-pressed="q.id === selected.id" @click="selectedId = q.id">{{ nameOf(q) }}</button>
        </div>
        <div class="flex shrink-0 items-center gap-2">
          <NuxtLink :to="`/system-projects/quotes/${selected.id}`" class="btn-secondary">{{ selected.status === 'draft' ? 'Ubah isi' : 'Buka' }}</NuxtLink>
          <button v-if="selected.status !== 'replaced'" type="button" class="btn-secondary" :disabled="creating" @click="emit('create', selected.id)"><PlusIcon />Buat versi baru</button>
          <RowMenu
            :items="[
              selected.status !== 'replaced' && { label: 'Bagikan ke klien', icon: ShareIcon, disabled: shareBusy, hint: 'Klien hanya melihat harga per modul', onClick: () => emit('share', selected) },
              { label: 'Penawaran baru', icon: DocumentDuplicateIcon, disabled: creating, hint: 'Nomor baru, mulai dari kosong', onClick: () => emit('create') }
            ]" label="Aksi penawaran"
          />
        </div>
      </div>

      <template v-if="d">
        <div class="panel overflow-hidden">
          <table class="hidden md:table table-std table-roomy">
            <thead><tr><th>Modul</th><th>Waktu</th><th>Rata-rata per hari</th><th class="text-right !pr-6">Jumlah</th></tr></thead>
            <tbody>
              <tr v-for="(m, i) in d.modules" :key="m.id">
                <td><span class="font-medium">{{ m.name }}</span><p class="text-xs text-ink-500">{{ m.description || rolesText(m) }}</p></td>
                <td class="whitespace-nowrap" :title="rolesText(m)">{{ days(t.modules[i].days) }}</td>
                <td class="whitespace-nowrap">{{ t.modules[i].days ? formatIDR(t.modules[i].price / t.modules[i].days) : '–' }}</td>
                <td class="num !pr-6 font-medium">{{ formatIDR(t.modules[i].price) }}</td>
              </tr>
            </tbody>
          </table>
          <ul class="md:hidden divide-y divide-ink-200 px-4">
            <li v-for="(m, i) in d.modules" :key="m.id" class="flex items-start justify-between gap-3 py-3.5">
              <div class="min-w-0"><p class="text-sm font-semibold break-words">{{ m.name }}</p><p class="text-xs text-ink-500">{{ m.description || rolesText(m) }}</p></div>
              <div class="shrink-0 text-right"><p class="text-sm font-medium">{{ formatIDR(t.modules[i].price) }}</p><p class="text-xs text-ink-500">{{ days(t.modules[i].days) }}</p></div>
            </li>
          </ul>
          <p v-if="!d.modules.length" class="px-4 py-10 text-center text-sm text-ink-500">Belum ada modul di versi ini.</p>
        </div>
        <section v-for="box in [{ title: 'Biaya tetap', rows: d.fixedItems }, { title: 'Biaya berulang', rows: d.recurringItems, per: true }].filter((b) => b.rows.length)" :key="box.title" class="panel p-4 md:p-6">
          <h2 class="panel-title">{{ box.title }}</h2>
          <ul class="mt-1 divide-y divide-ink-200">
            <li v-for="r in box.rows" :key="r.id" class="flex items-center gap-3 py-3">
              <div class="min-w-0 flex-1"><p class="text-sm font-semibold break-words">{{ r.name }}</p><p v-if="r.description" class="text-xs text-ink-500">{{ r.description }}</p></div>
              <span class="shrink-0 text-sm font-medium">{{ formatIDR(r.amount) }}<template v-if="box.per"> per {{ cycle }}</template></span>
            </li>
          </ul>
        </section>
      </template>
      <p v-else class="panel px-4 py-10 text-center text-sm text-ink-500">{{ status === 'error' ? 'Isi penawaran gagal dimuat.' : 'Memuat isi penawaran…' }}</p>
    </div>

    <div class="space-y-3 md:space-y-4 min-w-0">
      <section v-if="t" class="panel-dark p-4 md:p-6">
        <h2 class="text-[1.0625rem] leading-6 font-semibold tracking-[-0.01em]">Ringkasan penawaran</h2>
        <dl class="mt-3 space-y-2.5 text-sm">
          <div class="flex justify-between gap-3"><dt class="text-ink-300">Modul, {{ days(t.totalDays) }} kerja</dt><dd class="font-medium">{{ formatIDR(t.modulesTotal) }}</dd></div>
          <div class="flex justify-between gap-3"><dt class="text-ink-300">Biaya tetap</dt><dd class="font-medium">{{ formatIDR(t.fixedTotal) }}</dd></div>
          <div v-if="t.discount" class="flex justify-between gap-3"><dt class="text-ink-300">Diskon</dt><dd class="font-medium">-{{ formatIDR(t.discount) }}</dd></div>
          <div class="flex justify-between gap-3"><dt class="text-ink-300">Total</dt><dd class="font-medium">{{ formatIDR(t.total) }}</dd></div>
        </dl>
      </section>
      <section v-if="d?.terms.length" class="panel p-4 md:p-6">
        <h2 class="panel-title">Usulan termin</h2>
        <dl class="mt-3 space-y-2.5 text-sm">
          <div v-for="(term, i) in d.terms" :key="term.id" class="flex justify-between gap-3"><dt class="text-ink-500">{{ term.label }} {{ formatNumber(term.percent, term.percent % 1 ? 1 : 0) }}%</dt><dd class="font-medium">{{ formatIDR(t.termAmounts[i]) }}</dd></div>
        </dl>
      </section>
      <section class="panel p-4 md:p-6">
        <h2 class="panel-title">Status</h2>
        <ul class="mt-3 space-y-3 text-sm">
          <li v-for="q in quotes" :key="q.id" class="flex items-start justify-between gap-3">
            <div class="min-w-0"><p class="text-ink-600">{{ nameOf(q) }}</p><p class="text-xs text-ink-500 break-words">{{ shortDate(q.createdAt, today) }}<template v-if="q.changeNote">, {{ q.changeNote }}</template></p></div>
            <span class="badge shrink-0" :class="systemQuoteStatusBadge(q.status)">{{ systemQuoteStatusLabel(q.status) }}</span>
          </li>
        </ul>
      </section>
    </div>
  </div>
</template>
