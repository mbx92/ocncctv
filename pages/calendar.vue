<script setup>
import { NuxtLink } from '#components'
import { CheckIcon, ChevronLeftIcon, ChevronRightIcon, PlusIcon, TrashIcon } from '@heroicons/vue/24/outline'
import { normalizeProductStatus } from '~/utils/productStatus.js'
import {
  CALENDAR_EVENT_KINDS,
  calendarEventKindLabel,
  calendarEventKindClass,
  calendarEventKindDot,
  normalizeCalendarEventKind
} from '~/utils/calendarEvent.js'

const MONTHS_LONG = [
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember'
]
const DAYS = ['Minggu', 'Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu']
const WEEKDAYS = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min']

const { data: products, refresh: refreshProducts } = await useFetch('/api/products')
const { data: visits, refresh: refreshVisits } = await useFetch('/api/calendar-events')
const today = todayStr()
const now = new Date()
const cursor = ref({ year: now.getFullYear(), month: now.getMonth() })
const selectedDate = ref(today)
const statusFilter = ref('')

const showForm = ref(false)
const editing = ref(null)
const form = ref({})
const errorMsg = ref('')
const saving = ref(false)
const acting = ref('')

function toYmd(value) {
  const raw = String(value || '').slice(0, 10)
  return /^\d{4}-\d{2}-\d{2}$/.test(raw) ? raw : ''
}

function ymd(year, monthIndex, day) {
  return `${year}-${String(monthIndex + 1).padStart(2, '0')}-${String(day).padStart(2, '0')}`
}

function projectEvent(p) {
  const status = normalizeProductStatus(p.status)
  const planned = toYmd(p.plannedStartDate)
  const started = toYmd(p.startedAt)
  const done = toYmd(p.completedAt)
  if (status === 'done' || status === 'pending') {
    if (done) return { date: done, kind: 'Selesai' }
    if (started) return { date: started, kind: 'Mulai' }
    if (planned) return { date: planned, kind: 'Rencana' }
    return null
  }
  if (planned) return { date: planned, kind: started ? 'Mulai' : 'Rencana' }
  if (started) return { date: started, kind: 'Mulai' }
  return null
}

// Proyek biru, proyek selesai hijau; jadwal lain memakai warna jenisnya.
const isDone = (item) => item.source === 'project' && item.calendarKind === 'Selesai'
function itemTone(item) {
  if (item.source === 'visit') return calendarEventKindClass(item.kind)
  return isDone(item) ? 'bg-green-100 text-green-700' : 'bg-accent-100 text-accent-700'
}
function itemDot(item) {
  if (item.source === 'visit') return calendarEventKindDot(item.kind)
  return isDone(item) ? 'bg-green-500' : 'bg-accent-500'
}
function itemTag(item) {
  if (item.source === 'visit') return item.calendarKind
  return isDone(item) ? 'Selesai' : 'Proyek'
}
const LEGEND = [
  { label: 'Cek lokasi', dot: calendarEventKindDot('survey') },
  { label: 'Proyek', dot: 'bg-accent-500' },
  { label: 'Meeting', dot: calendarEventKindDot('meeting') },
  { label: 'Follow-up', dot: calendarEventKindDot('followup') },
  { label: 'Lainnya', dot: calendarEventKindDot('other') },
  { label: 'Selesai', dot: 'bg-green-500' }
]
const FILTERS = [
  { value: '', label: 'Semua jadwal' },
  { value: 'visit', label: 'Kunjungan dan meeting' },
  { value: 'waiting', label: 'Proyek menunggu' },
  { value: 'pending', label: 'Proyek pending' },
  { value: 'in_progress', label: 'Proyek berjalan' },
  { value: 'done', label: 'Proyek selesai' }
]
const clock = (time) => String(time || '').slice(0, 5).replace(':', '.')

function visitItem(v) {
  const kind = normalizeCalendarEventKind(v.kind)
  return {
    source: 'visit',
    id: `visit-${v.id}`,
    visitId: v.id,
    name: v.title,
    customerId: v.customerId,
    customerName: v.customerName,
    calendarKind: calendarEventKindLabel[kind] || 'Jadwal',
    kind,
    date: toYmd(v.date),
    time: v.time || '',
    notes: v.notes,
    customOrderId: v.customOrderId,
    productId: v.productId
  }
}

function projectItem(p, event) {
  return {
    source: 'project',
    id: `project-${p.id}`,
    projectId: p.id,
    name: p.name,
    customerName: p.customerName,
    calendarKind: event.kind,
    status: p.status,
    date: event.date
  }
}

