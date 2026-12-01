<template>
  <div class="min-h-screen bg-white text-ink-900">
    <slot />
  </div>
</template>

<style>
@media print {
  @page {
    size: A4;
    /* Lembar dokumen (DocSheet) mengatur bantalannya sendiri supaya pita/kop bisa sampai tepi. */
    margin: 0;
  }
}
</style>

