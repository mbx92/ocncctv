<script setup>
import { CheckIcon, MagnifyingGlassIcon, PlusIcon, Squares2X2Icon, TrashIcon, XMarkIcon } from '@heroicons/vue/24/outline'

useHead({ title: 'Template modul' })

// Template modul = komposisi peran × hari. Harga dihitung dari tarif peran
// terbaru di Pengaturan, bagian Harga; saat dipakai di penawaran, tarif disalin.
const { data: templates, refresh } = await useFetch('/api/system-module-templates', { default: () => [] })
const { data: roles } = await useFetch('/api/system-roles', { default: () => [] })

const activeRoles = computed(() => (roles.value || []).filter((r) => r.active))
const roleById = computed(() => new Map((roles.value || []).map((r) => [r.id, r])))

const search = ref('')
const category = ref('')
const OTHER = 'Lainnya'
const categoryOf = (t) => t.category || OTHER
const tabs = computed(() => {
  const list = templates.value || []
  const names = [...new Set(list.map(categoryOf))].sort((x, y) => (x === OTHER) - (y === OTHER) || x.localeCompare(y))
  return [{ id: '', label: 'Semua', count: list.length }, ...names.map((n) => ({ id: n, label: n, count: list.filter((t) => categoryOf(t) === n).length }))]
})
// Kategori yang modul terakhirnya dihapus kembali ke Semua.
watch(tabs, (list) => { if (!list.some((t) => t.id === category.value)) category.value = '' })
const filtered = computed(() => {
  const q = search.value.trim().toLowerCase()
  return (templates.value || []).filter((t) => (!category.value || categoryOf(t) === category.value)
    && (!q || `${t.name} ${t.category || ''} ${t.description || ''}`.toLowerCase().includes(q)))
})
const { page, pageSize, paged, total, totalPages, rangeStart, rangeEnd } = usePagination(filtered)
const days = (n) => formatNumber(n, n % 1 ? 1 : 0)
const rolesText = (t) => t.roles.map((r) => `${r.roleName} ${days(r.days)} hari${r.roleActive ? '' : ' (nonaktif)'}`).join(', ')
const categories = computed(() => [...new Set((templates.value || []).map((t) => t.category).filter(Boolean))])

const editing = ref(null)
const saving = ref(false)
const errorMsg = ref('')

function openNew() {
  const first = activeRoles.value[0]
  editing.value = { name: '', category: '', description: '', roles: first ? [{ roleId: first.id, days: 1 }] : [] }
  errorMsg.value = ''
}

function openEdit(t) {
  editing.value = {
    id: t.id,
    name: t.name,
    category: t.category || '',
    description: t.description || '',
    roles: t.roles.map((r) => ({ roleId: r.roleId, days: r.days }))
  }
  errorMsg.value = ''
}

function addRoleLine() {
  const used = new Set(editing.value.roles.map((r) => r.roleId))
  const next = activeRoles.value.find((r) => !used.has(r.id)) || activeRoles.value[0]
  editing.value.roles.push({ roleId: next?.id || null, days: 1 })
}

const preview = computed(() => {
  if (!editing.value) return { days: 0, price: 0 }
  let days = 0
  let price = 0
  for (const line of editing.value.roles) {
    const d = Number(line.days) || 0
    days += d
    price += d * (roleById.value.get(line.roleId)?.dayRate || 0)
  }
  return { days, price: Math.round(price) }
})

async function save() {
  saving.value = true
  errorMsg.value = ''
  try {
    const body = editing.value
    if (body.id) await $fetch(`/api/system-module-templates/${body.id}`, { method: 'PUT', body })
    else await $fetch('/api/system-module-templates', { method: 'POST', body })
    editing.value = null
    await refresh()
    useToast().success('Template modul tersimpan.')
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal menyimpan'
  } finally {
    saving.value = false
  }
}

