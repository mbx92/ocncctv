<script setup>
import { quoteDoc } from '~/utils/docModel.js'

definePageMeta({ layout: 'print' })

const token = useRoute().params.token
const { data: quote, error } = await useFetch(`/api/public/quotes/${token}`)
const { style, suffix } = useDocStyle()
const doc = computed(() => quote.value && quoteDoc(quote.value))
useHead({ title: () => (quote.value ? `Penawaran ${quote.value.quoteNumber}` : 'Tautan tidak berlaku') })
</script>

<template>
  <PublicDocShell
    :failed="Boolean(error)"
    :business="quote?.business"
    :subtitle="quote ? `Penawaran untuk ${quote.customerName}` : ''"
    :message="quote ? `Halo, saya mau bertanya tentang penawaran ${quote.quoteNumber}, ${quote.title}.` : ''"
    :pdf-url="`/api/public/quotes/${token}/pdf${suffix}`"
    :pdf-name="`${quote?.quoteNumber || 'penawaran'}.pdf`"
    :note="quote?.expiresAt ? `Tautan berlaku sampai ${formatDate(quote.expiresAt)}` : ''"
  >
    <FitSheet center><DocSheet v-if="doc" :doc="doc" :mode="style" /></FitSheet>
  </PublicDocShell>
</template>
