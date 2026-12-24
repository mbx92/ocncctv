<script setup>
import { CheckIcon, CubeIcon, MagnifyingGlassIcon, PencilSquareIcon, PlusIcon, TrashIcon, WrenchIcon } from '@heroicons/vue/24/outline'
import { shortDate } from '~/utils/dateText.js'

const { data: machines, refresh } = await useFetch('/api/machines')
const isAdmin = computed(() => useState('authUser').value?.role === 'admin')

const today = todayStr()
const { stockTabs, refreshSummary } = useStockSummary()
const reload = () => Promise.all([refresh(), refreshSummary()])
const hasImages = computed(() => (machines.value || []).some((m) => m.imageKey))
const isPurchased = (m) => m.acquisition === 'purchased'

const ORIGIN_OPTIONS = [
  { value: '', label: 'Semua asal' },
  { value: 'owned', label: 'Sudah dimiliki' },
  { value: 'purchased', label: 'Beli baru' }
]
const search = ref('')
const origin = ref('')
const filteredMachines = computed(() => {
  const q = search.value.trim().toLowerCase()
  return (machines.value || []).filter((m) =>
    (!origin.value || (origin.value === 'purchased') === isPurchased(m)) &&
    (!q || m.name.toLowerCase().includes(q) || (m.notes || '').toLowerCase().includes(q)))
})
const { page, pageSize, paged, total, totalPages, rangeStart, rangeEnd, reset } = usePagination(filteredMachines, 10)
watch([search, origin], reset)

function machineQty(m) {
  const n = Math.round(Number(m?.quantity) || 0)
  return n > 0 ? n : 1
}

function machineTotal(m) {
  return Math.round((Number(m?.purchasePrice) || 0) * machineQty(m))
}

const cards = computed(() => {
  const all = machines.value || []
  const card = (label, rows, note) => ({ label, value: formatIDR(rows.reduce((a, m) => a + machineTotal(m), 0)), note: `${rows.length} alat${note}` })
  return [
    card('Sudah dimiliki', all.filter((m) => !isPurchased(m)), ', masuk posisi modal'),
    card('Beli dari kas usaha', all.filter(isPurchased), ', tercatat di pengeluaran'),
    card('Total aset', all, '')
  ]
})
function rowActions(m) {
  if (!isAdmin.value) return []
  return [
    { label: 'Ubah alat', icon: PencilSquareIcon, onClick: () => openEdit(m) },
    { label: 'Hapus alat', icon: TrashIcon, danger: true, onClick: () => remove(m) }
  ]
}

const showForm = ref(false)
const editing = ref(null)
const form = ref({})
const errorMsg = ref('')

const formTotal = computed(() =>
  Math.round((Number(form.value.purchasePrice) || 0) * Math.max(Math.round(Number(form.value.quantity) || 0), 1))
)

function openAdd() {
  editing.value = null
  form.value = {
    name: '',
    purchasePrice: 0,
    quantity: 1,
    purchaseDate: '',
    depreciationMonths: 36,
    notes: '',
    acquisition: 'owned'
  }
  errorMsg.value = ''
  showForm.value = true
}
function openEdit(m) {
  editing.value = m
  form.value = {
    name: m.name,
    purchasePrice: m.purchasePrice,
    quantity: machineQty(m),
    purchaseDate: m.purchaseDate || '',
    depreciationMonths: m.depreciationMonths || 36,
    notes: m.notes || '',
    acquisition: m.acquisition === 'purchased' ? 'purchased' : 'owned'
  }
  errorMsg.value = ''
  showForm.value = true
}
async function save() {
  errorMsg.value = ''
  try {
    const body = { ...form.value }
    if (editing.value) {
      await $fetch(`/api/machines/${editing.value.id}`, { method: 'PUT', body })
      useToast().success('Alat diperbarui.')
    } else {
      await $fetch('/api/machines', { method: 'POST', body })
      useToast().success('Alat tersimpan.')
    }
    showForm.value = false
    editing.value = null
    await reload()
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal menyimpan'
  }
}
async function remove(m) {
  if (!(await useConfirm().confirm(`Hapus alat "${m.name}"?`))) return
  try {
    await $fetch(`/api/machines/${m.id}`, { method: 'DELETE' })
    await reload()
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus')
  }
}

