<script setup>
definePageMeta({ layout: false })

const route = useRoute()
const token = route.params.token
const { data: receipt, error } = await useFetch(`/api/public/receipts/${token}`)

useHead({ title: computed(() => (receipt.value ? `Kwitansi ${receipt.value.number}` : 'Kwitansi')) })
</script>

<template>
  <ReceiptViewer :receipt="receipt" :error="error" :pdf-url="`/api/public/receipts/${token}/pdf`" />
</template>
