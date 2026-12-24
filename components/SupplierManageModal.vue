<script setup>
defineProps({ nested: { type: Boolean, default: false } })
const emit = defineEmits(['close', 'created', 'changed', 'removed'])
</script>

<template>
  <NameListModal title="Kelola supplier" noun="supplier" endpoint="/api/suppliers" placeholder="Nama toko" with-notes delete-note="Pembelian dan produk lama tetap tersimpan." :nested="nested" @close="emit('close')" @created="emit('created', $event)" @changed="emit('changed')" @removed="emit('removed', $event)" />
</template>
