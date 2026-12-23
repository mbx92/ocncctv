<script setup>
import { CheckIcon, MagnifyingGlassIcon } from '@heroicons/vue/24/outline'

const props = defineProps({
  projects: { type: Array, default: () => [] },
  companyName: { type: String, default: '' },
  syncing: { type: Boolean, default: false }
})
const emit = defineEmits(['close', 'sync'])

const search = ref('')
const page = ref(1)
const pageSize = ref(30)
const selected = ref(new Set())
const searchEl = ref(null)

watch(
  () => props.projects,
  (list) => {
    selected.value = new Set((list || []).map((p) => p.erpProjectId))
  },
  { immediate: true }
)

const filtered = computed(() => {
  const q = search.value.trim().toLowerCase()
  return (props.projects || []).filter((p) => {
    if (!q) return true
    const hay = [p.name, p.customerName, p.erpProjectId].filter(Boolean).join(' ').toLowerCase()
    return hay.includes(q)
  })
})

const total = computed(() => filtered.value.length)
const totalPages = computed(() => Math.max(1, Math.ceil(total.value / pageSize.value)))
const rangeStart = computed(() => (total.value ? (page.value - 1) * pageSize.value + 1 : 0))
const rangeEnd = computed(() => Math.min(page.value * pageSize.value, total.value))
const paged = computed(() => {
  const start = (page.value - 1) * pageSize.value
  return filtered.value.slice(start, start + pageSize.value)
})
const selectedCount = computed(() => selected.value.size)
const allFilteredSelected = computed(
  () => filtered.value.length > 0 && filtered.value.every((p) => selected.value.has(p.erpProjectId))
)
const newCount = computed(() => props.projects.filter((p) => p.syncAction === 'new').length)
const updateCount = computed(() => props.projects.filter((p) => p.syncAction === 'update').length)

watch([search, pageSize], () => {
  page.value = 1
})

onMounted(() => {
  nextTick(() => searchEl.value?.focus())
})

function isSelected(id) {
  return selected.value.has(id)
}

function toggle(project) {
  const next = new Set(selected.value)
  if (next.has(project.erpProjectId)) next.delete(project.erpProjectId)
  else next.add(project.erpProjectId)
  selected.value = next
}

function toggleAllFiltered() {
  const next = new Set(selected.value)
  if (allFilteredSelected.value) {
    for (const project of filtered.value) next.delete(project.erpProjectId)
  } else {
    for (const project of filtered.value) next.add(project.erpProjectId)
  }
  selected.value = next
}

function clearSelected() {
  selected.value = new Set()
}

function confirmSync() {
  if (!selectedCount.value || props.syncing) return
  emit('sync', [...selected.value])
}

function requestClose() {
  if (props.syncing) return
  emit('close')
}
const STATUS = { new: { label: 'Baru', badge: 'bg-green-100 text-green-700' }, update: { label: 'Pembaruan', badge: 'bg-accent-100 text-accent-700' } }
const subtitle = computed(() => {
  const n = [newCount.value && `${newCount.value} baru`, updateCount.value && `${updateCount.value} pembaruan`].filter(Boolean).join(' dan ')
  return [props.companyName, `${props.projects.length} proyek selesai`, n].filter(Boolean).join(', ')
})
const statusOf = (p) => STATUS[p.syncAction === 'new' ? 'new' : 'update']
</script>

<template>
  <AppModal title="Pilih proyek dari ERP" :subtitle="subtitle" size="lg" @close="requestClose">
    <div class="flex max-h-[min(68dvh,38rem)] flex-col gap-3">
      <div class="relative shrink-0"><MagnifyingGlassIcon class="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-ink-400" /><input ref="searchEl" v-model="search" class="input pl-9" type="search" autocomplete="off" placeholder="Nama proyek, pelanggan, atau ID" aria-label="Cari proyek" /></div>
      <label class="flex shrink-0 items-center gap-3 py-1 text-sm font-medium"><input type="checkbox" class="h-5 w-5 accent-accent-500" :checked="allFilteredSelected" :disabled="!filtered.length" @change="toggleAllFiltered" />Pilih semua{{ search ? ' yang cocok' : '' }} ({{ filtered.length }})</label>
      <div class="min-h-0 flex-1 overflow-y-auto rounded-panel border border-ink-200">
        <p v-if="!filtered.length" class="px-4 py-10 text-center text-sm text-ink-500">{{ projects.length ? 'Tidak ada proyek yang cocok.' : 'Tidak ada proyek selesai di ERP.' }}</p>
        <ul v-else class="divide-y divide-ink-200">
          <li v-for="project in paged" :key="project.erpProjectId">
            <label class="grid cursor-pointer grid-cols-[1.25rem_minmax(0,1fr)_auto] items-start gap-x-3 px-4 py-3 text-sm hover:bg-ink-50 md:grid-cols-[1.25rem_minmax(0,1.4fr)_minmax(0,1fr)_5.5rem_7rem] md:items-center">
              <input type="checkbox" class="mt-0.5 h-5 w-5 accent-accent-500 md:mt-0" :checked="isSelected(project.erpProjectId)" @change="toggle(project)" />
              <span class="min-w-0"><span class="block font-medium break-words">{{ project.name }}</span><span class="block text-xs text-ink-500 break-words">{{ project.erpProjectId }}, {{ project.itemCount }} item, {{ project.wageCount }} upah</span><span class="block text-xs text-ink-500 md:hidden">{{ [project.customerName, project.completedAt && `selesai ${formatDate(project.completedAt)}`].filter(Boolean).join(', ') }}</span></span>
              <span class="hidden min-w-0 md:block"><span class="block break-words">{{ project.customerName || 'Tanpa pelanggan' }}</span><span v-if="project.completedAt" class="block text-xs text-ink-500">selesai {{ formatDate(project.completedAt) }}</span></span>
              <span class="hidden md:block"><span class="badge" :class="statusOf(project).badge">{{ statusOf(project).label }}</span></span>
              <span class="text-right"><span class="block font-medium whitespace-nowrap">{{ project.erpTotalValue ? formatIDR(project.erpTotalValue) : '–' }}</span><span class="badge mt-1 md:hidden" :class="statusOf(project).badge">{{ statusOf(project).label }}</span></span>
            </label>
          </li>
        </ul>
        <AppPagination v-if="total > 30" v-model:page="page" v-model:page-size="pageSize" :total-pages="totalPages" :total="total" :range-start="rangeStart" :range-end="rangeEnd" :page-size-options="[30, 50, 100]" />
      </div>
      <div class="flex shrink-0 flex-wrap items-center justify-between gap-2">
        <p class="text-sm text-ink-500">{{ selectedCount ? `${selectedCount} proyek dipilih` : 'Belum ada yang dipilih' }} <button v-if="selectedCount && !syncing" type="button" class="link-action ml-1" @click="clearSelected">Kosongkan</button></p>
        <div class="flex gap-2 max-sm:w-full max-sm:[&>*]:flex-1"><button type="button" class="btn-secondary" :disabled="syncing" @click="requestClose">Batal</button><button type="button" class="btn-primary" :disabled="!selectedCount || syncing" @click="confirmSync"><CheckIcon />{{ syncing ? 'Menyinkronkan…' : `Sinkronkan ${selectedCount} proyek` }}</button></div>
      </div>
    </div>
  </AppModal>
</template>
