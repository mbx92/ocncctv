<script setup>
import { formatBytes } from '~/utils/coolifyMonitor.js'
import { ArrowUpTrayIcon, CheckIcon, DeviceTabletIcon, PlusIcon, TrashIcon, XMarkIcon } from '@heroicons/vue/24/outline'

const { data: releases, refresh, status } = await useFetch('/api/app-releases')
const isAdmin = computed(() => useState('authUser').value?.role === 'admin')
const { confirm } = useConfirm()

const fileInput = ref(null)
const file = ref(null)
const notes = ref('')
const mandatory = ref(false)
const uploading = ref(false)
const progress = ref(0)
const errorMsg = ref('')

const showAll = ref(false)
const history = computed(() => (releases.value || []).slice(1, showAll.value ? undefined : 4))
const latest = computed(() => releases.value?.[0] || null)

const dragging = ref(false)

function setFile(f) {
  if (f && !/\.apk$/i.test(f.name)) {
    errorMsg.value = 'File harus berformat .apk'
    return
  }
  file.value = f || null
  errorMsg.value = ''
}

function pickFile(e) {
  setFile(e.target.files?.[0] || null)
}

function dropFile(e) {
  dragging.value = false
  if (uploading.value) return
  setFile(e.dataTransfer?.files?.[0] || null)
}

function clearFile() {
  file.value = null
  if (fileInput.value) fileInput.value.value = ''
}

// Upload bertahap per 5 MB: satu request besar (puluhan MB) bisa diputus Cloudflare/proxy.
const CHUNK_SIZE = 5 * 1024 * 1024
const CHUNK_RETRIES = 3

class UploadError extends Error {}

// XHR agar progres per potongan terlihat.
function sendChunk(url, blob, onProgress) {
  return new Promise((resolve, reject) => {
    const xhr = new XMLHttpRequest()
    xhr.open('POST', url)
    xhr.setRequestHeader('Content-Type', 'application/octet-stream')
    xhr.upload.onprogress = (e) => onProgress(e.loaded)
    xhr.onload = () => {
      if (xhr.status >= 200 && xhr.status < 300) return resolve()
      let data = null
      try {
        data = JSON.parse(xhr.responseText)
      } catch {
        data = null
      }
      // 4xx = ditolak server (tidak perlu diulang); 5xx/proxy = boleh diulang.
      const err = new UploadError(data?.statusMessage || data?.message || `Gagal mengunggah (${xhr.status})`)
      err.retry = xhr.status >= 500 || xhr.status === 408 || xhr.status === 429
      reject(err)
    }
    xhr.onerror = () => {
      const err = new UploadError('Koneksi terputus saat mengunggah')
      err.retry = true
      reject(err)
    }
    xhr.send(blob)
  })
}

async function upload() {
  if (!file.value) return
  const f = file.value
  const total = Math.max(1, Math.ceil(f.size / CHUNK_SIZE))
  const uploadId = crypto.randomUUID()
  uploading.value = true
  progress.value = 0
  errorMsg.value = ''
  try {
    for (let i = 0; i < total; i++) {
      const blob = f.slice(i * CHUNK_SIZE, Math.min(f.size, (i + 1) * CHUNK_SIZE))
      const url = `/api/app-releases/chunks?uploadId=${uploadId}&index=${i}&total=${total}`
      for (let attempt = 1; ; attempt++) {
        try {
          await sendChunk(url, blob, (loaded) => {
            progress.value = Math.min(99, Math.round(((i * CHUNK_SIZE + loaded) / f.size) * 100))
          })
          break
        } catch (e) {
          if (!e.retry || attempt >= CHUNK_RETRIES) {
            if (total > 1) e.message = `${e.message} (potongan ${i + 1} dari ${total})`
            throw e
          }
          await new Promise((r) => setTimeout(r, 1000 * attempt))
        }
      }
    }
    const data = await $fetch('/api/app-releases', {
      method: 'POST',
      body: {
        uploadId,
        total,
        filename: f.name,
        notes: notes.value,
        mandatory: mandatory.value ? '1' : '0',
        platform: 'android-tablet'
      }
    })
    progress.value = 100
    useToast().success(`Versi ${data?.versionName} (build ${data?.versionCode}) dirilis. Tablet akan mendeteksi pembaruan.`)
    file.value = null
    notes.value = ''
    mandatory.value = false
    if (fileInput.value) fileInput.value.value = ''
    await refresh()
  } catch (e) {
    errorMsg.value =
      e instanceof UploadError ? e.message : e?.data?.statusMessage || e?.message || 'Gagal merilis versi'
  } finally {
    uploading.value = false
  }
}

async function remove(row) {
  const ok = await confirm(
    `Hapus rilis ${row.versionName} (build ${row.versionCode})? Tablet yang belum memperbarui akan melihat rilis sebelumnya sebagai versi terbaru.`,
    { title: 'Hapus rilis' }
  )
  if (!ok) return
  try {
    await $fetch(`/api/app-releases/${row.id}`, { method: 'DELETE' })
    await refresh()
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus rilis')
  }
}
</script>