const visibleProjects = computed(() =>
  (products.value || []).filter((p) => {
    if (statusFilter.value && statusFilter.value !== 'visit' && normalizeProductStatus(p.status) !== statusFilter.value) {
      return false
    }
    return true
  })
)

const visibleVisits = computed(() => {
  if (statusFilter.value && statusFilter.value !== 'visit') return []
  return (visits.value || []).map(visitItem).filter((v) => v.date)
})

const unscheduled = computed(() => (products.value || []).filter((p) => !projectEvent(p)))

const scheduling = ref(null)
const scheduleDate = ref('')
function openSchedule(p) {
  scheduling.value = p
  scheduleDate.value = selectedDate.value < today ? today : selectedDate.value
  errorMsg.value = ''
}
async function saveSchedule() {
  saving.value = true
  errorMsg.value = ''
  try {
    await $fetch(`/api/products/${scheduling.value.id}/schedule`, { method: 'PUT', body: { plannedStartDate: scheduleDate.value } })
    await refreshProducts()
    goTo(scheduleDate.value)
    scheduling.value = null
    useToast().success('Proyek masuk kalender.')
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal menyimpan tanggal'
  } finally {
    saving.value = false
  }
}

const eventsByDate = computed(() => {
  const { year, month } = cursor.value
  const monthStart = ymd(year, month, 1)
  const monthEnd = ymd(year, month, new Date(year, month + 1, 0).getDate())
  const map = {}
  function add(item) {
    if (!item.date || item.date < monthStart || item.date > monthEnd) return
    if (!map[item.date]) map[item.date] = []
    map[item.date].push(item)
  }
  if (statusFilter.value !== 'visit') {
    for (const p of visibleProjects.value) {
      const event = projectEvent(p)
      if (event) add(projectItem(p, event))
    }
  }
  for (const v of visibleVisits.value) add(v)
  for (const list of Object.values(map)) {
    list.sort((a, b) => {
      if (a.source !== b.source) return a.source === 'visit' ? -1 : 1
      // jadwal berjam diurutkan menurut jam; yang tanpa jam di belakang
      const ta = a.time || '99:99'
      const tb = b.time || '99:99'
      if (ta !== tb) return ta < tb ? -1 : 1
      return String(a.name).localeCompare(String(b.name), 'id')
    })
  }
  return map
})

const monthCells = computed(() => {
  const { year, month } = cursor.value
  const lead = (new Date(year, month, 1).getDay() + 6) % 7
  const days = new Date(year, month + 1, 0).getDate()
  const count = Math.ceil((lead + days) / 7) * 7
  return Array.from({ length: count }, (_, i) => {
    const d = new Date(year, month, i - lead + 1)
    const date = ymd(d.getFullYear(), d.getMonth(), d.getDate())
    return {
      date,
      day: d.getDate(),
      outside: d.getMonth() !== month,
      sunday: i % 7 === 6,
      items: eventsByDate.value[date] || [],
      today: date === today,
      selected: date === selectedDate.value
    }
  })
})
const dayTitle = (date) => {
  const [y, m, d] = date.split('-').map(Number)
  const text = `${DAYS[new Date(y, m - 1, d).getDay()]}, ${d} ${MONTHS_LONG[m - 1]}`
  return y === now.getFullYear() ? text : `${text} ${y}`
}

const selectedItems = computed(() => eventsByDate.value[selectedDate.value] || [])

const monthLabel = computed(() => `${MONTHS_LONG[cursor.value.month]} ${cursor.value.year}`)

const monthCount = computed(() => {
  const ids = new Set()
  for (const list of Object.values(eventsByDate.value)) {
    for (const item of list) ids.add(item.id)
  }
  return ids.size
})

function shiftMonth(delta) {
  const d = new Date(cursor.value.year, cursor.value.month + delta, 1)
  cursor.value = { year: d.getFullYear(), month: d.getMonth() }
  const isThisMonth = d.getFullYear() === now.getFullYear() && d.getMonth() === now.getMonth()
  selectedDate.value = isThisMonth ? today : ymd(d.getFullYear(), d.getMonth(), 1)
}

function goToday() {
  const d = new Date()
  cursor.value = { year: d.getFullYear(), month: d.getMonth() }
  selectedDate.value = today
}

function goTo(date) {
  const [y, m] = date.split('-').map(Number)
  cursor.value = { year: y, month: m - 1 }
  selectedDate.value = date
}

function openAdd(date = selectedDate.value) {
  editing.value = null
  form.value = {
    date: date || today,
    time: '',
    kind: 'survey',
    customerId: null,
    customerName: '',
    title: '',
    notes: ''
  }
  errorMsg.value = ''
  showForm.value = true
}

