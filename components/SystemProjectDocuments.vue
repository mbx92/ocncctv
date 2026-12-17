<script setup>
import { ArrowUpTrayIcon, LinkIcon, TrashIcon, DocumentIcon, ArrowTopRightOnSquareIcon } from '@heroicons/vue/24/outline'
import { DOCUMENT_KINDS, documentKindLabel } from '~/utils/systemExecution.js'

// Dokumen proyek: kontrak, spesifikasi, desain, BA UAT, BAST — file atau tautan.
const props = defineProps({ project: { type: Object, required: true } })
const emit = defineEmits(['changed'])

const exec = computed(() => props.project.execution)
const form = ref(null)
const saving = ref(false)
const fileInput = ref(null)

function openUpload() {
  form.value = { mode: 'file', title: '', kind: 'contract', url: '', file: null }
}
function openLink() {
  form.value = { mode: 'link', title: '', kind: 'design', url: '', file: null }
}

async function save() {
  saving.value = true
  try {
    const url = `/api/system-projects/${props.project.id}/documents`
    if (form.value.mode === 'file') {
      const file = fileInput.value?.files?.[0]
      if (!file) throw { data: { statusMessage: 'Pilih file dulu' } }
      const fd = new FormData()
      fd.append('file', file)
      fd.append('title', form.value.title)
      fd.append('kind', form.value.kind)
      await $fetch(url, { method: 'POST', body: fd })
    } else {
      await $fetch(url, { method: 'POST', body: { title: form.value.title, kind: form.value.kind, url: form.value.url } })
    }
    form.value = null
    emit('changed')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyimpan dokumen')
  } finally {
    saving.value = false
  }
}

async function remove(d) {
  if (!(await useConfirm().confirm(`Hapus dokumen "${d.title}"?`))) return
  await $fetch(`/api/system-project-documents/${d.id}`, { method: 'DELETE' })
  emit('changed')
}

function sizeLabel(bytes) {
  if (!bytes) return ''
  if (bytes > 1024 * 1024) return `${(bytes / 1024 / 1024).toFixed(1).replace('.', ',')} MB`
  return `${Math.ceil(bytes / 1024)} KB`
}
</script>

<template>
  <div class="panel">
    <div class="panel-header">
      <span class="panel-title">Dokumen</span>
      <div class="flex gap-2">
        <button type="button" class="btn-secondary" @click="openLink"><LinkIcon class="w-4 h-4" />Tautan</button>
        <button type="button" class="btn-primary" @click="openUpload"><ArrowUpTrayIcon class="w-4 h-4" />Unggah</button>
      </div>
    </div>
    <div class="divide-y divide-ink-100">
      <div v-for="d in exec.documents" :key="d.id" class="p-3 flex items-center gap-3">
        <component :is="d.url ? LinkIcon : DocumentIcon" class="w-5 h-5 text-ink-400 shrink-0" />
        <div class="flex-1 min-w-0">
          <a :href="`/api/system-project-documents/${d.id}`" target="_blank" rel="noopener" class="font-medium hover:underline">{{ d.title }}</a>
          <div class="text-xs text-ink-500">
            {{ documentKindLabel(d.kind) }} · {{ formatDate(d.createdAt) }}
            <span v-if="d.filename"> · {{ d.filename }} {{ sizeLabel(d.sizeBytes) }}</span>
            <span v-else-if="d.url" class="truncate"> · {{ d.url }}</span>
          </div>
        </div>
        <a :href="`/api/system-project-documents/${d.id}`" target="_blank" rel="noopener" class="btn-action"><ArrowTopRightOnSquareIcon class="w-3.5 h-3.5" /></a>
        <button type="button" class="btn-action-danger" @click="remove(d)"><TrashIcon class="w-3.5 h-3.5" /></button>
      </div>
      <p v-if="!exec.documents.length" class="p-6 text-center text-sm text-ink-500">Belum ada dokumen. Simpan kontrak, spesifikasi, tautan desain/repo, BA UAT, dan BAST di sini.</p>
    </div>

    <AppModal v-if="form" :title="form.mode === 'file' ? 'Unggah dokumen' : 'Simpan tautan'" @close="form = null">
      <form class="space-y-3" @submit.prevent="save">
        <div v-if="form.mode === 'file'">
          <label class="label">File (PDF, gambar, Office, ZIP · maks. 50 MB)</label>
          <input ref="fileInput" type="file" class="input" accept=".pdf,.png,.jpg,.jpeg,.webp,.doc,.docx,.xls,.xlsx,.zip,.txt" required />
        </div>
        <div v-else><label class="label">URL</label><input v-model="form.url" type="url" class="input" required placeholder="https://figma.com/…" /></div>
        <div><label class="label">Judul</label><input v-model="form.title" class="input" :placeholder="form.mode === 'file' ? 'Kosongkan = nama file' : 'Desain Figma v2'" /></div>
        <div>
          <label class="label">Jenis</label>
          <select v-model="form.kind" class="input">
            <option v-for="k in DOCUMENT_KINDS" :key="k.value" :value="k.value">{{ k.label }}</option>
          </select>
        </div>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="form = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving">{{ saving ? 'Menyimpan…' : 'Simpan' }}</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
