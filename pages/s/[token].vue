<script setup>
import { formatDocDate } from '~/utils/docModel.js'
import { systemQuoteDoc, systemInvoiceDoc, subscriptionInvoiceDoc, rateNoticeDoc } from '~/utils/systemDocs.js'

// Dokumen klien Proyek Sistem & Langganan: penawaran (hanya per modul), invoice termin/langganan,
// kwitansi, atau surat pemberitahuan perubahan tarif.
definePageMeta({ layout: 'print' })

const token = useRoute().params.token
const { data, error } = await useFetch(`/api/public/system/${token}`)
const { style, suffix } = useDocStyle()

const payload = computed(() => data.value?.payload)
const isReceipt = computed(() => ['receipt', 'sub_receipt'].includes(data.value?.kind))
const doc = computed(() => {
  const kind = data.value?.kind
  if (!kind || isReceipt.value) return null
  if (kind === 'quote') return systemQuoteDoc(payload.value)
  if (kind === 'sub_invoice') return subscriptionInvoiceDoc(payload.value)
  if (kind === 'notice') return rateNoticeDoc(payload.value)
  return systemInvoiceDoc(payload.value)
})
const word = computed(() => ({ quote: 'Penawaran', notice: 'Pemberitahuan', receipt: 'Kwitansi', sub_receipt: 'Kwitansi' })[data.value?.kind] || 'Invoice')
const number = computed(() => doc.value?.number || payload.value?.number || '')
useHead({ title: () => (data.value ? `${word.value} ${number.value}` : 'Tautan tidak berlaku') })

const percent = (p) => String(Math.round(Number(p) * 100) / 100).replace('.', ',')
const cycle = computed(() => (payload.value?.recurringCycle === 'yearly' ? 'tahun' : 'bulan'))
const terms = computed(() => String(payload.value?.termsText || '').split('\n').map((s) => s.trim()).filter(Boolean))
</script>

<template>
  <PublicReceipt v-if="isReceipt" :receipt="payload" :pdf-url="`/api/public/system/${token}/pdf`" />
  <PublicDocShell
    v-else
    :failed="Boolean(error)"
    :business="payload?.business"
    :subtitle="data ? `${word} untuk ${payload.customerName}` : ''"
    :message="data ? `Halo, saya mau bertanya tentang ${word.toLowerCase()} ${number}.` : ''"
    :pdf-url="`/api/public/system/${token}/pdf${suffix}`"
    :pdf-name="`${number || 'dokumen'}.pdf`"
    :note="data?.kind === 'quote' && payload.validUntil ? `Penawaran berlaku sampai ${formatDocDate(payload.validUntil)}` : ''"
  >
    <div v-if="data?.kind === 'quote' && style !== 'resmi'" class="mx-auto max-w-[45rem] space-y-3 sm:space-y-5 print:max-w-none">
      <section class="panel p-5 sm:p-8">
        <h1 class="text-2xl sm:text-3xl font-semibold tracking-[-0.02em]">{{ payload.projectName }}</h1>
        <p class="mt-1 text-sm text-ink-600">Untuk {{ payload.customerName }}, <template v-if="payload.version > 1">versi {{ payload.version }}, </template>{{ formatDocDate(payload.date) }}</p>
      </section>
      <section class="panel p-5 sm:p-6">
        <h2 class="panel-title">Yang dibuat</h2>
        <ul class="mt-1 divide-y divide-ink-200">
          <li v-for="(row, i) in doc.rows" :key="i" class="flex items-center justify-between gap-4 py-3.5 text-sm">
            <span class="min-w-0"><span class="block font-semibold">{{ row.name }}</span><span v-if="row.note" class="block whitespace-pre-line text-xs text-ink-500">{{ row.note }}</span></span>
            <span class="shrink-0 font-medium">Rp {{ row.amount }}</span>
          </li>
        </ul>
      </section>
      <section class="panel-dark p-5 sm:p-6">
        <h2 class="panel-title !text-white">Total {{ formatIDR(payload.total) }}</h2>
        <dl class="mt-3 space-y-2.5 text-sm">
          <div v-if="payload.discount" class="flex justify-between gap-3"><dt class="text-[#a3afb9]">Sudah dipotong diskon</dt><dd class="font-semibold">{{ formatIDR(payload.discount) }}</dd></div>
          <div v-for="(t, i) in payload.terms" :key="i" class="flex justify-between gap-3"><dt class="min-w-0 text-[#a3afb9]">{{ t.label }} {{ percent(t.percent) }}%<span v-if="t.trigger" class="block text-xs">{{ t.trigger }}</span></dt><dd class="shrink-0 font-semibold">{{ formatIDR(t.amount) }}</dd></div>
        </dl>
      </section>
      <section v-if="payload.recurringItems?.length" class="panel p-5 sm:p-6">
        <h2 class="panel-title">Setelah serah terima</h2>
        <dl class="mt-3 space-y-2.5 text-sm"><div v-for="(r, i) in payload.recurringItems" :key="i" class="flex justify-between gap-3"><dt class="text-ink-500">{{ r.name }} per {{ cycle }}</dt><dd class="shrink-0 font-semibold">{{ formatIDR(r.amount) }}</dd></div></dl>
      </section>
      <section v-if="terms.length" class="panel p-5 sm:p-6">
        <h2 class="panel-title">Ketentuan</h2>
        <ul class="mt-2 list-disc space-y-1 pl-5 text-sm text-ink-600"><li v-for="(t, i) in terms" :key="i">{{ t }}</li></ul>
      </section>
    </div>
    <FitSheet v-else-if="doc" center><DocSheet :doc="doc" :mode="style" /></FitSheet>
  </PublicDocShell>
</template>
