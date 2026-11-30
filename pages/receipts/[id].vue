<script setup>
definePageMeta({ layout: false })

const route = useRoute()
const id = route.params.id
const { data: receipt, error } = await useFetch(`/api/receipts/${id}`)

useHead({ title: computed(() => (receipt.value ? `Kwitansi ${receipt.value.number}` : 'Kwitansi')) })
</script>

<template>
  <ReceiptViewer
    :receipt="receipt"
    :error="error"
    :pdf-url="`/api/receipts/${id}/pdf`"
    :share-url="`/api/receipts/${id}/share`"
    :back-to="receipt ? `/projects/${receipt.productId}` : '/projects'"
  />
</template>
