<script setup>
import { invoiceDoc } from '~/utils/docModel.js'

definePageMeta({ layout: 'print' })

const token = useRoute().params.token
const { data: invoice, error } = await useFetch(`/api/public/invoices/${token}`)
const { style, suffix } = useDocStyle()
const doc = computed(() => invoice.value && invoiceDoc(invoice.value))
useHead({ title: () => (invoice.value ? `Invoice ${invoice.value.invoiceNumber}` : 'Tautan tidak berlaku') })
</script>

<template>
  <PublicDocShell
    :failed="Boolean(error)"
    :business="invoice?.business"
    :subtitle="invoice ? `Invoice untuk ${invoice.customerName}` : ''"
    :message="invoice ? `Halo, saya mau bertanya tentang invoice ${invoice.invoiceNumber}.` : ''"
    :pdf-url="`/api/public/invoices/${token}/pdf${suffix}`"
    :pdf-name="`${invoice?.invoiceNumber || 'invoice'}.pdf`"
  >
    <FitSheet center><DocSheet v-if="doc" :doc="doc" :mode="style" /></FitSheet>
  </PublicDocShell>
</template>
