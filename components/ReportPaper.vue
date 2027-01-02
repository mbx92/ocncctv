<script setup>
// Lembar laporan dengan kepala di tengah: logo, judul, lalu tanggalnya.
defineProps({ title: { type: String, required: true }, subtitle: { type: String, default: '' } })
</script>

<template>
  <section class="panel min-w-0 overflow-hidden">
    <header class="border-b border-ink-200 px-4 pb-5 pt-5 text-center">
      <OcnMark class="mx-auto h-9 w-9 sm:h-11 sm:w-11" />
      <h2 class="mt-2.5 text-lg font-semibold leading-6 tracking-[-0.01em] sm:text-xl">{{ title }}</h2>
      <p class="mt-1 text-sm text-ink-500">{{ subtitle }}</p>
    </header>
    <div class="px-4 py-4 sm:p-6"><slot /></div>
  </section>
</template>
