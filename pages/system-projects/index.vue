<script setup>
import { PlusIcon, CheckIcon, XMarkIcon, Squares2X2Icon, MagnifyingGlassIcon } from '@heroicons/vue/24/outline'
import { SYSTEM_PROJECT_STAGES, SYSTEM_PROJECT_CLOSED_STAGES, systemStageLabel, systemStageBadge, systemQuoteStatusLabel } from '~/utils/systemQuote.js'

useHead({ title: 'Proyek Sistem' })

const { data: projects } = await useFetch('/api/system-projects', { default: () => [] })

const stageFilter = ref('all')
const search = ref('')

const OPEN_PIPELINE = ['prospect', 'quote']
const RUNNING = ['deal', 'development', 'uat']

const kpis = computed(() => {
  const list = projects.value || []
  const pipeline = list.filter((p) => OPEN_PIPELINE.includes(p.stage))
  const running = list.filter((p) => RUNNING.includes(p.stage))
  const maint = list.filter((p) => ['handover', 'maintenance'].includes(p.stage))
  return {
    pipelineCount: pipeline.length,
    pipelineValue: pipeline.reduce((s, p) => s + (p.latestQuote?.total ?? p.estimatedValue ?? 0), 0),
    runningCount: running.length,
    runningValue: running.reduce((s, p) => s + (p.latestQuote?.total ?? 0), 0),
    maintCount: maint.length,
    monthlyRecurring: maint.reduce((s, p) => {
      const q = p.latestQuote
      if (!q) return s
      return s + (q.recurringCycle === 'yearly' ? Math.round(q.recurringTotal / 12) : q.recurringTotal)
    }, 0)
  }
})

const stageCounts = computed(() => {
  const map = {}
  for (const p of projects.value || []) map[p.stage] = (map[p.stage] || 0) + 1
  return map
})

const filtered = computed(() => {
  const q = search.value.trim().toLowerCase()
  return (projects.value || []).filter((p) => {
    if (stageFilter.value === 'open' && !OPEN_PIPELINE.includes(p.stage)) return false
    if (!['all', 'open'].includes(stageFilter.value) && p.stage !== stageFilter.value) return false
    if (q && !`${p.name} ${p.customerName} ${p.latestQuote?.number || ''}`.toLowerCase().includes(q)) return false
    return true
  })
})

const { page, pageSize, paged, total, totalPages, rangeStart, rangeEnd } = usePagination(filtered)

const showForm = ref(false)
const saving = ref(false)
const errorMsg = ref('')
const form = ref({})

function openAdd() {
  form.value = { name: '', customerName: '', customerContact: '', picName: '', kind: '', estimatedValue: null, nextAction: '', nextActionDate: '' }
  errorMsg.value = ''
  showForm.value = true
}

async function save() {
  saving.value = true
  errorMsg.value = ''
  try {
    const created = await $fetch('/api/system-projects', { method: 'POST', body: form.value })
    showForm.value = false
    await navigateTo(`/system-projects/${created.id}`)
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal menyimpan'
  } finally {
    saving.value = false
  }
}

function isOverdue(date) {
  return date && date < new Date().toISOString().slice(0, 10)
}

</script>

