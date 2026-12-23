<script setup>
import { ArchiveBoxIcon, ArrowPathIcon, ChevronRightIcon, MagnifyingGlassIcon, PlusIcon, TrashIcon } from '@heroicons/vue/24/outline'

const { data: packages, refresh } = await useFetch('/api/packages')

const search = ref('')
const { page, pageSize, paged, total, totalPages, rangeStart, rangeEnd, reset } = usePagination(
  computed(() => {
    const q = search.value.trim().toLowerCase()
    return (packages.value || []).filter((p) => !q || `${p.name} ${p.description || ''}`.toLowerCase().includes(q))
  }),
  10
)
watch(search, reset)

function itemText(row) {
  if (!row.lineCount) return 'Belum ada isi'
  const kind = row.hasGoods && row.hasServices ? 'barang dan jasa' : row.hasServices ? 'jasa saja' : 'barang saja'
  return `${row.lineCount} item, ${kind}`
}

const showForm = ref(false)
const form = ref({ name: '', description: '' })
const errorMsg = ref('')
const saving = ref(false)
const syncingId = ref(null)
const sharingId = ref(null)

function openAdd() {
  form.value = { name: '', description: '' }
  errorMsg.value = ''
  showForm.value = true
}

async function save() {
  errorMsg.value = ''
  saving.value = true
  try {
    const created = await $fetch('/api/packages', { method: 'POST', body: form.value })
    showForm.value = false
    await navigateTo(`/packages/${created.id}`)
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal menyimpan'
  } finally {
    saving.value = false
  }
}

async function syncPrices(row) {
  syncingId.value = row.id
  try {
    await $fetch(`/api/packages/${row.id}/sync`, { method: 'POST' })
    await refresh()
    useToast().success(`Harga "${row.name}" diperbarui dari katalog dan produk.`)
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal sync harga')
  } finally {
    syncingId.value = null
  }
}

async function syncAll() {
  syncingId.value = 'all'
  const failed = []
  for (const row of (packages.value || []).filter((p) => p.lineCount)) {
    try {
      await $fetch(`/api/packages/${row.id}/sync`, { method: 'POST' })
    } catch {
      failed.push(row.name)
    }
  }
  await refresh()
  syncingId.value = null
  if (failed.length) useToast().error(`Harga belum diperbarui: ${failed.join(', ')}`)
  else useToast().success('Harga semua paket diperbarui dari katalog dan produk.')
}
function rowActions(row) {
  return [
    { label: 'Sync harga', icon: ArrowPathIcon, disabled: !!syncingId.value || !row.lineCount, onClick: () => syncPrices(row) },
    { label: 'Hapus paket', icon: TrashIcon, danger: true, onClick: () => remove(row) }
  ]
}

async function sharePackage(row) {
  sharingId.value = row.id
  try {
    const res = await $fetch(`/api/packages/${row.id}/share`, { method: 'POST' })
    const url = `${window.location.origin}${res.path}`
    if (navigator.share) {
      try {
        await navigator.share({ title: row.name, text: `Paket ${row.name}`, url })
        return
      } catch (e) {
        if (e?.name === 'AbortError') return
      }
    }
    await navigator.clipboard.writeText(url)
    useToast().success('Tautan paket disalin.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal membuat tautan')
  } finally {
    sharingId.value = null
  }
}

async function remove(row) {
  if (!(await useConfirm().confirm(`Hapus paket "${row.name}"?`))) return
  try {
    await $fetch(`/api/packages/${row.id}`, { method: 'DELETE' })
    await refresh()
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus')
  }
}
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <div class="flex items-start justify-between gap-3">
      <div class="min-w-0">
        <h1 class="page-title">Paket</h1>
        <p class="mt-0.5 text-sm text-ink-500">Bundel siap dibagikan ke pelanggan. Stok tidak terpotong.</p>
      </div>
      <div class="flex shrink-0 gap-2">
        <button v-if="packages?.length" type="button" class="btn-secondary hidden sm:inline-flex" :disabled="!!syncingId" @click="syncAll"><ArrowPathIcon />{{ syncingId === 'all' ? 'Sync…' : 'Sync harga' }}</button>
        <button type="button" class="btn-primary" @click="openAdd"><PlusIcon />Buat<span class="hidden sm:inline -ml-1">paket</span></button>
      </div>
    </div>

    <div class="relative md:max-w-xs">
      <MagnifyingGlassIcon class="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-ink-400 pointer-events-none" />
      <input v-model="search" class="input pl-9" type="search" enterkeyhint="search" autocomplete="off" placeholder="Cari paket" aria-label="Cari paket" />
    </div>

    <EmptyState v-if="!total" :icon="ArchiveBoxIcon" :filtered="Boolean(search)" title="Belum ada paket" none="Tidak ada paket yang cocok" text="Kumpulkan barang dan jasa jadi satu paket, lalu bagikan ke pelanggan." action="Buat paket" @action="openAdd" @reset="search = ''" />
    <ul v-else class="grid grid-cols-1 lg:grid-cols-2 gap-3 md:gap-4">
      <li v-for="row in paged" :key="row.id" class="panel p-5 md:p-6 min-w-0">
        <div class="flex items-start gap-2">
          <div class="min-w-0 flex-1">
            <h2 class="font-semibold break-words"><NuxtLink :to="`/packages/${row.id}`" class="hover:text-accent-600">{{ row.name }}</NuxtLink></h2>
            <p class="mt-0.5 text-sm text-ink-500">{{ itemText(row) }}</p>
          </div>
          <RowMenu class="-mt-1.5 -mr-2" :items="rowActions(row)" :label="`Aksi untuk ${row.name}`" />
        </div>
        <p class="mt-3 text-2xl sm:text-[1.75rem] sm:leading-9 font-semibold tracking-[-0.02em]">{{ formatIDR(row.totalSale) }}</p>
        <div class="mt-3 flex gap-2">
          <NuxtLink :to="`/packages/${row.id}`" class="btn-secondary" :aria-label="`Buka ${row.name}`">Buka</NuxtLink>
          <button type="button" class="btn-secondary" :disabled="sharingId === row.id" :aria-label="`Bagikan ${row.name}`" @click="sharePackage(row)">{{ sharingId === row.id ? 'Membuat…' : 'Bagikan' }}</button>
        </div>
      </li>
    </ul>
    <div v-if="totalPages > 1" class="panel overflow-hidden">
      <AppPagination v-model:page="page" v-model:page-size="pageSize" :total-pages="totalPages" :total="total" :range-start="rangeStart" :range-end="rangeEnd" />
    </div>

    <AppModal v-if="showForm" title="Paket baru" @close="showForm = false">
      <form class="space-y-4" @submit.prevent="save">
        <label class="block">
          <span class="label">Nama paket</span>
          <input v-model="form.name" class="input" required placeholder="Paket 4 kamera dalam ruangan" />
        </label>
        <label class="block">
          <span class="label">Deskripsi</span>
          <input v-model="form.description" class="input" placeholder="Opsional, tampil di tautan pelanggan" />
        </label>
        <p v-if="errorMsg" class="text-sm text-red-600">{{ errorMsg }}</p>
        <div class="flex gap-2 sm:justify-end max-sm:[&>*]:flex-1">
          <button type="button" class="btn-secondary" @click="showForm = false">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving"><ChevronRightIcon />{{ saving ? 'Menyimpan…' : 'Lanjut' }}</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
