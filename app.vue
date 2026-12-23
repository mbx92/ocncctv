<script setup>
useHead({
  // Nilai bawaan. Layout dan halaman masuk menggantinya di HP (unhead menyatukan tag bernama sama).
  meta: [{ name: 'theme-color', content: '#edf0f2' }]
})
useTheme().start()

// Pastikan <link rel="manifest"> selalu ada di SSR HTML.
// Tanpa ini, install HP sering jadi shortcut browser (bukan standalone).
useHead({
  link: [{ rel: 'manifest', href: '/manifest.webmanifest' }]
})
</script>

<template>
  <NuxtPwaManifest />
  <NuxtLayout>
    <NuxtPage />
  </NuxtLayout>
  <ConfirmDialog />
  <ToastContainer />
  <ClientOnly>
    <PwaPrompt />
    <ConnectionBanner />
    <NotificationPrompt />
  </ClientOnly>
</template>