<template>
  <div class="space-y-4">
    <div class="flex items-center justify-between gap-2 flex-wrap">
      <div>
        <h1 class="text-xl font-bold">Proyek Sistem</h1>
        <p class="text-sm text-ink-500">Penjualan & pengembangan sistem/aplikasi: prospek → penawaran → deal → serah terima.</p>
      </div>
      <div class="flex gap-2">
        <NuxtLink to="/system-projects/templates" class="btn-secondary">
          <Squares2X2Icon class="w-4 h-4" /><span class="hidden sm:inline">Template modul</span>
        </NuxtLink>
        <button class="btn-primary" @click="openAdd">
          <PlusIcon class="w-4 h-4" /><span class="hidden sm:inline">Proyek baru</span><span class="sm:hidden">Tambah</span>
        </button>
      </div>
    </div>

    <div class="grid grid-cols-2 lg:grid-cols-3 gap-3">
      <div class="panel p-3">
        <div class="text-xs text-ink-500">Pipeline (prospek & penawaran)</div>
        <div class="text-lg font-bold font-mono tabular-nums">{{ formatIDR(kpis.pipelineValue) }}</div>
        <div class="text-xs text-ink-400">{{ kpis.pipelineCount }} proyek</div>
      </div>
      <div class="panel p-3">
        <div class="text-xs text-ink-500">Sedang dikerjakan</div>
        <div class="text-lg font-bold font-mono tabular-nums">{{ formatIDR(kpis.runningValue) }}</div>
        <div class="text-xs text-ink-400">{{ kpis.runningCount }} proyek (deal, pengembangan, UAT)</div>
      </div>
      <div class="panel p-3 col-span-2 lg:col-span-1">
        <div class="text-xs text-ink-500">Pendapatan berulang / bulan</div>
        <div class="text-lg font-bold font-mono tabular-nums">{{ formatIDR(kpis.monthlyRecurring) }}</div>
        <div class="text-xs text-ink-400">{{ kpis.maintCount }} sistem dalam pemeliharaan</div>
      </div>
    </div>

    <div class="flex flex-wrap items-center gap-2">
      <button
        v-for="opt in [{ value: 'all', label: 'Semua' }, { value: 'open', label: 'Pipeline' }, ...SYSTEM_PROJECT_STAGES, ...SYSTEM_PROJECT_CLOSED_STAGES]"
        :key="opt.value"
        type="button"
        class="px-3 py-1 rounded-full text-xs font-medium border"
        :class="stageFilter === opt.value ? 'bg-ink-900 text-white border-ink-900' : 'bg-white text-ink-600 border-ink-200 hover:border-ink-400'"
        @click="stageFilter = opt.value; page = 1"
      >
        {{ opt.label }}<span v-if="stageCounts[opt.value]" class="ml-1 opacity-70">{{ stageCounts[opt.value] }}</span>
      </button>
      <div class="relative ml-auto w-full sm:w-64">
        <MagnifyingGlassIcon class="w-4 h-4 absolute left-2.5 top-1/2 -translate-y-1/2 text-ink-400" />
        <input v-model="search" class="input pl-8" placeholder="Cari proyek, klien, nomor…" @input="page = 1" />
      </div>
    </div>

    <div class="md:hidden space-y-2">
      <NuxtLink v-for="p in paged" :key="p.id" :to="`/system-projects/${p.id}`" class="panel p-3 block space-y-1">
        <div class="flex items-start justify-between gap-2">
          <div class="font-medium">{{ p.name }}</div>
          <span class="badge shrink-0" :class="systemStageBadge(p.stage)">{{ systemStageLabel(p.stage) }}</span>
        </div>
        <div class="text-xs text-ink-500">{{ p.customerName }}</div>
        <div class="text-xs text-ink-600">
          <span v-if="p.latestQuote" class="num">{{ formatIDR(p.latestQuote.total) }}</span>
          <span v-else-if="p.estimatedValue" class="num text-ink-400">± {{ formatIDR(p.estimatedValue) }}</span>
          <span v-if="p.nextAction"> · {{ p.nextAction }}</span>
        </div>
      </NuxtLink>
      <p v-if="!total" class="panel p-6 text-center text-sm text-ink-500">Belum ada proyek sistem.</p>
    </div>

    <div class="panel hidden md:block">
      <div class="overflow-x-auto">
        <table class="table-std">
          <thead>
            <tr>
              <th>Proyek</th>
              <th>Tahap</th>
              <th>Penawaran terakhir</th>
              <th class="text-right">Nilai</th>
              <th>Langkah berikutnya</th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="p in paged" :key="p.id">
              <td>
                <NuxtLink :to="`/system-projects/${p.id}`" class="font-medium hover:underline">{{ p.name }}</NuxtLink>
                <div class="text-xs text-ink-500">{{ p.customerName }}<span v-if="p.kind"> · {{ p.kind }}</span></div>
              </td>
              <td><span class="badge" :class="systemStageBadge(p.stage)">{{ systemStageLabel(p.stage) }}</span></td>
              <td class="text-sm">
                <template v-if="p.latestQuote">
                  <span class="font-mono text-xs">{{ p.latestQuote.number }} v{{ p.latestQuote.version }}</span>
                  <span class="text-xs text-ink-500"> · {{ systemQuoteStatusLabel(p.latestQuote.status) }}</span>
                </template>
                <span v-else class="text-ink-400">—</span>
              </td>
              <td class="num">
                <template v-if="p.latestQuote">
                  {{ formatIDR(p.latestQuote.total) }}
                  <div v-if="p.latestQuote.recurringTotal" class="text-xs text-ink-500">+ {{ formatIDR(p.latestQuote.recurringTotal) }}/{{ p.latestQuote.recurringCycle === 'yearly' ? 'thn' : 'bln' }}</div>
                </template>
                <span v-else-if="p.estimatedValue" class="text-ink-400">± {{ formatIDR(p.estimatedValue) }}</span>
                <span v-else class="text-ink-400">—</span>
              </td>
              <td class="text-sm">
                <div v-if="p.nextAction">{{ p.nextAction }}</div>
                <div v-if="p.nextActionDate" class="text-xs" :class="isOverdue(p.nextActionDate) ? 'text-red-600 font-medium' : 'text-ink-500'">
                  {{ formatDate(p.nextActionDate) }}
                </div>
                <span v-if="!p.nextAction && !p.nextActionDate" class="text-ink-400">—</span>
              </td>
            </tr>
            <tr v-if="!total">
              <td colspan="5" class="text-center text-ink-500 py-6">Belum ada proyek sistem.</td>
            </tr>
          </tbody>
        </table>
      </div>
      <AppPagination
        v-model:page="page"
        v-model:pageSize="pageSize"
        :total-pages="totalPages"
        :total="total"
        :range-start="rangeStart"
        :range-end="rangeEnd"
      />
    </div>

    <AppModal v-if="showForm" title="Proyek sistem baru" @close="showForm = false">
      <form class="space-y-3" @submit.prevent="save">
        <div>
          <label class="label">Nama proyek</label>
          <input v-model="form.name" class="input" required placeholder="Sistem kasir & stok Toko Maju" />
        </div>
        <div class="grid grid-cols-1 sm:grid-cols-2 gap-3">
          <div>
            <label class="label">Klien</label>
            <input v-model="form.customerName" class="input" required placeholder="CV Maju Jaya" />
          </div>
          <div>
            <label class="label">Kontak klien</label>
            <input v-model="form.customerContact" class="input" placeholder="Nama / no. HP" />
          </div>
          <div>
            <label class="label">Jenis sistem</label>
            <input v-model="form.kind" class="input" placeholder="Web app, Android, integrasi…" />
          </div>
          <div>
            <label class="label">PIC internal</label>
            <input v-model="form.picName" class="input" />
          </div>
          <div>
            <label class="label">Perkiraan nilai (opsional)</label>
            <IdrInput :model-value="form.estimatedValue ?? 0" @update:model-value="(v) => (form.estimatedValue = v || null)" />
          </div>
        </div>
        <div class="grid grid-cols-1 sm:grid-cols-[1fr_auto] gap-3">
          <div>
            <label class="label">Langkah berikutnya</label>
            <input v-model="form.nextAction" class="input" placeholder="Meeting kebutuhan" />
          </div>
          <div>
            <label class="label">Tanggal</label>
            <DateInput v-model="form.nextActionDate" />
          </div>
        </div>
        <p v-if="errorMsg" class="text-sm text-red-600">{{ errorMsg }}</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="showForm = false"><XMarkIcon class="w-4 h-4" />Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving">
            <CheckIcon class="w-4 h-4" />{{ saving ? 'Menyimpan…' : 'Buat proyek' }}
          </button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
