<script setup>
import {
  ArchiveBoxIcon,
  ArrowDownTrayIcon,
  CheckIcon,
  DocumentTextIcon,
  FolderIcon,
  PaperAirplaneIcon,
  PencilSquareIcon,
  PlusIcon,
  TrashIcon,
  XMarkIcon
} from '@heroicons/vue/24/outline'
import { leftoverNote } from '~/utils/rabStock.js'
import { rabStatusLabel, rabStatusBadge } from '~/utils/rab.js'
import { jobTypeLabel, jobTypeClass } from '~/utils/jobType.js'

const route = useRoute()

const {
  order,
  files,
  canEdit,
  marginPercent,
  priceRounding,
  editing,
  form,
  saving,
  errorMsg,
  startEdit,
  saveEdit,
  lineDraft,
  lotKind,
  customLotSale,
  lotSale,
  setLotKind,
  savingLines,
  linesDirty,
  totals,
  lineError,
  saveLines,
  acting,
  markSent,
  markDeal,
  markLost,
  fileInput,
  uploading,
  uploadError,
  uploadFiles,
  deleteFile,
  isModel,
  isImage,
  formatSize
} = useRabDetail(route.params.id)
const { stock, stockSummary, stockFailed, recheckStock } = useRabStock(() => Number(route.params.id), lineDraft, canEdit)
const stockIndex = ref(-1)
const stockRow = computed(() => stock.value?.[stockIndex.value] || null)

const projectId = computed(() => order.value?.projectId || order.value?.project?.id || null)
const priceRows = computed(() => [
  { label: 'Modal', value: totals.value.cost },
  { label: `Laba, margin ${totals.value.margin}%`, value: totals.value.profit, bad: totals.value.profit < 0 },
  { label: 'Barang', value: totals.value.goods, detail: true },
  { label: 'Jasa', value: totals.value.service, detail: true },
  { label: 'Perlengkapan', value: totals.value.lot, detail: true }
])
const costShare = computed(() => (totals.value.sale ? (totals.value.cost / totals.value.sale) * 100 : 0))
</script>

