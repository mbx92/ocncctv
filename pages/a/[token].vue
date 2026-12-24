<script setup>
import { DocumentArrowDownIcon, DocumentDuplicateIcon, LockClosedIcon } from '@heroicons/vue/24/outline'
import { accessIcon } from '~/utils/accessIcon.js'
import { accessPlace } from '~/utils/deviceAccess.js'
import { whatsappUrl } from '~/utils/whatsapp.js'

definePageMeta({ layout: 'print' })
const token = useRoute().params.token
const api = `/api/public/access/${token}`
// Di server cookie kode ikut diteruskan supaya halaman yang dimuat ulang langsung ke langkahnya.
const { data: info, error, refresh } = await useFetch(api, { headers: useRequestHeaders(['cookie']) })
useHead({ title: () => (info.value ? 'Akses perangkat' : 'Tautan tidak berlaku'), meta: [{ name: 'robots', content: 'noindex' }, { name: 'referrer', content: 'no-referrer' }] })
const step = computed(() => info.value?.step)
const { busy: downloading, download } = useDownload()

const code = ref('')
const input = ref(null)
const busy = ref(false)
const codeError = ref('')
const signError = ref('')
function typeCode(e) {
  code.value = e.target.value.replace(/\D/g, '').slice(0, 6)
  e.target.value = code.value
  codeError.value = ''
}
async function verify() {
  if (code.value.length < 6) { codeError.value = 'Isi 6 angka kodenya.'; input.value?.focus(); return }
  busy.value = true
  try {
    await $fetch(`${api}/verify`, { method: 'POST', body: { code: code.value } })
    await refresh()
    window.scrollTo(0, 0)
  } catch (e) {
    if (e.statusCode === 423 || e.statusCode === 404) await refresh()
    else codeError.value = e.data?.statusMessage || 'Belum bisa diperiksa. Coba lagi.'
    code.value = ''
    await nextTick()
    input.value?.focus()
  } finally { busy.value = false }
}
async function sign(signer) {
  busy.value = true
  signError.value = ''
  try {
    await $fetch(`${api}/accept`, { method: 'POST', body: signer })
    await refresh()
    window.scrollTo(0, 0)
  } catch (e) {
    if (e.statusCode === 401 || e.statusCode === 404) await refresh()
    else signError.value = e.data?.statusMessage || 'Belum tersimpan. Coba lagi.'
  } finally { busy.value = false }
}
const longDate = (v, time = false) => {
  const d = new Date(v)
  return new Intl.DateTimeFormat('id-ID', { day: 'numeric', month: 'long', year: 'numeric', ...(time ? { hour: '2-digit', minute: '2-digit' } : {}) }).format(d).replace(' pukul', ',')
}
const newLinkUrl = computed(() => whatsappUrl(info.value?.business?.phone, `Halo, tautan akses untuk ${info.value?.projectName} terkunci. Boleh minta tautan dan kode baru?`))
</script>

