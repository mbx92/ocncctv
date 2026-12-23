<script setup>
definePageMeta({ layout: 'print' })

const token = useRoute().params.token
const { data: receipt, error } = await useFetch(`/api/public/receipts/${token}`)
useHead({ title: () => (receipt.value ? `Kwitansi ${receipt.value.number}` : 'Tautan tidak berlaku') })
</script>

<template>
  <PublicReceipt :receipt="receipt" :failed="Boolean(error)" :pdf-url="`/api/public/receipts/${token}/pdf`" />
</template>
