<script setup>
import { ArrowUpTrayIcon, LinkIcon, TrashIcon, CheckIcon, DocumentTextIcon } from '@heroicons/vue/24/outline'
import { DOCUMENT_KINDS, documentKindLabel } from '~/utils/systemExecution.js'
import { shortDate } from '~/utils/dateText.js'

// Dokumen proyek: kontrak, spesifikasi, desain, BA UAT, BAST — file atau tautan.
const props = defineProps({ project: { type: Object, required: true }, today: { type: String, required: true } })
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
      const file = form.value.file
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
  try {
    await $fetch(`/api/system-project-documents/${d.id}`, { method: 'DELETE' })
    emit('changed')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus')
  }
}

function sizeLabel(bytes) {
  if (!bytes) return ''
  if (bytes > 1024 * 1024) return `${(bytes / 1024 / 1024).toFixed(1).replace('.', ',')} MB`
  return `${Math.ceil(bytes / 1024)} KB`
}

const KIND_BADGE = {
  contract: 'bg-accent-100 text-accent-700', design: 'bg-violet-100 text-violet-700', uat: 'bg-emerald-100 text-emerald-700', bast: 'bg-amber-100 text-amber-700'
}
function hostOf(url) {
  try { return new URL(url).host } catch { return url }
}
const metaOf = (d) => [shortDate(d.createdAt, props.today), d.filename ? [d.filename !== d.title && d.filename, sizeLabel(d.sizeBytes)].filter(Boolean).join(', ') : d.url && `tautan ${hostOf(d.url)}`].filter(Boolean).join(', ')
</script>


<template>
  <section class="panel p-4 md:p-6">
    <div class="flex items-center justify-between gap-3">
      <h2 class="panel-title">Dokumen</h2>
      <div class="flex gap-4">
        <button type="button" class="link-action" @click="openLink">Simpan tautan</button>
        <button type="button" class="link-action" @click="openUpload">Unggah</button>
      </div>
    </div>
    <ul v-if="exec.documents.length" class="mt-1 divide-y divide-ink-200">
      <li v-for="d in exec.documents" :key="d.id" class="flex items-center gap-2 py-3">
        <div class="min-w-0 flex-1">
          <p class="text-sm font-semibold break-words">{{ d.title }}</p>
          <p class="text-xs text-ink-500 break-words">{{ metaOf(d) }}</p>
          <span class="badge mt-1 sm:hidden" :class="KIND_BADGE[d.kind] || 'bg-ink-100 text-ink-600'">{{ documentKindLabel(d.kind) }}</span>
        </div>
        <span class="badge shrink-0 max-sm:hidden" :class="KIND_BADGE[d.kind] || 'bg-ink-100 text-ink-600'">{{ documentKindLabel(d.kind) }}</span>
        <a :href="`/api/system-project-documents/${d.id}`" target="_blank" rel="noopener" class="btn-secondary shrink-0 sm:ml-2">Buka</a>
        <RowMenu class="-mr-2" :items="[{ label: 'Hapus dokumen', icon: TrashIcon, danger: true, onClick: () => remove(d) }]" :label="`Aksi ${d.title}`" />
      </li>
    </ul>
    <p v-else class="mt-2 text-sm text-ink-500">Belum ada dokumen. Simpan kontrak, spesifikasi, tautan desain, berita acara UAT, dan BAST di sini.</p>

    <AppModal v-if="form" :title="form.mode === 'file' ? 'Unggah dokumen' : 'Simpan tautan'" :subtitle="`${project.name}, ${project.customerName}`" @close="form = null">
      <form class="space-y-4" @submit.prevent="save">
        <div v-if="form.mode === 'file'">
          <div class="flex flex-col items-center gap-2 rounded-panel bg-ink-50 p-5 text-center" @dragover.prevent @drop.prevent="form.file = $event.dataTransfer?.files?.[0] || form.file">
            <DocumentTextIcon class="h-7 w-7 text-ink-500" />
            <p v-if="form.file" class="max-w-full break-words text-sm font-semibold">{{ form.file.name }}<span class="block text-xs font-normal text-ink-500">{{ sizeLabel(form.file.size) }}</span></p>
            <button type="button" class="btn-secondary" @click="fileInput.click()"><ArrowUpTrayIcon v-if="!form.file" />{{ form.file ? 'Ganti file' : 'Pilih file' }}</button>
            <input ref="fileInput" type="file" class="sr-only" tabindex="-1" aria-label="File dokumen" accept=".pdf,.png,.jpg,.jpeg,.webp,.doc,.docx,.xls,.xlsx,.zip,.txt" @change="form.file = $event.target.files?.[0] || form.file" />
          </div>
          <p class="mt-1 text-xs text-ink-500">PDF, gambar, Office, atau ZIP, maksimal 50 MB.</p>
        </div>
        <label v-else class="block"><span class="label">Alamat tautan</span><input v-model="form.url" type="url" class="input" required placeholder="https://" /></label>
        <label class="block"><span class="label">Judul</span><input v-model="form.title" class="input" :placeholder="form.mode === 'file' ? 'Kosongkan untuk memakai nama file' : 'Desain layar'" /></label>
        <div><span class="label">Jenis</span><AppSelect v-model="form.kind" :options="DOCUMENT_KINDS" required aria-label="Jenis" /></div>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="form = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving || (form.mode === 'file' && !form.file)"><component :is="form.mode === 'file' ? CheckIcon : LinkIcon" />{{ saving ? 'Menyimpan…' : 'Simpan' }}</button>
        </div>
      </form>
    </AppModal>
  </section>
</template>