<template>
  <div v-if="order" class="space-y-3 md:space-y-4">
    <div>
      <NuxtLink to="/rab" class="link-action">‹ RAB</NuxtLink>
      <div class="mt-0.5 flex items-start justify-between gap-3">
        <div class="min-w-0">
          <h1 class="page-title break-words">{{ order.title }}</h1>
        </div>
        <div v-if="canEdit" class="flex shrink-0 gap-2">
          <button type="button" class="btn-secondary !px-2.5 sm:!px-3.5" aria-label="Ubah data" @click="startEdit"><PencilSquareIcon /><span class="hidden sm:inline">Ubah data</span></button>
          <button type="button" class="btn-primary hidden lg:inline-flex" :disabled="savingLines" @click="saveLines"><CheckIcon />{{ savingLines ? 'Menyimpan…' : 'Simpan baris' }}</button>
        </div>
      </div>
      <div class="mt-1 flex flex-wrap items-center gap-2 text-sm text-ink-500">
        <span>{{ order.customerName }}, {{ formatDate(order.date) }}</span>
        <span class="badge" :class="rabStatusBadge[order.status]">{{ rabStatusLabel[order.status] }}</span>
        <span v-if="order.jobType" class="badge" :class="jobTypeClass(order.jobType)">{{ jobTypeLabel[order.jobType] }}</span>
      </div>
      <p v-if="order.notes" class="mt-2 max-w-2xl text-sm text-ink-600 break-words">{{ order.notes }}</p>
    </div>

    <div class="grid grid-cols-1 gap-3 md:gap-4 lg:grid-cols-[minmax(0,1fr)_20rem] items-start">
      <aside class="panel-dark p-5 lg:order-last lg:sticky lg:top-sticky-safe">
        <p class="text-sm text-ink-300">Harga ke pelanggan</p>
        <p class="mt-0.5 text-[1.75rem] leading-9 font-semibold tracking-[-0.02em]">{{ formatIDR(totals.sale) }}</p>
        <div class="my-4 grid place-items-center">
          <DualRing :outer="costShare" :inner="totals.margin" :label="`Modal ${Math.round(costShare)}%, margin ${totals.margin}%`">
            <span class="block text-2xl font-semibold tracking-[-0.02em]" :class="totals.margin < 0 ? 'text-red-300' : ''">{{ totals.margin }}%</span>
            <span class="block text-xs text-ink-300">margin</span>
          </DualRing>
        </div>
        <dl class="space-y-2.5 text-sm">
          <div v-for="(r, i) in priceRows" :key="r.label" class="flex justify-between gap-3" :class="[r.detail ? 'hidden lg:flex' : '', i === 2 ? 'border-t border-ink-700 pt-2.5' : '']">
            <dt class="text-ink-300">{{ r.label }}</dt>
            <dd class="font-semibold" :class="r.bad ? 'text-red-300' : ''">{{ formatIDR(r.value) }}</dd>
          </div>
        </dl>
        <div v-if="stockSummary" class="mt-4 space-y-2.5 rounded-panel bg-ink-800 p-3.5 text-sm">
          <p class="font-semibold">Kalau deal</p>
          <dl class="space-y-2.5">
            <div class="flex justify-between gap-3"><dt class="text-ink-300">Dari stok</dt><dd class="font-semibold">{{ formatIDR(stockSummary.stockValue) }}</dd></div>
            <div class="flex justify-between gap-3"><dt class="text-ink-300">Perlu belanja</dt><dd class="font-semibold">{{ formatIDR(stockSummary.buyValue) }}</dd></div>
          </dl>
          <p v-if="leftoverNote(stock)" class="text-xs leading-4 text-ink-300">{{ leftoverNote(stock) }}</p>
        </div>
        <div class="mt-5 grid gap-2">
          <NuxtLink v-if="projectId" :to="`/projects/${projectId}`" class="btn-primary"><FolderIcon />Buka proyek</NuxtLink>
          <button v-if="canEdit" type="button" class="btn-primary" :disabled="!!acting || savingLines" @click="markDeal"><CheckIcon />{{ acting === 'deal' ? 'Membuat proyek…' : 'Deal, buat proyek' }}</button>
          <button v-if="canEdit && order.status !== 'sent'" type="button" class="btn-night" :disabled="!!acting || savingLines" @click="markSent"><PaperAirplaneIcon />{{ acting === 'sent' ? 'Menandai…' : 'Tandai dikirim' }}</button>
          <NuxtLink :to="`/rab/${order.id}/quote`" class="btn-night"><DocumentTextIcon />Lihat versi pelanggan</NuxtLink>
          <button v-if="canEdit" type="button" class="btn-night" :disabled="!!acting || savingLines" @click="markLost"><XMarkIcon />{{ acting === 'lost' ? 'Menandai…' : 'Tandai tidak deal' }}</button>
        </div>
      </aside>

      <div class="min-w-0 space-y-3 md:space-y-4">
        <section class="panel overflow-hidden">
          <div class="flex items-center justify-between gap-3 px-4 pt-4 md:hidden">
            <h2 class="panel-title">Isi RAB</h2>
            <span class="text-sm text-ink-500">{{ lineDraft.length }} baris</span>
          </div>
          <div v-if="stockSummary?.fromStock" class="flex items-center gap-3 border-b border-ink-200 bg-green-50 px-4 py-3.5 text-sm md:px-6 max-md:mt-3">
            <ArchiveBoxIcon class="h-5 w-5 shrink-0 text-green-700" />
            <p class="text-ink-700"><span class="font-semibold text-ink-900">{{ stockSummary.fromStock }} barang bisa memakai stok.</span> {{ stockSummary.buyValue ? `Yang perlu dibeli tinggal ${formatIDR(stockSummary.buyValue)}.` : 'Tidak ada yang perlu dibeli.' }}</p>
          </div>
          <p v-if="stockFailed" class="px-4 pt-3 text-sm text-amber-700 md:px-6" role="status">Stok belum bisa dicek. <button type="button" class="link-action" @click="recheckStock">Coba lagi</button></p>
          <RabLinesEditor v-model="lineDraft" :disabled="!canEdit" :margin-percent="marginPercent" :price-rounding="priceRounding" :show-totals="false" :stock="stock" @open-stock="stockIndex = $event" />
          <div class="border-t border-ink-200 p-4 md:px-6">
            <RabConsumableLot
              :lot-kind="lotKind"
              :custom-lot-sale="customLotSale"
              :lot-sale="lotSale"
              :can-edit="canEdit"
              @set-lot-kind="setLotKind"
              @update:custom-lot-sale="customLotSale = $event"
            />
          </div>
          <div v-if="canEdit" class="px-4 pb-4 md:px-6 empty:hidden">
            <p v-if="lineError" class="mb-2 text-sm text-red-600">{{ lineError }}</p>
            <p v-if="linesDirty" class="text-sm text-amber-700" role="status">Ada perubahan yang belum disimpan.</p>
            <button type="button" class="btn-primary mt-2 w-full lg:hidden" :disabled="savingLines" @click="saveLines"><CheckIcon />{{ savingLines ? 'Menyimpan…' : 'Simpan baris' }}</button>
          </div>
        </section>

        <section class="panel p-4 md:p-6">
          <div class="flex items-center justify-between gap-3">
            <div>
              <h2 class="panel-title">File</h2>
              <p class="text-xs text-ink-500">Gambar, PDF, atau ZIP. Maks 100 MB per file.</p>
            </div>
            <label v-if="canEdit" class="btn-secondary shrink-0 whitespace-nowrap cursor-pointer focus-within:ring-2 focus-within:ring-accent-200">
              <PlusIcon />{{ uploading ? 'Mengunggah…' : 'Pilih file' }}
              <input ref="fileInput" type="file" multiple class="sr-only" :disabled="uploading" @change="uploadFiles" />
            </label>
          </div>
          <p v-if="uploadError" class="mt-2 text-sm text-red-600 whitespace-pre-line">{{ uploadError }}</p>
          <ul v-if="files.length" class="mt-4 grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-3 gap-3">
            <li v-for="f in files" :key="f.id" class="rounded-panel border border-ink-200 p-3 min-w-0">
              <div class="grid h-36 place-items-center overflow-hidden rounded-lg bg-ink-50">
                <img v-if="isImage(f.filename)" :src="`/api/custom-order-files/${f.id}`" alt="" class="h-full w-full object-contain" />
                <ClientOnly v-else-if="isModel(f.filename)">
                  <ModelViewer :src="`/api/custom-order-files/${f.id}`" :filename="f.filename" compact class="h-full w-full" />
                </ClientOnly>
                <DocumentTextIcon v-else class="w-8 h-8 text-ink-400" />
              </div>
              <div class="mt-2 flex items-start gap-1">
                <div class="min-w-0 flex-1">
                  <p class="truncate text-sm font-semibold" :title="f.filename">{{ f.filename }}</p>
                  <p class="text-xs text-ink-500">{{ formatSize(f.sizeBytes) }}</p>
                </div>
                <a :href="`/api/custom-order-files/${f.id}?download=1`" class="btn-action !px-2" :aria-label="`Unduh ${f.filename}`" title="Unduh"><ArrowDownTrayIcon /></a>
                <button v-if="canEdit" type="button" class="btn-action-danger !px-2" :aria-label="`Hapus ${f.filename}`" title="Hapus" @click="deleteFile(f)"><TrashIcon /></button>
              </div>
            </li>
          </ul>
          <p v-else class="py-6 text-center text-sm text-ink-500">Belum ada file.</p>
        </section>
      </div>
    </div>

    <RabStockModal v-if="stockRow" :line="lineDraft[stockIndex]" :stock="stockRow" @close="stockIndex = -1" @linked="recheckStock" />

    <AppModal v-if="editing" title="Ubah data RAB" @close="editing = false">
      <form class="space-y-3" @submit.prevent="saveEdit">
        <div class="date-field"><label class="label">Tanggal</label><DateInput v-model="form.date" required /></div>
        <div><span class="label">Pelanggan</span><CustomerPicker v-model:name="form.customerName" v-model:id="form.customerId" required /></div>
        <div><label class="label">Judul pekerjaan</label><input v-model="form.title" class="input" required /></div>
        <JobTypePicker v-model="form.jobType" />
        <div><label class="label">Catatan</label><input v-model="form.notes" class="input" /></div>
        <p v-if="errorMsg" class="text-sm text-red-600">{{ errorMsg }}</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="editing = false">Batal</button>
          <button type="submit" class="btn-primary" :disabled="saving"><CheckIcon />{{ saving ? 'Menyimpan…' : 'Simpan' }}</button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
