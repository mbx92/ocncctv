<script setup>
defineProps({ nested: { type: Boolean, default: false } })
const emit = defineEmits(['close', 'created', 'changed', 'removed'])
</script>

<template>
  <NameListModal title="Kelola teknisi" noun="teknisi" endpoint="/api/technicians" placeholder="Nama teknisi" with-notes delete-note="Upah dan pengeluaran lama tetap tersimpan." :nested="nested" @close="emit('close')" @created="emit('created', $event)" @changed="emit('changed')" @removed="emit('removed', $event)" />
</template>
