<script setup>
import { productStatusClass, productStatusLabel } from '~/utils/productStatus.js'
import { technicianPayStatus } from '~/utils/technicianPortal.js'
import { formatBytes } from '~/utils/coolifyMonitor.js'
import { shortDate } from '~/utils/dateText.js'

const id = useRoute().params.id
const { data, error, refresh } = await useFetch(`/api/me/projects/${id}`)
const project = computed(() => data.value?.project)
const pay = computed(() => technicianPayStatus(project.value))
const today = todayStr()
const info = computed(() => {
  const p = project.value
  return [
    ['Pelanggan', p.customerName],
    ['Rencana mulai', p.plannedStartDate && formatDate(p.plannedStartDate)],
    ['Mulai', p.startedAt && formatDate(p.startedAt)],
    ['Selesai', p.completedAt && formatDate(p.completedAt)],
    ['Teknisi', p.crew.join(', ')]
  ].filter(([, value]) => value)
})

const picker = ref(null)
const uploading = ref(false)
async function upload(e) {
  const files = [...e.target.files]
  e.target.value = ''
  if (!files.length) return
  uploading.value = true
  try {
    for (const file of files) {
      const body = new FormData()
      body.append('file', file)
      await $fetch(`/api/me/projects/${id}/files`, { method: 'POST', body })
    }
    useToast().success(files.length > 1 ? `${files.length} foto ditambahkan` : 'Foto ditambahkan')
  } catch (err) {
    useToast().error(err.data?.statusMessage || 'Foto gagal diunggah')
  } finally {
    uploading.value = false
    await refresh()
  }
}
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <div>
      <NuxtLink to="/projects" class="link-action">‹ Proyek saya</NuxtLink>
      <h1 class="page-title">{{ project?.name || 'Proyek' }}</h1>
      <p v-if="project" class="mt-1 flex flex-wrap items-center gap-2 text-sm text-ink-500">{{ project.customerName }}<span class="badge" :class="productStatusClass(project.status)">{{ productStatusLabel[project.status] }}</span></p>
    </div>
    <p v-if="error" class="panel p-5 text-sm text-red-600">{{ error.data?.statusMessage || 'Proyek tidak ditemukan atau bukan tugasmu.' }}</p>

    <div v-else-if="project" class="grid grid-cols-1 gap-3 md:gap-4 lg:grid-cols-[minmax(0,1fr)_20rem] items-start">
      <div class="space-y-3 md:space-y-4 min-w-0">
        <section class="panel p-5 md:p-6">
          <div class="flex items-baseline justify-between gap-3"><h2 class="panel-title">Lingkup pekerjaan</h2><span v-if="project.scope.length" class="text-sm text-ink-500">{{ project.scope.length }} item</span></div>
          <p v-if="project.description" class="mt-2 whitespace-pre-line text-sm text-ink-600">{{ project.description }}</p>
          <ul v-if="project.scope.length" class="mt-1 divide-y divide-ink-200">
            <li v-for="(line, i) in project.scope" :key="i" class="flex items-center justify-between gap-4 py-3 text-sm">
              <span class="min-w-0"><span class="block font-semibold">{{ line.name }}</span><span v-if="line.code || line.service" class="block text-xs text-ink-500">{{ line.service ? 'Jasa' : line.code }}</span></span>
              <span class="shrink-0 font-medium">{{ formatNumber(line.quantity) }} {{ line.unit }}</span>
            </li>
          </ul>
          <p v-else class="mt-3 text-sm text-ink-500">Belum ada rincian barang atau jasa di proyek ini.</p>
        </section>

        <section class="panel p-5 md:p-6">
          <div class="flex items-center justify-between gap-3">
            <h2 class="panel-title">Foto dan denah</h2>
            <button type="button" class="link-action" :disabled="uploading" @click="picker.click()">{{ uploading ? 'Mengunggah…' : 'Tambah foto' }}</button>
            <input ref="picker" type="file" accept="image/jpeg,image/png,image/webp" multiple class="hidden" @change="upload" />
          </div>
          <ul v-if="project.files.length" class="mt-1 divide-y divide-ink-200">
            <li v-for="f in project.files" :key="f.id" class="flex items-center justify-between gap-3 py-3">
              <span class="min-w-0"><span class="block truncate text-sm font-semibold">{{ f.filename }}</span><span class="block text-xs text-ink-500">{{ formatBytes(f.sizeBytes) }}, {{ shortDate(f.createdAt, today) }}</span></span>
              <a :href="`/api/me/projects/${id}/files/${f.id}`" target="_blank" rel="noopener" class="btn-secondary shrink-0" :aria-label="`Buka ${f.filename}`">Buka</a>
            </li>
          </ul>
          <p v-else class="mt-3 text-sm text-ink-500">Belum ada foto atau denah.</p>
        </section>
      </div>

      <div class="space-y-3 md:space-y-4">
        <section class="panel-dark p-5">
          <h2 class="panel-title !text-white">Upah saya</h2>
          <dl class="mt-3 space-y-2.5 text-sm">
            <div class="flex justify-between gap-3"><dt class="text-[#a3afb9]">Bagian saya</dt><dd class="font-semibold">{{ formatIDR(project.wageAmount) }}</dd></div>
            <div v-if="project.paidAmount && project.unpaidAmount" class="flex justify-between gap-3"><dt class="text-[#a3afb9]">Sisa</dt><dd class="font-semibold">{{ formatIDR(project.unpaidAmount) }}</dd></div>
            <div class="flex items-center justify-between gap-3"><dt class="text-[#a3afb9]">Status</dt><dd><span class="badge" :class="pay.class">{{ pay.label }}</span></dd></div>
            <div v-if="project.lastPaidAt" class="flex justify-between gap-3"><dt class="text-[#a3afb9]">Dibayar</dt><dd class="font-semibold">{{ formatDate(project.lastPaidAt) }}</dd></div>
          </dl>
        </section>
        <section class="panel p-5">
          <h2 class="panel-title">Info</h2>
          <dl class="mt-3 space-y-2.5 text-sm"><div v-for="[label, value] in info" :key="label" class="flex justify-between gap-4"><dt class="shrink-0 text-ink-500">{{ label }}</dt><dd class="text-right font-semibold">{{ value }}</dd></div></dl>
        </section>
      </div>
    </div>
  </div>
</template>
