<script setup>
import { DocumentArrowDownIcon } from '@heroicons/vue/24/outline'
import { quoteDoc } from '~/utils/docModel.js'

const id = useRoute().params.id
const { data: quote, error } = await useFetch(`/api/custom-orders/${id}/quote`)
const { data: settings } = await useFetch('/api/settings')
const { style, suffix } = useDocStyle(() => settings.value?.docStyle)
const doc = computed(() => quote.value && quoteDoc(quote.value))
useHead({ title: () => (quote.value ? `Penawaran ${quote.value.quoteNumber}` : 'Penawaran') })
usePrintSheet()
const { busy, download } = useDownload()
const print = () => window.print()
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <div class="no-print flex items-start justify-between gap-3">
      <div class="min-w-0">
        <NuxtLink :to="`/rab/${id}`" class="link-action">‹ {{ quote?.title || 'RAB' }}</NuxtLink>
        <h1 class="page-title">Penawaran</h1>
        <p class="mt-0.5 text-sm text-ink-500">Persis seperti yang dilihat pelanggan</p>
      </div>
      <div v-if="quote" class="flex shrink-0 gap-2 pt-5">
        <button type="button" class="btn-secondary max-sm:!hidden" @click="print">Cetak</button>
        <button type="button" class="btn-primary" :disabled="busy" @click="download(`/api/custom-orders/${id}/quote/pdf${suffix}`, `${quote.quoteNumber}.pdf`)"><DocumentArrowDownIcon /><template v-if="busy">Mengunduh…</template><template v-else><span class="max-sm:hidden -mr-1">Unduh</span> PDF</template></button>
      </div>
    </div>
    <p v-if="error" class="panel px-4 py-10 text-center text-sm text-red-600">{{ error.data?.statusMessage || 'Penawaran tidak ditemukan' }}</p>
    <div v-if="quote" class="sheet-grid grid grid-cols-1 items-start gap-3 md:gap-4 lg:grid-cols-[minmax(0,1fr)_20rem] xl:grid-cols-[minmax(0,1fr)_22.5rem]">
      <FitSheet><DocSheet :doc="doc" :mode="style" /></FitSheet>
      <aside class="no-print space-y-3 md:space-y-4">
        <DocShareCard :endpoint="`/api/custom-orders/${id}/share`" :title="`Penawaran ${quote.quoteNumber}, ${quote.title}`" :business="quote.business?.name" :suffix="suffix" />
        <DocStyleCard v-model="style" />
        <button type="button" class="btn-secondary w-full sm:hidden" @click="print">Cetak</button>
      </aside>
    </div>
  </div>
</template>
