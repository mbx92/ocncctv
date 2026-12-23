<script setup>
import { PlusIcon } from '@heroicons/vue/24/outline'

// Dialog tambah/hapus untuk daftar nama sederhana (supplier, teknisi, kategori).
const props = defineProps({
  title: { type: String, required: true },
  noun: { type: String, required: true }, // "supplier"
  endpoint: { type: String, required: true },
  placeholder: { type: String, default: '' },
  withNotes: { type: Boolean, default: false },
  deleteNote: { type: String, default: '' },
  nested: { type: Boolean, default: false }
})
const emit = defineEmits(['close', 'created', 'changed', 'removed'])

const { data: rows, refresh } = await useFetch(props.endpoint)
const form = ref({ name: '', notes: '' })
const errorMsg = ref('')
const saving = ref(false)

async function save() {
  errorMsg.value = ''
  saving.value = true
  try {
    const created = await $fetch(props.endpoint, { method: 'POST', body: form.value })
    await refresh()
    form.value = { name: '', notes: '' }
    useToast().success(`${props.noun[0].toUpperCase()}${props.noun.slice(1)} "${created.name}" ditambahkan.`)
    emit('created', created)
    emit('changed')
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || `Gagal menambah ${props.noun}`
  } finally {
    saving.value = false
  }
}

async function remove(row) {
  if (!(await useConfirm().confirm(`Hapus ${props.noun} "${row.name}"? ${props.deleteNote}`.trim()))) return
  try {
    await $fetch(`${props.endpoint}/${row.id}`, { method: 'DELETE' })
    await refresh()
    emit('removed', row)
    emit('changed')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus')
  }
}
</script>

<template>
  <AppModal :title="title" :nested="nested" @close="emit('close')">
    <form class="rounded-panel bg-ink-50 p-4 space-y-3" @submit.prevent="save">
      <label class="block">
        <span class="label">{{ noun[0].toUpperCase() + noun.slice(1) }} baru</span>
        <input v-model="form.name" class="input" required :placeholder="placeholder" />
      </label>
      <label v-if="withNotes" class="block">
        <span class="label">Catatan</span>
        <input v-model="form.notes" class="input" placeholder="Opsional" />
      </label>
      <p v-if="errorMsg" class="text-sm text-red-600">{{ errorMsg }}</p>
      <div class="flex justify-end">
        <button type="submit" class="btn-primary" :disabled="saving"><PlusIcon />{{ saving ? 'Menyimpan…' : 'Tambah' }}</button>
      </div>
    </form>

    <ul v-if="rows?.length" class="mt-3 divide-y divide-ink-200 max-h-72 overflow-y-auto">
      <li v-for="row in rows" :key="row.id" class="flex min-h-14 items-center gap-3 py-2">
        <div class="min-w-0 flex-1">
          <p class="text-sm font-medium break-words">{{ row.name }}</p>
          <p v-if="row.notes" class="text-xs text-ink-500 break-words">{{ row.notes }}</p>
        </div>
        <span v-if="row.isSystem" class="text-xs text-ink-500">bawaan</span>
        <button v-else type="button" class="btn-secondary shrink-0" :aria-label="`Hapus ${row.name}`" @click="remove(row)">Hapus</button>
      </li>
    </ul>
    <p v-else class="py-6 text-center text-sm text-ink-500">Belum ada {{ noun }}.</p>
    <div class="mt-3 flex justify-end"><button type="button" class="btn-secondary" @click="emit('close')">Tutup</button></div>
  </AppModal>
</template>
