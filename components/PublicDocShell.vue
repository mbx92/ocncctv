<script setup>
import { DocumentArrowDownIcon, DocumentTextIcon } from '@heroicons/vue/24/outline'
import { whatsappUrl } from '~/utils/whatsapp.js'

// Bingkai halaman yang dibuka pelanggan: penawaran, invoice, kwitansi, paket, dokumen sistem.
const props = defineProps({
  // Tautan tidak berlaku atau dokumennya hilang
  failed: { type: Boolean, default: false },
  business: { type: Object, default: null },
  subtitle: { type: String, default: '' },
  // Isi pesan WhatsApp
  message: { type: String, default: '' },
  waLabel: { type: String, default: 'Tanya lewat WhatsApp' },
  waPrimary: { type: Boolean, default: false },
  pdfUrl: { type: String, default: '' },
  pdfName: { type: String, default: 'dokumen.pdf' },
  note: { type: String, default: '' }
})
const { data: fallback } = await useFetch('/api/public/business', { key: 'public-business', immediate: props.failed })
const biz = computed(() => props.business || fallback.value || { name: 'OCN' })
const { busy, download } = useDownload()
const wa = computed(() => whatsappUrl(biz.value.phone, props.failed ? 'Halo, tautan dokumen saya sudah tidak berlaku. Boleh minta yang baru?' : props.message))
</script>

<template>
  <div class="flex min-h-[100dvh] flex-col bg-ink-100 text-ink-900 print:block print:bg-white">
    <header class="no-print sticky top-0 z-20 flex items-center gap-3 bg-white px-4 py-3 pt-[max(0.75rem,env(safe-area-inset-top))] print:hidden sm:px-8 sm:py-4">
      <OcnMark class="h-7 w-7 shrink-0" />
      <div class="min-w-0 flex-1">
        <p class="truncate text-sm font-semibold">{{ biz.name }}</p>
        <p v-if="subtitle || failed" class="truncate text-xs text-ink-500">{{ failed ? 'CCTV & Networking' : subtitle }}</p>
      </div>
      <div class="hidden shrink-0 gap-2 sm:flex">
        <a :href="wa" target="_blank" rel="noopener" :class="failed || waPrimary ? 'btn-primary order-2' : 'btn-secondary'">{{ failed ? 'Minta tautan baru lewat WhatsApp' : waLabel }}</a>
        <button v-if="pdfUrl && !failed" type="button" :class="waPrimary ? 'btn-secondary' : 'btn-primary'" :disabled="busy" @click="download(pdfUrl, pdfName)"><DocumentArrowDownIcon />{{ busy ? 'Mengunduh…' : 'Unduh PDF' }}</button>
      </div>
    </header>

    <main v-if="failed" class="grid flex-1 place-items-center px-6 pb-24 text-center">
      <div class="max-w-md">
        <DocumentTextIcon class="mx-auto h-11 w-11 stroke-1 text-ink-500" />
        <h1 class="mt-4 text-2xl font-semibold tracking-[-0.02em]">Tautan ini sudah tidak berlaku</h1>
        <p class="mt-2 text-sm text-ink-600">Masa berlakunya habis atau dokumennya sudah diganti. Hubungi {{ biz.name }} untuk tautan terbaru.</p>
      </div>
    </main>
    <main v-else class="flex-1 px-3 py-4 pb-28 sm:px-6 sm:py-8 print:p-0">
      <slot />
      <p v-if="note" class="no-print mt-5 text-center text-sm text-ink-500 print:hidden">{{ note }}</p>
    </main>

    <div class="no-print fixed inset-x-0 bottom-0 z-20 grid gap-2 bg-white px-4 pt-3 pb-[max(0.75rem,env(safe-area-inset-bottom))] print:hidden sm:hidden" :class="pdfUrl && !failed ? 'grid-cols-2' : 'grid-cols-1'">
      <a :href="wa" target="_blank" rel="noopener" :class="failed || waPrimary ? 'btn-primary order-2' : 'btn-secondary'">{{ failed ? 'Minta tautan baru' : waPrimary ? 'Pesan' : 'WhatsApp' }}</a>
      <button v-if="pdfUrl && !failed" type="button" :class="waPrimary ? 'btn-secondary' : 'btn-primary'" :disabled="busy" @click="download(pdfUrl, pdfName)"><DocumentArrowDownIcon />{{ busy ? 'Mengunduh…' : 'Unduh PDF' }}</button>
    </div>
  </div>
</template>