const acquisitionLabel = (m) => (isPurchased(m) ? 'Beli baru' : 'Sudah dimiliki')
function closeForm() {
  showForm.value = false
  refresh()
}

function clearFilters() {
  search.value = origin.value = ''
}
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <div class="flex items-start justify-between gap-3">
      <div class="min-w-0">
        <h1 class="page-title">Stok</h1>
        <p class="mt-0.5 text-sm text-ink-500">Barang gudang, perlengkapan, dan alat kerja</p>
      </div>
      <button v-if="isAdmin" class="btn-primary shrink-0" @click="openAdd"><PlusIcon />Tambah<span class="hidden sm:inline -ml-1">alat</span></button>
    </div>

    <StatStrip :cards="cards" />

    <div class="flex flex-col gap-2 lg:flex-row lg:items-center lg:justify-between">
      <SectionTabs :tabs="stockTabs" class="order-last lg:order-first" />
      <div class="flex gap-2">
        <div class="relative flex-1 min-w-0 md:order-last lg:w-56 lg:flex-none">
          <MagnifyingGlassIcon class="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-ink-400 pointer-events-none" />
          <input v-model="search" class="input pl-9" type="search" enterkeyhint="search" autocomplete="off" placeholder="Nama alat" aria-label="Cari alat" />
        </div>
        <AppSelect v-model="origin" class="w-40 shrink-0" :options="ORIGIN_OPTIONS" :searchable="false" aria-label="Filter asal" />
      </div>
    </div>

    <EmptyState v-if="!total" :icon="WrenchIcon" :filtered="Boolean(machines?.length)" title="Belum ada alat" none="Tidak ada alat yang cocok" text="Catat alat kerja supaya nilainya masuk aset usaha." :action="isAdmin ? 'Tambah alat' : ''" @action="openAdd" @reset="clearFilters" />
    <div v-else class="panel overflow-hidden">
      <!-- Tabel (desktop) -->
      <div class="hidden md:block overflow-x-auto">
        <table class="table-std table-roomy">
          <thead>
            <tr>
              <th>Alat</th>
              <th>Asal</th>
              <th>Dibeli</th>
              <th class="text-right">Jumlah</th>
              <th class="text-right">Harga satuan</th>
              <th class="text-right">Nilai</th>
              <th v-if="isAdmin"><span class="sr-only">Aksi</span></th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="m in paged" :key="m.id" class="hover:bg-ink-50/60">
              <td class="min-w-[14rem]">
                <div class="flex items-center gap-3">
                  <div v-if="hasImages" class="grid h-10 w-10 shrink-0 place-items-center overflow-hidden rounded-lg bg-ink-100">
                    <img v-if="m.imageKey" :src="`/api/machines/${m.id}/image`" alt="" loading="lazy" class="h-full w-full object-cover" />
                    <CubeIcon v-else class="h-5 w-5 text-ink-400" />
                  </div>
                  <div class="min-w-0">
                    <p class="font-medium break-words">{{ m.name }}</p>
                    <p v-if="m.notes" class="text-xs text-ink-500 break-words">{{ m.notes }}</p>
                  </div>
                </div>
              </td>
              <td>{{ acquisitionLabel(m) }}</td>
              <td class="whitespace-nowrap"><template v-if="m.purchaseDate">{{ shortDate(m.purchaseDate, today) }}</template><span v-else class="text-ink-500">–</span></td>
              <td class="num">{{ machineQty(m) }}</td>
              <td class="num">{{ formatIDR(m.purchasePrice) }}</td>
              <td class="num font-medium">{{ formatIDR(machineTotal(m)) }}</td>
              <td v-if="isAdmin" class="!py-1 text-right"><RowMenu :items="rowActions(m)" :label="`Aksi untuk ${m.name}`" /></td>
            </tr>
          </tbody>
        </table>
      </div>

      <!-- Daftar (HP) -->
      <ul class="md:hidden divide-y divide-ink-200 px-4">
        <li v-for="m in paged" :key="m.id" class="py-3.5">
          <div class="flex items-start gap-3">
            <div v-if="hasImages" class="grid h-10 w-10 shrink-0 place-items-center overflow-hidden rounded-lg bg-ink-100">
                    <img v-if="m.imageKey" :src="`/api/machines/${m.id}/image`" alt="" loading="lazy" class="h-full w-full object-cover" />
                    <CubeIcon v-else class="h-5 w-5 text-ink-400" />
                  </div>
            <div class="min-w-0 flex-1">
              <p class="text-sm font-semibold break-words">{{ m.name }}</p>
              <p v-if="m.notes" class="text-xs text-ink-500 break-words">{{ m.notes }}</p>
            </div>
            <p class="shrink-0 text-sm font-semibold">{{ formatIDR(machineTotal(m)) }}</p>
          </div>
          <div class="mt-1 flex min-h-5 items-center justify-between gap-2">
            <p class="min-w-0 text-xs text-ink-600">{{ [acquisitionLabel(m), shortDate(m.purchaseDate, today), `Jumlah ${machineQty(m)}`].filter(Boolean).join(' / ') }}</p>
            <RowMenu class="-my-2 -mr-2" :items="rowActions(m)" :label="`Aksi untuk ${m.name}`" />
          </div>
        </li>
      </ul>
      <AppPagination v-model:page="page" v-model:page-size="pageSize" :total-pages="totalPages" :total="total" :range-start="rangeStart" :range-end="rangeEnd" />
    </div>

    <AppModal v-if="showForm" :title="editing ? 'Ubah alat' : 'Tambah alat'" subtitle="Alat kerja yang dipakai berulang" @close="closeForm">
      <form class="space-y-4" @submit.prevent="save">
        <ImageUploader v-if="editing" :src="`/api/machines/${editing.id}/image`" :has-image="!!editing.imageKey" :upload-url="`/api/machines/${editing.id}/image`" @changed="refresh()" />
        <label class="block">
          <span class="label">Nama</span>
          <input v-model="form.name" class="input" required placeholder="Bor, tangga, splicer" />
        </label>
        <fieldset class="space-y-2">
          <legend class="label">Asal alat</legend>
          <label
            v-for="o in [{ id: 'owned', label: 'Sudah dimiliki', note: 'Alat sudah ada sejak awal. Tidak memotong kas.' }, { id: 'purchased', label: 'Beli baru', note: 'Kas keluar dan tercatat di Pengeluaran, kategori Peralatan.' }]"
            :key="o.id"
            class="flex cursor-pointer items-start gap-3 rounded-panel border p-3"
            :class="form.acquisition === o.id ? 'border-accent-500 bg-accent-100' : 'border-ink-200'"
          >
            <input v-model="form.acquisition" type="radio" name="asal-alat" :value="o.id" class="mt-0.5 h-5 w-5 shrink-0 accent-accent-500" />
            <span><span class="block text-sm font-medium">{{ o.label }}</span><span class="block text-xs text-ink-600">{{ o.note }}</span></span>
          </label>
        </fieldset>
        <div class="grid grid-cols-2 gap-4">
          <div class="min-w-0">
            <span class="label">Harga satuan</span>
            <IdrInput v-model="form.purchasePrice" required input-class="w-full" />
          </div>
          <label class="block min-w-0">
            <span class="label">Jumlah</span>
            <input v-model.number="form.quantity" type="number" min="1" step="1" inputmode="numeric" class="input-num" required />
          </label>
        </div>
        <dl class="sum-box"><div class="sum-box__total !pt-0"><dt>Nilai tercatat</dt><dd>{{ formatIDR(formTotal) }}</dd></div></dl>
        <div class="grid grid-cols-1 gap-4 sm:grid-cols-2">
          <div class="date-field">
            <label class="label">Tanggal</label>
            <DateInput v-model="form.purchaseDate" />
          </div>
          <label class="block min-w-0">
            <span class="label">Umur pakai, bulan</span>
            <input v-model.number="form.depreciationMonths" type="number" min="1" inputmode="numeric" class="input-num" required />
          </label>
        </div>
        <label class="block">
          <span class="label">Catatan</span>
          <input v-model="form.notes" class="input" placeholder="Opsional, misalnya dibawa siapa" />
        </label>
        <p v-if="errorMsg" class="text-sm text-red-600">{{ errorMsg }}</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="closeForm">{{ editing ? 'Tutup' : 'Batal' }}</button>
          <button type="submit" class="btn-primary"><CheckIcon />Simpan</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