function openEdit(item) {
  if (item.source !== 'visit') return
  editing.value = item
  form.value = {
    date: item.date,
    time: item.time || '',
    kind: item.kind || 'survey',
    customerId: item.customerId ?? null,
    customerName: item.customerName || '',
    title: item.name || '',
    notes: item.notes || ''
  }
  errorMsg.value = ''
  showForm.value = true
}

async function saveVisit() {
  errorMsg.value = ''
  saving.value = true
  try {
    if (editing.value) {
      await $fetch(`/api/calendar-events/${editing.value.visitId}`, { method: 'PUT', body: form.value })
    } else {
      await $fetch('/api/calendar-events', { method: 'POST', body: form.value })
    }
    goTo(form.value.date)
    showForm.value = false
    await refreshVisits()
    useToast().success(editing.value ? 'Jadwal diperbarui.' : 'Jadwal tersimpan.')
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal menyimpan jadwal'
  } finally {
    saving.value = false
  }
}

async function removeVisit() {
  if (!editing.value) return
  if (!(await useConfirm().confirm(`Hapus jadwal "${editing.value.name}"?`))) return
  acting.value = 'delete'
  try {
    await $fetch(`/api/calendar-events/${editing.value.visitId}`, { method: 'DELETE' })
    showForm.value = false
    await refreshVisits()
    useToast().success('Jadwal dihapus.')
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal menghapus'
  } finally {
    acting.value = ''
  }
}

async function createRabFromVisit() {
  if (!editing.value) return
  if (!String(form.value.customerName || '').trim()) {
    errorMsg.value = 'Isi nama pelanggan dulu sebelum buat RAB'
    return
  }
  acting.value = 'rab'
  errorMsg.value = ''
  try {
    if (editing.value.name !== form.value.title || editing.value.customerName !== form.value.customerName || (editing.value.customerId ?? null) !== form.value.customerId || editing.value.notes !== form.value.notes || editing.value.date !== form.value.date || editing.value.time !== form.value.time || editing.value.kind !== form.value.kind) {
      await $fetch(`/api/calendar-events/${editing.value.visitId}`, { method: 'PUT', body: form.value })
    }
    const created = await $fetch(`/api/calendar-events/${editing.value.visitId}/rab`, {
      method: 'POST',
      body: {
        customerId: form.value.customerId ?? undefined,
        customerName: form.value.customerName,
        title: form.value.title,
        notes: form.value.notes
      }
    })
    await refreshVisits()
    showForm.value = false
    useToast().success('RAB draft dibuat dari jadwal ini.')
    await navigateTo(`/rab/${created.rab.id}`)
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal membuat RAB'
  } finally {
    acting.value = ''
  }
}

