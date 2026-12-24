<script setup>
import { CheckIcon, PlusIcon, TrashIcon } from '@heroicons/vue/24/outline'

// Tarif harian per peran untuk Proyek Sistem (Pengaturan, Harga).
// Harga modul = Σ (hari × tarif peran). Penawaran menyimpan salinan tarif,
// jadi perubahan di sini hanya berlaku untuk penawaran baru.
defineProps({ editable: Boolean })

const { data: roles, refresh } = await useFetch('/api/system-roles', { default: () => [] })
const editing = ref(null)
const saving = ref(false)

function marginPct(r) {
  if (!r.dayRate || r.dayCost == null) return null
  return Math.round(((r.dayRate - r.dayCost) / r.dayRate) * 100)
}

function openNew() {
  editing.value = { name: '', description: '', dayRate: 0, dayCost: null, active: true, sortOrder: (roles.value?.length || 0) + 1 }
}

function openEdit(r) {
  editing.value = { ...r }
}

async function save() {
  saving.value = true
  try {
    const body = { ...editing.value }
    if (body.id) await $fetch(`/api/system-roles/${body.id}`, { method: 'PUT', body })
    else await $fetch('/api/system-roles', { method: 'POST', body })
    editing.value = null
    await refresh()
    useToast().success('Tarif peran tersimpan.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyimpan peran')
  } finally {
    saving.value = false
  }
}

async function remove(r) {
  editing.value = null
  if (!(await useConfirm().confirm(`Hapus peran "${r.name}"?`))) return
  try {
    await $fetch(`/api/system-roles/${r.id}`, { method: 'DELETE' })
    await refresh()
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus peran')
  }
}
</script>

<template>
  <section class="space-y-3">
    <div class="flex items-center justify-between gap-3">
      <div><h2 class="panel-title">Tarif harian per peran</h2><p class="text-xs text-ink-500">Dipakai template modul dan penawaran proyek sistem. Biaya dan margin tidak tampil ke klien.</p></div>
      <button v-if="editable" type="button" class="btn-secondary shrink-0" @click="openNew"><PlusIcon />Tambah<span class="max-sm:hidden -ml-1">peran</span></button>
    </div>
    <div class="panel overflow-hidden">
      <p v-if="!roles?.length" class="px-4 py-10 text-center text-sm text-ink-500">Belum ada peran.</p>
      <template v-else>
        <ul class="divide-y divide-ink-200 px-4 md:hidden">
          <li v-for="r in roles" :key="r.id">
            <component :is="editable ? 'button' : 'div'" :type="editable ? 'button' : null" class="flex w-full items-start justify-between gap-3 py-3.5 text-left" @click="editable && openEdit(r)">
              <span class="min-w-0"><span class="block text-sm font-semibold break-words">{{ r.name }}</span><span class="block text-xs text-ink-500">{{ r.dayCost == null ? 'Biaya belum diisi' : `Biaya ${formatIDR(r.dayCost)}, margin ${marginPct(r) ?? 0}%` }}</span></span>
              <span class="shrink-0 text-right"><span class="block text-sm font-semibold">{{ formatIDR(r.dayRate) }}</span><span v-if="!r.active" class="badge mt-0.5 bg-ink-50 text-ink-600">Nonaktif</span></span>
            </component>
          </li>
        </ul>
        <table class="table-std table-roomy hidden md:table">
          <thead><tr><th>Peran</th><th class="text-right">Tarif per hari</th><th class="text-right">Biaya internal</th><th class="text-right">Margin</th><th>Status</th><th v-if="editable"><span class="sr-only">Aksi</span></th></tr></thead>
          <tbody>
            <tr v-for="r in roles" :key="r.id">
              <td><p class="font-medium">{{ r.name }}</p><p v-if="r.description" class="text-xs text-ink-500">{{ r.description }}</p></td>
              <td class="num">{{ formatIDR(r.dayRate) }}</td>
              <td class="num">{{ r.dayCost == null ? '–' : formatIDR(r.dayCost) }}</td>
              <td class="num">{{ marginPct(r) == null ? '–' : `${marginPct(r)}%` }}</td>
              <td><span class="badge" :class="r.active ? 'bg-green-100 text-green-700' : 'bg-ink-50 text-ink-600'">{{ r.active ? 'Aktif' : 'Nonaktif' }}</span></td>
              <td v-if="editable" class="!py-1.5 text-right"><button type="button" class="btn-secondary" :aria-label="`Ubah ${r.name}`" @click="openEdit(r)">Ubah</button></td>
            </tr>
          </tbody>
        </table>
      </template>
    </div>
    <p class="note-box bg-accent-100 text-accent-700">Tarif baru tidak mengubah penawaran yang sudah dibuat. Draf bisa memakai tarif terbaru lewat tombol di editor penawaran.</p>

    <AppModal v-if="editing" :title="editing.id ? 'Ubah peran' : 'Tambah peran'" @close="editing = null">
      <form class="space-y-4" @submit.prevent="save">
        <div><label class="label" for="role-name">Nama peran</label><input id="role-name" v-model="editing.name" class="input" required maxlength="80" /></div>
        <div><label class="label" for="role-desc">Keterangan</label><input id="role-desc" v-model="editing.description" class="input" maxlength="300" /></div>
        <div class="grid grid-cols-2 gap-3">
          <div><label class="label">Tarif jual per hari</label><IdrInput v-model="editing.dayRate" required /></div>
          <div><label class="label">Biaya per hari</label><IdrInput :model-value="editing.dayCost ?? 0" @update:model-value="(v) => (editing.dayCost = v || null)" /></div>
        </div>
        <p class="text-xs text-ink-500 !mt-2">Isi biaya 0 jika tidak dihitung.</p>
        <div><label class="label" for="role-order">Urutan</label><input id="role-order" v-model.number="editing.sortOrder" type="number" min="0" class="input" /></div>
        <AppSwitch v-model="editing.active" label="Aktif" hint="Bisa dipilih di penawaran" />
        <div class="flex gap-2 pt-1">
          <button v-if="editing.id" type="button" class="btn-danger mr-auto" @click="remove(editing)"><TrashIcon />Hapus</button>
          <button type="button" class="btn-secondary ml-auto" @click="editing = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving"><CheckIcon />{{ saving ? 'Menyimpan…' : 'Simpan' }}</button>
        </div>
      </form>
    </AppModal>
  </section>
</template>
