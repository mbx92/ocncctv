<script setup>
import { CheckIcon, MagnifyingGlassIcon, PencilSquareIcon, PlusIcon, TrashIcon, WrenchScrewdriverIcon } from '@heroicons/vue/24/outline'
import { SERVICE_UNITS } from '~/utils/rab.js'

const { list: items, create, update, remove: removeService } = useServices()
const isAdmin = computed(() => useState('authUser').value?.role === 'admin')

const search = ref('')
const filteredItems = computed(() => {
  const q = search.value.trim().toLowerCase()
  if (!q) return items.value || []
  return (items.value || []).filter((s) => s.name.toLowerCase().includes(q) || (s.notes || '').toLowerCase().includes(q))
})
const { page, pageSize, paged, total, totalPages, rangeStart, rangeEnd, reset } = usePagination(
  filteredItems,
  10
)
watch(search, reset)

const showForm = ref(false)
const editing = ref(null)
const form = ref({})
const errorMsg = ref('')

function openAdd() {
  editing.value = null
  form.value = { name: '', unit: 'titik', salePrice: 0, notes: '' }
  errorMsg.value = ''
  showForm.value = true
}
function openEdit(s) {
  editing.value = s
  form.value = { name: s.name, unit: s.unit, salePrice: s.salePrice, notes: s.notes || '' }
  errorMsg.value = ''
  showForm.value = true
}
async function save() {
  errorMsg.value = ''
  try {
    if (editing.value) {
      await update(editing.value.id, form.value)
      useToast().success('Jasa diperbarui.')
    } else {
      await create(form.value)
      useToast().success('Jasa tersimpan.')
    }
    showForm.value = false
    editing.value = null
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal menyimpan'
  }
}
async function remove(s) {
  if (!(await useConfirm().confirm(`Hapus jasa "${s.name}"? RAB yang sudah memakai jasa ini tetap menyimpan namanya.`))) {
    return
  }
  try {
    await removeService(s.id)
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus')
  }
}
function rowActions(s, withEdit) {
  if (!isAdmin.value) return []
  return [
    withEdit && { label: 'Ubah jasa', icon: PencilSquareIcon, onClick: () => openEdit(s) },
    { label: 'Hapus jasa', icon: TrashIcon, danger: true, onClick: () => remove(s) }
  ]
}
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <div class="flex items-start justify-between gap-3">
      <div class="min-w-0">
        <h1 class="page-title">Jasa</h1>
        <p class="mt-0.5 text-sm text-ink-500">Dipakai saat menyusun RAB dan paket</p>
      </div>
      <button v-if="isAdmin" class="btn-primary shrink-0" @click="openAdd"><PlusIcon />Tambah<span class="hidden sm:inline -ml-1">jasa</span></button>
    </div>

    <div class="relative md:max-w-xs">
      <MagnifyingGlassIcon class="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-ink-400 pointer-events-none" />
      <input v-model="search" class="input pl-9" type="search" enterkeyhint="search" autocomplete="off" placeholder="Nama jasa" aria-label="Cari jasa" />
    </div>

    <EmptyState v-if="!total" :icon="WrenchScrewdriverIcon" :filtered="Boolean(search)" title="Belum ada jasa" none="Tidak ada jasa yang cocok" text="Jasa dipakai saat menyusun RAB dan paket." :action="isAdmin ? 'Tambah jasa' : ''" @action="openAdd" @reset="search = ''" />
    <div v-else class="panel overflow-hidden">
      <!-- Tabel (desktop) -->
      <div class="hidden md:block overflow-x-auto">
        <table class="table-std table-roomy">
          <thead>
            <tr>
              <th>Jasa</th>
              <th>Satuan</th>
              <th class="text-right">Harga jual</th>
              <th v-if="isAdmin" class="w-40"><span class="sr-only">Aksi</span></th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="s in paged" :key="s.id" class="hover:bg-ink-50/60">
              <td>
                <p class="font-medium break-words">{{ s.name }}</p>
                <p v-if="s.notes" class="text-xs text-ink-500 break-words">{{ s.notes }}</p>
              </td>
              <td>{{ s.unit }}</td>
              <td class="num font-medium">{{ formatIDR(s.salePrice) }}</td>
              <td v-if="isAdmin" class="!py-1.5">
                <div class="flex items-center justify-end gap-1">
                  <button class="btn-secondary" :aria-label="`Ubah ${s.name}`" @click="openEdit(s)">Ubah</button>
                  <RowMenu :items="rowActions(s)" :label="`Aksi untuk ${s.name}`" />
                </div>
              </td>
            </tr>
          </tbody>
        </table>
      </div>

      <!-- Daftar (HP) -->
      <ul class="md:hidden divide-y divide-ink-200 px-4">
        <li v-for="s in paged" :key="s.id" class="py-3.5">
          <div class="flex items-start gap-3">
            <div class="min-w-0 flex-1">
              <p class="text-sm font-semibold break-words">{{ s.name }}</p>
              <p v-if="s.notes" class="text-xs text-ink-500 break-words">{{ s.notes }}</p>
            </div>
            <p class="shrink-0 text-sm font-semibold">{{ formatIDR(s.salePrice) }}</p>
          </div>
          <div class="mt-1 flex min-h-5 items-center justify-between gap-2">
            <p class="text-xs text-ink-600">per {{ s.unit }}</p>
            <RowMenu class="-my-2 -mr-2" :items="rowActions(s, true)" :label="`Aksi untuk ${s.name}`" />
          </div>
        </li>
      </ul>
      <AppPagination v-model:page="page" v-model:page-size="pageSize" :total-pages="totalPages" :total="total" :range-start="rangeStart" :range-end="rangeEnd" />
    </div>

    <AppModal v-if="showForm" :title="editing ? 'Ubah jasa' : 'Tambah jasa'" subtitle="Jasa tidak punya stok" @close="showForm = false">
      <form class="space-y-4" @submit.prevent="save">
        <label class="block">
          <span class="label">Nama</span>
          <input v-model="form.name" class="input" required placeholder="Pasang kamera, tarik kabel" />
        </label>
        <div class="grid grid-cols-2 gap-4">
          <div class="min-w-0">
            <span class="label">Satuan</span>
            <AppSelect v-model="form.unit" :options="[...SERVICE_UNITS, ...(form.unit && !SERVICE_UNITS.includes(form.unit) ? [form.unit] : [])]" aria-label="Satuan" />
          </div>
          <div class="min-w-0">
            <span class="label">Harga jual</span>
            <IdrInput v-model="form.salePrice" input-class="w-full" />
          </div>
        </div>
        <label class="block">
          <span class="label">Catatan</span>
          <input v-model="form.notes" class="input" placeholder="Opsional" />
        </label>
        <p class="text-xs text-ink-500">Mengubah harga di sini tidak mengubah RAB yang sudah tersimpan.</p>
        <p v-if="errorMsg" class="text-sm text-red-600">{{ errorMsg }}</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="showForm = false">Batal</button>
          <button type="submit" class="btn-primary"><CheckIcon />Simpan</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