<template>
  <PublicDocShell :failed="Boolean(error)" :business="info?.business" :subtitle="info ? `Akses untuk ${info.customerName || info.projectName}` : ''" :message="info ? `Halo, saya mau bertanya tentang akses perangkat ${info.projectName}.` : ''">
    <div v-if="info" class="mx-auto max-w-xl">
      <form v-if="step === 'code'" class="space-y-4" novalidate @submit.prevent="verify">
        <div><h1 class="page-title">Akses perangkat Anda</h1><p class="mt-0.5 text-sm text-ink-600">{{ info.projectName }}, untuk {{ info.recipientName }}</p></div>
        <div class="panel p-4 sm:p-6">
          <label class="label" for="kode">Kode 6 angka</label>
          <div class="relative">
            <input id="kode" ref="input" :value="code" class="peer absolute inset-0 z-10 h-full w-full cursor-text opacity-0" inputmode="numeric" autocomplete="one-time-code" maxlength="7" :aria-invalid="Boolean(codeError)" aria-describedby="kode-info" @input="typeCode" />
            <div class="group grid grid-cols-6 gap-2" aria-hidden="true">
              <span v-for="n in 6" :key="n" class="code-box" :class="[codeError ? '!border-red-500' : '', n - 1 === Math.min(code.length, 5) ? 'code-box--next' : '']">{{ code[n - 1] }}</span>
            </div>
          </div>
          <p id="kode-info" class="mt-3 text-sm" :class="codeError ? 'text-red-600' : 'text-ink-600'" role="status">{{ codeError || `${info.business.name} mengirim kodenya di pesan terpisah.` }}</p>
        </div>
        <button type="submit" class="btn-primary w-full" :disabled="busy">{{ busy ? 'Memeriksa…' : 'Lanjut' }}</button>
      </form>

      <div v-else-if="step === 'locked'" class="grid min-h-[50vh] place-items-center text-center">
        <div><LockClosedIcon class="mx-auto h-11 w-11 stroke-1 text-ink-500" /><h1 class="mt-4 text-2xl font-semibold tracking-[-0.02em]">Tautan ini terkunci</h1><p class="mt-2 text-sm text-ink-600">Kodenya salah 5 kali. Hubungi {{ info.business.name }} untuk mendapat tautan dan kode baru.</p><a :href="newLinkUrl" target="_blank" rel="noopener" class="btn-primary mt-5">Minta tautan baru lewat WhatsApp</a></div>
      </div>

      <div v-else-if="step === 'sign'" class="space-y-4">
        <div><h1 class="page-title">Periksa dan tanda tangani</h1><p class="mt-0.5 text-sm text-ink-600">Password tampil setelah Anda menandatangani.</p></div>
        <HandoverSign :items="info.items" :statements="info.statements" :name="info.recipientName" :saving="busy" :error="signError" @sign="sign" />
      </div>

      <div v-else-if="step === 'done'" class="space-y-4">
        <div><span class="badge bg-green-100 text-green-700">Diterima {{ longDate(info.signedAt, true) }}</span><h1 class="page-title mt-2">Simpan akses ini sekarang</h1><p class="mt-0.5 text-sm text-ink-600">Tautan ini tertutup pada {{ longDate(info.expiresAt, !info.keepCopy) }}.</p></div>
        <ul class="panel divide-y divide-ink-200 px-4 py-1 sm:px-5">
          <li v-for="i in info.items" :key="i.accessId" class="flex items-start gap-3 py-4">
            <component :is="accessIcon(i.kind)" class="mt-0.5 h-5 w-5 shrink-0 text-ink-600" />
            <div class="min-w-0 flex-1"><p class="text-sm font-semibold break-words">{{ i.name }}</p><p class="text-xs text-ink-500 break-words">{{ accessPlace(i) }}</p><p v-if="i.password" class="mt-1 break-all font-semibold">{{ i.password }}</p><p v-else class="mt-1 text-sm text-ink-600">{{ i.stale ? 'Akses ini sudah diubah. Minta tautan baru.' : 'Tanpa password' }}</p></div>
            <button v-if="i.password" type="button" class="btn-secondary shrink-0" :aria-label="`Salin password ${i.name}`" @click="copyText(i.password, 'Password disalin')"><DocumentDuplicateIcon />Salin</button>
          </li>
        </ul>
        <p class="text-sm text-ink-500">{{ info.keepCopy ? `Butuh lagi nanti? Hubungi ${info.business.name} lewat WhatsApp. Setiap permintaan ulang tercatat.` : `${info.business.name} tidak menyimpan password ini, jadi tidak bisa mengirimnya ulang.` }}</p>
        <button type="button" class="btn-primary w-full" :disabled="downloading" @click="download(`${api}/pdf`, `Akses-${info.projectName}.pdf`)"><DocumentArrowDownIcon />{{ downloading ? 'Mengunduh…' : 'Unduh PDF berisi password' }}</button>
      </div>
    </div>
  </PublicDocShell>
</template>

<style scoped>
.code-box {
  @apply grid h-14 place-items-center rounded-panel border border-ink-200 bg-white text-lg font-semibold;
}
.peer:focus + div .code-box--next {
  @apply border-2 border-accent-500;
}
</style>
