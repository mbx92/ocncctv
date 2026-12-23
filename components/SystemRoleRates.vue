<script setup>
import { PlusIcon, PencilSquareIcon, TrashIcon } from '@heroicons/vue/24/outline'

// Tarif harian per peran untuk Proyek Sistem (Pengaturan → Harga).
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
  <div class="panel">
    <div class="panel-header">
      <div>
        <span class="panel-title">Tarif harian per peran</span>
        <p class="text-xs text-ink-500 mt-0.5">Dipakai template modul & penawaran Proyek Sistem. Biaya & margin hanya tampil di aplikasi, tidak di dokumen klien.</p>
      </div>
      <button v-if="editable" type="button" class="btn-secondary shrink-0 whitespace-nowrap" @click="openNew"><PlusIcon class="w-4 h-4" />Tambah peran</button>
    </div>
    <div class="overflow-x-auto">
      <table class="table-std">
        <thead>
          <tr>
            <th>Peran</th>
            <th class="text-right">Tarif / hari</th>
            <th class="text-right">Biaya internal / hari</th>
            <th class="text-right">Margin</th>
            <th>Status</th>
            <th v-if="editable" class="w-20"></th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="r in roles" :key="r.id" :class="r.active ? '' : 'opacity-60'">
            <td>
              <div class="font-medium">{{ r.name }}</div>
              <div v-if="r.description" class="text-xs text-ink-500">{{ r.description }}</div>
            </td>
            <td class="text-right num">{{ formatIDR(r.dayRate) }}</td>
            <td class="text-right num text-ink-500">{{ r.dayCost == null ? '—' : formatIDR(r.dayCost) }}</td>
            <td class="text-right num">{{ marginPct(r) == null ? '—' : `${marginPct(r)}%` }}</td>
            <td>
              <span class="badge" :class="r.active ? 'bg-emerald-100 text-emerald-700' : 'bg-ink-200 text-ink-500'">{{ r.active ? 'Aktif' : 'Nonaktif' }}</span>
            </td>
            <td v-if="editable" class="whitespace-nowrap text-right">
              <button type="button" class="btn-action" title="Ubah" @click="openEdit(r)"><PencilSquareIcon class="w-4 h-4" /></button>
              <button type="button" class="btn-action-danger" title="Hapus" @click="remove(r)"><TrashIcon class="w-4 h-4" /></button>
            </td>
          </tr>
          <tr v-if="!roles?.length">
            <td :colspan="editable ? 6 : 5" class="text-center text-ink-500 py-6">Belum ada peran.</td>
          </tr>
        </tbody>
      </table>
    </div>
    <p class="px-4 py-3 text-xs text-ink-500 border-t border-ink-100">
      Mengubah tarif tidak mengubah penawaran yang sudah dibuat. Di editor penawaran ada tombol "Perbarui ke tarif terbaru" untuk draf.
    </p>

    <AppModal v-if="editing" :title="editing.id ? 'Ubah peran' : 'Tambah peran'" @close="editing = null">
      <form class="space-y-3" @submit.prevent="save">
        <div>
          <label class="label">Nama peran</label>
          <input v-model="editing.name" class="input" required maxlength="80" />
        </div>
        <div>
          <label class="label">Keterangan</label>
          <input v-model="editing.description" class="input" maxlength="300" />
        </div>
        <div class="grid grid-cols-2 gap-3">
          <div>
            <label class="label">Tarif jual / hari</label>
            <IdrInput v-model="editing.dayRate" required />
          </div>
          <div>
            <label class="label">Biaya internal / hari</label>
            <IdrInput :model-value="editing.dayCost ?? 0" @update:model-value="(v) => (editing.dayCost = v || null)" />
            <p class="text-xs text-ink-500 mt-1">Kosongkan (0) jika tidak dihitung.</p>
          </div>
        </div>
        <div class="grid grid-cols-2 gap-3 items-end">
          <div>
            <label class="label">Urutan</label>
            <input v-model.number="editing.sortOrder" type="number" min="0" class="input-num" />
          </div>
          <label class="flex items-center gap-2 text-sm pb-2">
            <input v-model="editing.active" type="checkbox" />
            Aktif (bisa dipilih di penawaran)
          </label>
        </div>
        <div class="flex justify-end gap-2 pt-2">
          <button type="button" class="btn-secondary" @click="editing = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving">Simpan</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