useOpenFromQuery(() => openAdd())
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <div class="flex items-start justify-between gap-3">
      <div class="min-w-0">
        <h1 class="page-title">Kalender</h1>
        <p class="mt-0.5 text-sm text-ink-500"><span class="sm:hidden">{{ monthCount }} jadwal bulan ini</span><span class="hidden sm:inline">Jadwal cek lokasi, meeting, dan tanggal proyek</span></p>
      </div>
      <div class="flex shrink-0 gap-2">
        <button type="button" class="btn-secondary hidden sm:inline-flex" @click="goToday">Hari ini</button>
        <button type="button" class="btn-primary" @click="openAdd()"><PlusIcon />Tambah<span class="hidden sm:inline -ml-1">jadwal</span></button>
      </div>
    </div>

    <div class="grid grid-cols-1 xl:grid-cols-[minmax(0,1fr)_22.5rem] gap-3 md:gap-4 items-start">
      <div class="min-w-0 space-y-3">
        <section class="panel p-3 sm:p-6" aria-label="Kalender bulanan">
          <div class="mb-2 flex flex-wrap items-center gap-x-1 gap-y-2 px-2 pt-1 sm:px-0 sm:pt-0">
            <h2 class="panel-title mr-1">{{ monthLabel }}</h2>
            <button type="button" class="grid h-9 w-9 place-items-center rounded-lg text-ink-600 hover:bg-ink-100" aria-label="Bulan sebelumnya" @click="shiftMonth(-1)"><ChevronLeftIcon class="h-4 w-4" /></button>
            <button type="button" class="grid h-9 w-9 place-items-center rounded-lg text-ink-600 hover:bg-ink-100" aria-label="Bulan berikutnya" @click="shiftMonth(1)"><ChevronRightIcon class="h-4 w-4" /></button>
            <button type="button" class="link-action ml-auto h-9 px-1 sm:hidden" @click="goToday">Hari ini</button>
            <span class="ml-auto hidden text-sm text-ink-500 sm:inline">{{ monthCount }} jadwal</span>
            <AppSelect v-model="statusFilter" class="w-full sm:w-52" :options="FILTERS" aria-label="Tampilkan" />
          </div>
          <div class="grid grid-cols-7 gap-0.5 sm:gap-1.5">
            <div v-for="day in WEEKDAYS" :key="day" class="py-1.5 text-center sm:text-left sm:px-2 text-xs" :class="day === 'Min' ? 'text-red-600' : 'text-ink-500'">{{ day }}</div>
            <button
              v-for="cell in monthCells"
              :key="cell.date"
              type="button"
              class="flex min-w-0 flex-col items-center gap-1 rounded-panel p-1 text-left min-h-[3.25rem] sm:min-h-[6.75rem] sm:items-stretch sm:p-2 focus:outline-none focus-visible:ring-2 focus-visible:ring-accent-400"
              :class="cell.selected ? 'bg-ink-900 text-white dark:bg-accent-500' : cell.outside ? 'text-ink-400 hover:bg-ink-50' : 'sm:bg-ink-50 hover:bg-ink-100'"
              :aria-label="`${dayTitle(cell.date)}, ${cell.items.length} jadwal`"
              :aria-pressed="cell.selected"
              :aria-current="cell.today ? 'date' : undefined"
              @click="cell.outside ? goTo(cell.date) : (selectedDate = cell.date)"
            >
              <span class="mt-1 text-sm sm:mt-0" :class="[cell.outside ? '' : 'font-semibold', cell.selected ? '' : cell.today ? 'text-accent-500 underline decoration-2 underline-offset-4' : cell.sunday && !cell.outside ? 'text-red-600' : '']">{{ cell.day }}</span>
              <span class="hidden min-w-0 flex-col gap-1 sm:flex">
                <span v-for="item in cell.items.slice(0, cell.items.length > 3 ? 2 : 3)" :key="item.id" class="block truncate rounded-md px-1.5 text-xs font-medium leading-5" :class="itemTone(item)">{{ item.name }}</span>
                <span v-if="cell.items.length > 3" class="block truncate px-1.5 text-xs" :class="cell.selected ? 'text-ink-300' : 'text-ink-500'">{{ cell.items.length - 2 }} jadwal lagi</span>
              </span>
              <span v-if="cell.items.length" class="flex gap-1 sm:hidden" aria-hidden="true">
                <span v-for="item in cell.items.slice(0, 3)" :key="item.id" class="h-1.5 w-1.5 rounded-full" :class="[itemDot(item), cell.selected ? 'brightness-125' : '']" />
              </span>
            </button>
          </div>
        </section>
        <ul class="flex flex-wrap gap-x-4 gap-y-1.5 px-1 text-xs text-ink-600" aria-label="Arti warna">
          <li v-for="l in LEGEND" :key="l.label" class="flex items-center gap-1.5"><span class="h-2 w-2 rounded-full" :class="l.dot" />{{ l.label }}</li>
        </ul>
      </div>

      <div class="min-w-0 space-y-3 md:space-y-4">
        <section class="panel p-5">
          <div class="flex items-baseline justify-between gap-3">
            <h2 class="panel-title">{{ dayTitle(selectedDate) }}</h2>
            <span class="shrink-0 text-sm text-ink-500">{{ selectedItems.length ? `${selectedItems.length} jadwal` : '' }}</span>
          </div>
          <ul v-if="selectedItems.length" class="mt-1 divide-y divide-ink-200">
            <li v-for="item in selectedItems" :key="item.id">
              <component
                :is="item.source === 'project' ? NuxtLink : 'button'"
                v-bind="item.source === 'project' ? { to: `/projects/${item.projectId}` } : { type: 'button' }"
                class="group flex w-full items-center gap-3 py-3 text-left"
                @click="openEdit(item)"
              >
                <span class="min-w-0 flex-1">
                  <span class="block text-sm font-semibold break-words group-hover:text-accent-600">{{ clock(item.time) }} {{ item.name }}</span>
                  <span v-if="item.customerName || item.customOrderId" class="block text-xs text-ink-500 break-words">{{ [item.customerName, item.customOrderId && 'sudah ada RAB'].filter(Boolean).join(', ') }}</span>
                </span>
                <span class="badge shrink-0" :class="itemTone(item)">{{ itemTag(item) }}</span>
              </component>
            </li>
          </ul>
          <p v-else class="py-5 text-sm text-ink-500">Belum ada jadwal di tanggal ini.</p>
          <button type="button" class="link-add" @click="openAdd(selectedDate)"><PlusIcon />Tambah di tanggal ini</button>
        </section>

        <section v-if="unscheduled.length" class="panel p-5">
          <div class="flex items-baseline justify-between gap-3">
            <h2 class="panel-title">Belum dijadwalkan</h2>
            <span class="shrink-0 text-sm text-ink-500">{{ unscheduled.length }} proyek</span>
          </div>
          <ul class="mt-1 max-h-80 divide-y divide-ink-200 overflow-y-auto">
            <li v-for="p in unscheduled" :key="p.id" class="flex items-center gap-3 py-3">
              <NuxtLink :to="`/projects/${p.id}`" class="min-w-0 flex-1 hover:text-accent-600">
                <span class="block text-sm font-semibold break-words">{{ p.name }}</span>
                <span v-if="p.customerName" class="block text-xs text-ink-500 break-words">{{ p.customerName }}</span>
              </NuxtLink>
              <button v-if="['waiting', 'pending'].includes(normalizeProductStatus(p.status))" type="button" class="btn-secondary shrink-0" :aria-label="`Jadwalkan ${p.name}`" @click="openSchedule(p)">Jadwalkan</button>
            </li>
          </ul>
        </section>
      </div>
    </div>

    <AppModal v-if="scheduling" title="Jadwalkan proyek" :subtitle="scheduling.name" @close="scheduling = null">
      <form class="space-y-4" @submit.prevent="saveSchedule">
        <div>
          <span class="label">Rencana mulai</span>
          <DateInput v-model="scheduleDate" required />
        </div>
        <p v-if="errorMsg" class="text-sm text-red-600">{{ errorMsg }}</p>
        <div class="flex gap-2 sm:justify-end max-sm:[&>*]:flex-1">
          <button type="button" class="btn-secondary" @click="scheduling = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving || !scheduleDate"><CheckIcon />{{ saving ? 'Menyimpan…' : 'Simpan jadwal' }}</button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="showForm" :title="editing ? 'Ubah jadwal' : 'Tambah jadwal'" :subtitle="form.date ? dayTitle(form.date) : ''" @close="showForm = false">
      <form class="space-y-4" @submit.prevent="saveVisit">
        <div class="tab-bar" role="radiogroup" aria-label="Jenis jadwal">
          <button v-for="k in CALENDAR_EVENT_KINDS" :key="k" type="button" role="radio" class="tab" :class="form.kind === k ? 'tab--active' : ''" :aria-checked="form.kind === k" @click="form.kind = k">{{ calendarEventKindLabel[k] }}</button>
        </div>
        <div class="grid grid-cols-2 gap-4">
          <div class="min-w-0"><span class="label">Tanggal</span><DateInput v-model="form.date" required /></div>
          <div class="min-w-0"><span class="label">Jam</span><DateInput v-model="form.time" type="time" placeholder="Opsional" /></div>
        </div>
        <div>
          <span class="label">Pelanggan</span>
          <CustomerPicker v-model:name="form.customerName" v-model:id="form.customerId" placeholder="Opsional, wajib untuk membuat RAB" />
        </div>
        <label class="block">
          <span class="label">Judul</span>
          <input v-model="form.title" class="input" required placeholder="Cek lokasi 8 titik" />
        </label>
        <label class="block">
          <span class="label">Catatan</span>
          <textarea v-model="form.notes" class="input" placeholder="Alamat, kontak, atau hal yang perlu dibawa" />
        </label>
        <p class="text-xs text-ink-500">Pengingat muncul sehari sebelumnya dan di hari itu, jika notifikasi diaktifkan.</p>
        <p v-if="errorMsg" class="text-sm text-red-600">{{ errorMsg }}</p>
        <div class="flex flex-wrap gap-2 sm:justify-end">
          <button v-if="editing" type="button" class="btn-danger sm:mr-auto" :disabled="!!acting" @click="removeVisit"><TrashIcon />Hapus</button>
          <NuxtLink v-if="editing?.customOrderId" :to="`/rab/${editing.customOrderId}`" class="btn-secondary max-sm:flex-1">Buka RAB</NuxtLink>
          <button v-else-if="editing" type="button" class="btn-secondary max-sm:flex-1" :disabled="!!acting || saving" @click="createRabFromVisit">{{ acting === 'rab' ? 'Membuat…' : 'Buat RAB' }}</button>
          <button v-if="!editing" type="button" class="btn-secondary max-sm:flex-1" @click="showForm = false">Batal</button>
          <button type="submit" class="btn-primary max-sm:flex-1" :disabled="saving || !!acting"><CheckIcon />{{ saving ? 'Menyimpan…' : 'Simpan jadwal' }}</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
