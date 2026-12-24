<script setup>
defineProps({ nested: { type: Boolean, default: false } })
const emit = defineEmits(['close', 'created', 'changed', 'removed'])
</script>

<template>
  <NameListModal title="Kelola kategori" noun="kategori" endpoint="/api/expense-categories" placeholder="Iklan, ongkir, sewa" :nested="nested" @close="emit('close')" @created="emit('created', $event)" @changed="emit('changed')" @removed="emit('removed', $event)" />
</template>
