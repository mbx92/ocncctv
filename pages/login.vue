<script setup>
definePageMeta({ layout: false })
useHead({
  meta: [{ name: 'theme-color', media: '(max-width: 767px)', content: '#171c20' }]
})

const form = ref({ username: '', password: '' })
const errorMsg = ref('')
const loading = ref(false)

async function submit() {
  errorMsg.value = ''
  loading.value = true
  try {
    const res = await $fetch('/api/auth/login', { method: 'POST', body: form.value })
    useState('authUser').value = res.user
    await navigateTo('/')
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal login'
  } finally {
    loading.value = false
  }
}
</script>

<template>
  <div class="app-login min-h-screen flex flex-col md:flex-row bg-white dark:bg-canvas md:bg-canvas">
    <div class="relative flex flex-col justify-between overflow-hidden bg-ink-900 text-white px-5 pb-8 pt-[calc(2.5rem+env(safe-area-inset-top,0px))] md:w-[55%] md:p-10 md:pt-[calc(2.5rem+env(safe-area-inset-top,0px))]">
      <OcnMark class="hidden md:block absolute -left-[12%] top-[6%] h-[110%] w-auto text-ink-800" />
      <div class="relative flex items-center gap-2.5 font-semibold"><OcnMark class="w-10 h-10 md:w-8 md:h-8" /><span class="hidden md:inline">OCN</span></div>
      <div class="relative mt-16 md:mt-0 max-w-md">
        <p class="text-xl leading-7 md:text-[2.5rem] md:leading-[3rem] font-semibold tracking-[-0.02em]">Jadwal teknisi, RAB, dan tagihan dalam satu tempat.</p>
        <p class="mt-1.5 text-sm text-[#a3afb9]">OCN, CCTV &amp; Networking</p>
      </div>
    </div>
    <div class="flex-1 grid place-items-start md:place-items-center px-5 py-8 pb-safe">
      <form class="w-full max-w-sm space-y-4 mx-auto" @submit.prevent="submit">
        <div>
          <h1 class="page-title">Masuk ke OCN</h1>
          <p class="text-sm text-ink-500">Pakai akun dari admin</p>
        </div>
        <div>
          <label for="login-username" class="label">Username</label>
          <input id="login-username" v-model="form.username" class="input" required autocomplete="username" autocapitalize="none" />
        </div>
        <div>
          <label for="login-password" class="label">Password</label>
          <input id="login-password" v-model="form.password" type="password" class="input" required autocomplete="current-password" />
        </div>
        <p v-if="errorMsg" class="rounded-panel bg-red-100 px-3 py-2 text-sm text-red-600" role="alert">{{ errorMsg }}</p>
        <button type="submit" class="btn-primary w-full" :disabled="loading">{{ loading ? 'Memeriksa…' : 'Masuk' }}</button>
      </form>
    </div>
  </div>
</template>
