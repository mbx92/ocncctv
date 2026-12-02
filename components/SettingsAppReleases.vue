<script setup>
import { ArrowUpTrayIcon, TrashIcon, DeviceTabletIcon, XMarkIcon } from '@heroicons/vue/24/outline'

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

const latest = computed(() => releases.value?.[0] || null)

function formatBytes(bytes) {
  const n = Number(bytes) || 0
  if (n >= 1024 * 1024) return `${(n / 1024 / 1024).toFixed(1).replace('.', ',')} MB`
  if (n >= 1024) return `${Math.round(n / 1024)} KB`
  return `${n} B`
}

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
  <div class="space-y-4">
    <div class="panel">
      <div class="panel-header">
        <span class="panel-title">Aplikasi tablet (Android)</span>
      </div>
      <div class="p-4 space-y-4">
        <div class="flex items-start gap-3">
          <DeviceTabletIcon class="w-8 h-8 text-ink-400 shrink-0" />
          <div class="text-sm text-ink-600 space-y-1">
            <p>
              Unggah APK baru di sini. Tablet memeriksa pembaruan saat aplikasi dibuka dan saat kembali aktif,
              lalu menawarkan unduh &amp; pasang. APK hanya bisa diunduh dari aplikasi tablet yang sudah login,
              tidak dari browser.
            </p>
            <p class="text-xs text-ink-500">
              Versi dibaca otomatis dari APK. Setiap rilis harus punya nomor build lebih besar: naikkan
              <code class="font-mono">version: x.y.z+BUILD</code> di <code class="font-mono">tablet/pubspec.yaml</code>
              sebelum <code class="font-mono">flutter build apk</code>.
            </p>
          </div>
        </div>

        <div v-if="latest" class="rounded-panel border border-ink-200 bg-ink-50 p-3 text-sm flex flex-wrap items-center gap-x-6 gap-y-1">
          <div>
            <span class="text-xs uppercase text-ink-500">Versi terbaru</span>
            <div class="font-semibold">{{ latest.versionName }} <span class="font-mono text-ink-500">· build {{ latest.versionCode }}</span></div>
          </div>
          <div>
            <span class="text-xs uppercase text-ink-500">Dirilis</span>
            <div>{{ formatDate(latest.createdAt) }}</div>
          </div>
        </div>
        <p v-else-if="status !== 'pending'" class="text-sm text-ink-500">Belum ada rilis yang diunggah.</p>

        <form v-if="isAdmin" class="space-y-3 border-t border-ink-100 pt-4" @submit.prevent="upload">
          <div>
            <label class="label">File APK</label>
            <label
              class="flex items-center gap-3 rounded-panel border-2 border-dashed px-4 py-3 transition-colors"
              :class="[
                dragging ? 'border-accent-500 bg-accent-50' : file ? 'border-ink-200 bg-ink-50' : 'border-ink-300 bg-white hover:border-accent-400 hover:bg-accent-50/50',
                uploading ? 'opacity-60 cursor-not-allowed' : 'cursor-pointer'
              ]"
              @dragover.prevent="dragging = !uploading"
              @dragleave.prevent="dragging = false"
              @drop.prevent="dropFile"
            >
              <span class="grid place-items-center w-10 h-10 shrink-0 rounded-full bg-accent-100 text-accent-500">
                <DeviceTabletIcon v-if="file" class="w-5 h-5" />
                <ArrowUpTrayIcon v-else class="w-5 h-5" />
              </span>
              <span v-if="file" class="flex-1 min-w-0">
                <span class="block text-sm font-medium text-ink-900 truncate">{{ file.name }}</span>
                <span class="block text-xs text-ink-500">{{ formatBytes(file.size) }} · klik untuk mengganti</span>
              </span>
              <span v-else class="flex-1 min-w-0">
                <span class="block text-sm font-medium text-ink-900">Pilih file APK</span>
                <span class="block text-xs text-ink-500">atau seret ke sini · maks. 200 MB</span>
              </span>
              <button
                v-if="file && !uploading"
                type="button"
                class="grid place-items-center w-8 h-8 shrink-0 rounded-full text-ink-400 hover:text-ink-700 hover:bg-ink-100"
                aria-label="Batalkan pilihan file"
                @click.prevent="clearFile"
              >
                <XMarkIcon class="w-4 h-4" />
              </button>
              <input
                ref="fileInput"
                type="file"
                accept=".apk,application/vnd.android.package-archive"
                class="sr-only"
                :disabled="uploading"
                @change="pickFile"
              />
            </label>
          </div>
          <div>
            <label class="label">Catatan rilis (tampil di tablet)</label>
            <textarea
              v-model="notes"
              class="input min-h-[80px]"
              maxlength="2000"
              placeholder="- Menu Katalog supplier&#10;- Perbaikan tampilan invoice resmi"
              :disabled="uploading"
            ></textarea>
          </div>
          <label class="flex items-center gap-2 text-sm">
            <input v-model="mandatory" type="checkbox" :disabled="uploading" />
            Wajib diperbarui (tablet tidak bisa menunda)
          </label>
          <div v-if="uploading" class="h-2 rounded bg-ink-100 overflow-hidden">
            <div class="h-full bg-accent-500 transition-all" :style="{ width: `${progress}%` }"></div>
          </div>
          <p v-if="errorMsg" class="text-sm text-red-600">{{ errorMsg }}</p>
          <button type="submit" class="btn-primary" :disabled="!file || uploading">
            <ArrowUpTrayIcon class="w-4 h-4" />{{ uploading ? `Mengunggah… ${progress}%` : 'Unggah & rilis' }}
          </button>
        </form>
        <p v-else class="text-sm text-ink-500">Hanya admin yang bisa merilis versi baru.</p>
      </div>
    </div>

    <div v-if="releases?.length" class="panel">
      <div class="panel-header">
        <span class="panel-title">Riwayat rilis</span>
      </div>
      <div class="overflow-x-auto">
        <table class="w-full text-sm">
          <thead>
            <tr class="text-left text-xs uppercase text-ink-500 border-b border-ink-200">
              <th class="py-2 px-3">Versi</th>
              <th class="py-2 px-3">Tanggal</th>
              <th class="py-2 px-3">Ukuran</th>
              <th class="py-2 px-3">Catatan</th>
              <th class="py-2 px-3"></th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="row in releases" :key="row.id" class="border-b border-ink-100 align-top">
              <td class="py-2 px-3 whitespace-nowrap">
                <span class="font-semibold">{{ row.versionName }}</span>
                <span class="font-mono text-ink-500"> · {{ row.versionCode }}</span>
                <span v-if="row.mandatory" class="ml-1 badge bg-amber-100 text-amber-800">Wajib</span>
              </td>
              <td class="py-2 px-3 whitespace-nowrap">{{ formatDate(row.createdAt) }}</td>
              <td class="py-2 px-3 whitespace-nowrap font-mono">{{ formatBytes(row.sizeBytes) }}</td>
              <td class="py-2 px-3 text-ink-600 whitespace-pre-line">{{ row.notes || '—' }}</td>
              <td class="py-2 px-3 whitespace-nowrap text-right">
                <span class="btn-actions">
                <button v-if="isAdmin" type="button" class="btn-action-danger" title="Hapus" @click="remove(row)">
                  <TrashIcon class="w-4 h-4" />Hapus
                </button></span>
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>
  </div>
</template>