async function remove(t) {
  if (!(await useConfirm().confirm(`Hapus template "${t.name}"? Penawaran yang sudah memakai modul ini tidak berubah.`))) return
  try {
    await $fetch(`/api/system-module-templates/${t.id}`, { method: 'DELETE' })
    await refresh()
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus')
  }
}
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <div>
      <NuxtLink to="/system-projects" class="link-action">‹ Proyek Sistem</NuxtLink>
      <div class="mt-0.5 flex items-start justify-between gap-3">
        <h1 class="page-title">Template modul</h1>
        <button type="button" class="btn-primary shrink-0" :disabled="!activeRoles.length" @click="openNew"><PlusIcon />Tambah<span class="hidden sm:inline -ml-1">modul</span></button>
      </div>
      <p class="mt-0.5 text-sm text-ink-500">Modul siap pakai untuk penawaran baru</p>
    </div>

    <p v-if="!activeRoles.length" class="note-box bg-amber-100 text-amber-700">Belum ada peran aktif. Atur dulu tarifnya di <NuxtLink to="/settings?tab=hpp" class="font-medium underline">Pengaturan, bagian Harga</NuxtLink>.</p>

    <div class="flex flex-col gap-2 lg:flex-row lg:items-center lg:justify-between">
      <div class="tab-bar order-last lg:order-first min-w-0" role="group" aria-label="Kategori modul">
        <button v-for="t in tabs" :key="t.id" type="button" class="tab" :class="category === t.id ? 'tab--active' : ''" :aria-pressed="category === t.id" @click="category = t.id; page = 1">
          {{ t.label }}<span v-if="t.count" class="text-xs font-medium" :class="category === t.id ? 'text-accent-500' : 'text-ink-500'">{{ t.count }}</span>
        </button>
      </div>
      <div class="relative lg:w-56 shrink-0">
        <MagnifyingGlassIcon class="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-ink-400 pointer-events-none" />
        <input v-model="search" class="input pl-9" type="search" enterkeyhint="search" autocomplete="off" placeholder="Cari modul" aria-label="Cari modul" @input="page = 1" />
      </div>
    </div>

    <EmptyState v-if="!total" :icon="Squares2X2Icon" :filtered="templates.length > 0" title="Belum ada template modul" none="Tidak ada modul yang cocok" text="Template mempercepat penyusunan penawaran." @reset="search = ''; category = ''" />
    <div v-else class="panel overflow-hidden">
      <div class="hidden md:block overflow-x-auto">
        <table class="table-std table-roomy">
          <thead><tr><th>Modul</th><th>Kategori</th><th>Hari kerja</th><th class="text-right">Harga</th><th><span class="sr-only">Aksi</span></th></tr></thead>
          <tbody>
            <tr v-for="t in paged" :key="t.id">
              <td><span class="font-medium">{{ t.name }}</span><p v-if="t.description" class="text-xs text-ink-500">{{ t.description }}</p></td>
              <td>{{ categoryOf(t) }}</td>
              <td>{{ days(t.days) }} hari<p class="text-xs text-ink-500">{{ rolesText(t) }}</p></td>
              <td class="num font-medium">{{ formatIDR(t.price) }}</td>
              <td class="whitespace-nowrap"><div class="flex items-center justify-end gap-1"><button type="button" class="btn-secondary" @click="openEdit(t)">Ubah</button><RowMenu :items="[{ label: 'Hapus modul', icon: TrashIcon, danger: true, onClick: () => remove(t) }]" :label="`Aksi ${t.name}`" /></div></td>
            </tr>
          </tbody>
        </table>
      </div>
      <ul class="md:hidden divide-y divide-ink-200 px-4">
        <li v-for="t in paged" :key="t.id" class="flex items-start gap-2 py-3.5">
          <button type="button" class="min-w-0 flex-1 text-left" @click="openEdit(t)">
            <span class="flex items-start justify-between gap-3"><span class="min-w-0 break-words text-sm font-semibold">{{ t.name }}</span><span class="shrink-0 text-sm font-medium">{{ formatIDR(t.price) }}</span></span>
            <span v-if="t.description" class="block text-xs text-ink-500">{{ t.description }}</span>
            <span class="mt-1.5 block text-xs text-ink-600">{{ categoryOf(t) }}&nbsp; / &nbsp;{{ rolesText(t) }}</span>
          </button>
          <RowMenu class="-mr-2 -mt-1.5" :items="[{ label: 'Hapus modul', icon: TrashIcon, danger: true, onClick: () => remove(t) }]" :label="`Aksi ${t.name}`" />
        </li>
      </ul>
      <AppPagination v-model:page="page" v-model:pageSize="pageSize" :total-pages="totalPages" :total="total" :range-start="rangeStart" :range-end="rangeEnd" />
    </div>
    <p class="text-xs text-ink-500">Harga dihitung dari hari kerja kali <NuxtLink to="/settings?tab=hpp" class="link-action !text-xs">tarif peran</NuxtLink> saat ini.</p>

    <AppModal v-if="editing" :title="editing.id ? 'Ubah template modul' : 'Template modul baru'" size="lg" @close="editing = null">
      <form class="space-y-4" @submit.prevent="save">
        <div class="grid grid-cols-2 gap-4">
          <label class="block min-w-0"><span class="label">Nama modul</span><input v-model="editing.name" class="input" required placeholder="Booking" /></label>
          <label class="block min-w-0"><span class="label">Kategori</span><input v-model="editing.category" class="input" list="tpl-categories" placeholder="Layanan" /></label>
          <datalist id="tpl-categories"><option v-for="c in categories" :key="c" :value="c" /></datalist>
        </div>
        <label class="block"><span class="label">Deskripsi, tampil di penawaran klien</span><textarea v-model="editing.description" class="input" rows="2" /></label>
        <div class="space-y-3">
          <div class="flex items-center justify-between"><h3 class="font-semibold">Peran dan hari kerja</h3><button type="button" class="btn-secondary" @click="addRoleLine"><PlusIcon />Peran</button></div>
          <div v-for="(line, i) in editing.roles" :key="i" class="grid grid-cols-[minmax(0,1fr)_6.5rem_2.25rem] sm:grid-cols-[minmax(0,1fr)_6.5rem_7.5rem_2.25rem] gap-2 items-center">
            <AppSelect
              v-model="line.roleId"
              :options="(roles || []).map((r) => ({ value: r.id, label: r.name, hint: `${formatIDR(r.dayRate)} per hari${r.active ? '' : ', nonaktif'}`, disabled: !r.active }))"
              placeholder="Pilih peran" searchable search-placeholder="Cari peran" required :aria-label="`Peran ${i + 1}`"
            />
            <label class="unit-input"><input v-model.number="line.days" type="number" min="0.5" step="0.5" required :aria-label="`Hari peran ${i + 1}`" /><span>hari</span></label>
            <span class="hidden sm:block text-right text-sm font-medium">{{ formatIDR((Number(line.days) || 0) * (roleById.get(line.roleId)?.dayRate || 0)) }}</span>
            <button type="button" class="grid h-10 w-9 place-items-center rounded-lg text-ink-500 hover:bg-red-50 hover:text-red-600" :aria-label="`Hapus peran ${i + 1}`" @click="editing.roles.splice(i, 1)"><XMarkIcon class="w-5 h-5" /></button>
          </div>
        </div>
        <dl class="sum-box"><div class="sum-box__total !pt-0"><dt>{{ days(preview.days) }} hari kerja, tarif saat ini</dt><dd>{{ formatIDR(preview.price) }}</dd></div></dl>
        <p v-if="errorMsg" class="text-sm text-red-600" role="alert">{{ errorMsg }}</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="editing = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving"><CheckIcon />Simpan</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