<template>
  <div class="grid grid-cols-1 items-start gap-3 md:gap-4 lg:grid-cols-[minmax(0,1fr)_20rem]">
    <form v-if="isAdmin" class="set-card" @submit.prevent="upload">
      <h2 class="panel-title">Rilis baru</h2>
      <label
        class="flex min-h-28 flex-col items-center justify-center gap-2 rounded-panel border border-dashed px-4 py-5 text-center transition-colors"
        :class="[dragging ? 'border-accent-500 bg-accent-100' : 'border-ink-300 bg-ink-50 hover:border-accent-400', uploading ? 'cursor-not-allowed opacity-60' : 'cursor-pointer']"
        @dragover.prevent="dragging = !uploading"
        @dragleave.prevent="dragging = false"
        @drop.prevent="dropFile"
      >
        <template v-if="file">
          <span class="flex max-w-full items-center gap-2 text-sm font-semibold"><DeviceTabletIcon class="h-5 w-5 shrink-0 text-accent-500" /><span class="truncate">{{ file.name }}</span>
            <button v-if="!uploading" type="button" class="grid h-8 w-8 shrink-0 place-items-center rounded-lg text-ink-500 hover:bg-ink-200" aria-label="Batalkan pilihan file" @click.prevent="clearFile"><XMarkIcon class="h-4 w-4" /></button></span>
          <span class="text-xs text-ink-500">{{ formatBytes(file.size) }}, klik untuk mengganti</span>
        </template>
        <template v-else><span class="btn-secondary pointer-events-none"><PlusIcon />Pilih file APK</span><span class="text-xs text-ink-500">Atau seret ke sini, maks 200 MB</span></template>
        <input ref="fileInput" type="file" accept=".apk,application/vnd.android.package-archive" class="sr-only" :disabled="uploading" @change="pickFile" />
      </label>
      <div><label class="label" for="apk-notes">Catatan rilis</label><textarea id="apk-notes" v-model="notes" class="input" rows="3" maxlength="2000" placeholder="Tulis apa yang berubah" :disabled="uploading" /></div>
      <AppSwitch v-model="mandatory" label="Wajib diperbarui" hint="Tablet tidak bisa menunda" :disabled="uploading" />
      <div v-if="uploading" class="h-1.5 overflow-hidden rounded-full bg-ink-200" role="progressbar" :aria-valuenow="progress" aria-valuemin="0" aria-valuemax="100"><div class="h-full rounded-full bg-accent-500 dark:bg-accent-400 transition-all" :style="{ width: `${progress}%` }" /></div>
      <p v-if="errorMsg" class="text-sm text-red-600" role="alert">{{ errorMsg }}</p>
      <button type="submit" class="btn-primary" :disabled="!file || uploading"><component :is="uploading ? ArrowUpTrayIcon : CheckIcon" />{{ uploading ? `Mengunggah ${progress}%` : 'Rilis versi ini' }}</button>
      <p class="text-xs text-ink-500">Versi dibaca dari APK. Nomor build harus lebih besar dari rilis terakhir, diatur di tablet/pubspec.yaml. Tablet memeriksa pembaruan saat aplikasi dibuka.</p>
    </form>
    <p v-else class="panel p-5 text-sm text-ink-500">Hanya admin yang bisa merilis versi baru.</p>

    <div class="space-y-3 md:space-y-4">
      <section class="panel-dark p-5 md:p-6">
        <h2 class="panel-title !text-white">Versi terbaru</h2>
        <dl v-if="latest" class="mt-3 space-y-2.5 text-sm [&>div]:flex [&>div]:justify-between [&>div]:gap-3 [&_dt]:text-ink-300 [&_dd]:font-semibold [&_dd]:text-right">
          <div><dt>Versi</dt><dd>{{ latest.versionName }}, build {{ latest.versionCode }}</dd></div>
          <div><dt>Dirilis</dt><dd>{{ formatDate(latest.createdAt) }}</dd></div>
          <div><dt>Ukuran</dt><dd>{{ formatBytes(latest.sizeBytes) }}</dd></div>
          <div v-if="latest.mandatory"><dt>Pembaruan</dt><dd>Wajib</dd></div>
        </dl>
        <p v-else class="mt-2 text-sm text-ink-300">{{ status === 'pending' ? 'Memuat…' : 'Belum ada rilis.' }}</p>
        <p v-if="latest?.notes" class="mt-3 border-t border-ink-700 pt-3 text-sm text-ink-300 whitespace-pre-line break-words">{{ latest.notes }}</p>
        <button v-if="isAdmin && latest" type="button" class="btn-night mt-4 w-full" @click="remove(latest)"><TrashIcon />Hapus rilis ini</button>
      </section>
      <section v-if="history.length" class="panel p-5 md:p-6">
        <div class="flex items-baseline justify-between"><h2 class="panel-title">Riwayat</h2><button v-if="releases.length > 4" type="button" class="link-action" @click="showAll = !showAll">{{ showAll ? 'Ringkas' : 'Semua' }}</button></div>
        <ul class="mt-1 divide-y divide-ink-200">
          <li v-for="row in history" :key="row.id" class="flex items-start justify-between gap-2 py-3 text-sm last:pb-0">
            <div class="min-w-0"><p class="font-semibold">{{ row.versionName }}, build {{ row.versionCode }}</p><p class="text-xs text-ink-500">{{ formatDate(row.createdAt) }}, {{ formatBytes(row.sizeBytes) }}{{ row.mandatory ? ', wajib' : '' }}</p><p v-if="row.notes" class="mt-1 text-xs text-ink-600 whitespace-pre-line break-words">{{ row.notes }}</p></div>
            <RowMenu v-if="isAdmin" :label="`Aksi versi ${row.versionName}`" :items="[{ label: 'Hapus rilis', icon: TrashIcon, danger: true, onClick: () => remove(row) }]" />
          </li>
        </ul>
      </section>
    </div>
  </div>
</template>
