<script setup>
import { ArrowPathIcon, CheckIcon, ClipboardDocumentIcon } from '@heroicons/vue/24/outline'
import { BLOCK_MODES, waNumber } from '~/utils/serviceBlock.js'
import { suspendedSnippet } from '~/utils/suspendedSnippet.js'

// Pengaturan, Integrasi: blokir otomatis aplikasi klien lewat Coolify (khusus admin).
const props = defineProps({ settings: { type: Object, default: () => ({}) } })
const { data: saved } = await useFetch('/api/coolify/settings')

const toForm = (s) => ({
  baseUrl: s?.baseUrl || '', token: '', warnDays: s?.warnDays ?? 3, suspendDays: s?.suspendDays ?? 7,
  mode: s?.mode || 'traefik', publicUrl: s?.publicUrl || '', autoResume: s?.autoResume ?? true, dryRun: s?.dryRun ?? true
})
const form = ref(toForm(saved.value))
// Bawaan: alamat yang sedang dipakai admin membuka OCN.
onMounted(() => { if (!form.value.publicUrl) form.value.publicUrl = window.location.origin })
const localUrl = computed(() => /^https?:\/\/(localhost|127\.|10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)/.test(form.value.publicUrl))
const plainHttp = computed(() => /^http:\/\//i.test(form.value.publicUrl.trim()))
const busy = ref('')
const test = ref(null)
const errorText = (e) => e.data?.data?.message || e.data?.statusMessage || 'Gagal'

async function save() {
  if (saved.value?.dryRun && !form.value.dryRun) {
    const ok = await useConfirm().confirm('Mode uji dimatikan: mulai sekarang aplikasi klien yang terhubung benar-benar ditangguhkan saat melewati tenggat. Lanjutkan?', { title: 'Matikan mode uji', confirmText: 'Ya, matikan', variant: 'warning' })
    if (!ok) return
  }
  busy.value = 'save'
  try {
    saved.value = await $fetch('/api/coolify/settings', { method: 'PUT', body: form.value })
    form.value = toForm(saved.value)
    useToast().success('Pengaturan Coolify disimpan')
  } catch (e) {
    useToast().error(errorText(e))
  } finally {
    busy.value = ''
  }
}
async function runTest() {
  busy.value = 'test'
  test.value = null
  try {
    test.value = await $fetch('/api/coolify/test', { method: 'POST', body: { baseUrl: form.value.baseUrl, token: form.value.token } })
  } catch (e) {
    test.value = { ok: false, error: errorText(e) }
  } finally {
    busy.value = ''
  }
}
async function runNow() {
  if (!saved.value?.dryRun) {
    const ok = await useConfirm().confirm('Semua langganan yang terhubung dicek sekarang. Yang sudah melewati tenggat langsung ditangguhkan.', { title: 'Jalankan pengecekan', confirmText: 'Jalankan', variant: 'warning' })
    if (!ok) return
  }
  busy.value = 'run'
  try {
    const r = await $fetch('/api/coolify/run', { method: 'POST' })
    const parts = [[r.warn, 'peringatan'], [r.suspend, 'ditangguhkan'], [r.simulate, 'simulasi'], [r.resume, 'aktif lagi'], [r.error, 'gagal']].filter(([n]) => n).map(([n, l]) => `${n} ${l}`)
    useToast()[r.error ? 'error' : 'success'](`${r.checked} langganan dicek, ${parts.join(', ') || 'tidak ada perubahan'}`)
  } catch (e) {
    useToast().error(errorText(e))
  } finally {
    busy.value = ''
  }
}

const showCode = ref(false)
const code = computed(() => suspendedSnippet({ provider: props.settings?.invoiceBusinessName || undefined, wa: waNumber(props.settings?.invoicePhone) || '' }))
async function copyCode() {
  try {
    await navigator.clipboard.writeText(code.value)
    useToast().success('Kode disalin')
  } catch {
    useToast().error('Gagal menyalin. Pilih teksnya lalu salin manual.')
  }
}
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <form class="set-card" @submit.prevent="save">
      <div class="flex items-start justify-between gap-3">
        <div><h2 class="panel-title">Blokir otomatis langganan</h2><p class="text-xs text-ink-500">Aplikasi klien ditangguhkan saat invoice lewat tenggat, lalu aktif lagi setelah lunas. Dicek tiap hari mulai 07.00 WIB.</p></div>
        <span class="badge shrink-0" :class="!saved?.configured ? 'bg-ink-100 text-ink-600' : saved.dryRun ? 'bg-amber-100 text-amber-700' : 'bg-green-100 text-green-700'">{{ !saved?.configured ? 'Belum diatur' : saved.dryRun ? 'Mode uji' : 'Aktif' }}</span>
      </div>
      <div class="grid items-start gap-4 lg:grid-cols-2">
        <div class="space-y-4">
          <div><label class="label" for="coolify-url">Alamat panel Coolify</label><input id="coolify-url" v-model="form.baseUrl" class="input" placeholder="https://coolify.contoh.id" autocomplete="off" /></div>
          <div>
            <label class="label" for="coolify-token">API token</label>
            <input id="coolify-token" v-model="form.token" class="input" type="password" :placeholder="saved?.tokenHint || 'Dari Keys & Tokens di Coolify'" autocomplete="new-password" />
            <p class="hint">Disimpan terenkripsi. Kosongkan bila tidak diganti. Cara Traefik cukup izin read, dua cara lain perlu write dan deploy.</p>
          </div>
          <div class="grid grid-cols-2 gap-3">
            <div><label class="label" for="coolify-warn">Beri peringatan</label><label class="unit-input"><input id="coolify-warn" v-model.number="form.warnDays" type="number" min="1" max="60" /><span>hari</span></label><p class="hint">setelah jatuh tempo</p></div>
            <div><label class="label" for="coolify-suspend">Tangguhkan</label><label class="unit-input"><input id="coolify-suspend" v-model.number="form.suspendDays" type="number" min="2" max="90" /><span>hari</span></label><p class="hint">setelah jatuh tempo</p></div>
          </div>
          <div v-if="form.mode === 'traefik'">
            <label class="label" for="ocn-url">Alamat publik OCN</label>
            <input id="ocn-url" v-model="form.publicUrl" class="input" placeholder="https://ocn.contoh.id" autocomplete="off" />
            <p class="hint" :class="localUrl || plainHttp ? '!text-red-600' : ''">{{ localUrl ? 'Alamat lokal tidak bisa dibuka dari server klien. Isi domain publik OCN.' : plainHttp ? 'Pakai https. Alamat http biasanya dialihkan, sehingga halaman pemberitahuan tidak tampil.' : 'Dipakai server klien untuk mengambil daftar domain dan menampilkan pemberitahuan.' }}</p>
          </div>
        </div>
        <fieldset>
          <legend class="label">Cara memblokir</legend>
          <div class="space-y-2.5">
            <label v-for="(m, key) in BLOCK_MODES" :key="key" class="flex cursor-pointer gap-3 rounded-panel border p-3.5" :class="form.mode === key ? 'border-accent-500 bg-accent-100 ring-1 ring-accent-500' : 'border-ink-200 hover:border-ink-300'">
              <input v-model="form.mode" type="radio" name="coolify-mode" :value="key" class="mt-0.5 h-4 w-4 shrink-0 accent-accent-500" />
              <span class="min-w-0"><span class="block text-sm font-semibold">{{ m.label }} <span v-if="key === 'traefik'" class="badge ml-1 bg-green-100 text-green-700">Disarankan</span></span><span class="mt-0.5 block text-xs text-ink-500">{{ m.description }}</span></span>
            </label>
          </div>
          <button v-if="form.mode === 'env'" type="button" class="link-action mt-3" @click="showCode = true">Lihat kode untuk aplikasi klien</button>
          <p class="hint !mt-3">Hari dan cara ini jadi bawaan langganan yang baru dihubungkan. Yang sudah terhubung diatur di halaman langganannya.</p>
        </fieldset>
      </div>
      <div class="grid gap-x-4 gap-y-4 border-t border-ink-200 pt-4 lg:grid-cols-2">
        <AppSwitch v-model="form.autoResume" label="Aktifkan lagi setelah lunas" hint="Selama tidak ada invoice lain yang lewat tenggat" />
        <AppSwitch v-model="form.dryRun" label="Mode uji" hint="Penangguhan otomatis hanya dicatat, aplikasi tidak disentuh" />
      </div>
      <p v-if="test" class="note-box" :class="test.ok ? 'bg-green-100 text-green-700' : 'bg-red-100 text-red-700'" role="status">{{ test.ok ? ['Coolify terhubung', test.version && `versi ${test.version}`, `${test.applications} aplikasi`, `jawaban ${test.latencyMs} ms`].filter(Boolean).join(', ') : test.error }}</p>
      <div class="flex flex-wrap gap-2 max-sm:[&>*]:flex-1">
        <button type="submit" class="btn-primary max-sm:!basis-full" :disabled="!!busy"><CheckIcon />{{ busy === 'save' ? 'Menyimpan…' : 'Simpan' }}</button>
        <button type="button" class="btn-secondary" :disabled="!!busy" @click="runTest"><ArrowPathIcon :class="busy === 'test' ? 'animate-spin' : ''" />Tes koneksi</button>
        <button v-if="saved?.configured" type="button" class="btn-secondary" :disabled="!!busy" @click="runNow">{{ busy === 'run' ? 'Mengecek…' : 'Cek langganan sekarang' }}</button>
      </div>
    </form>

    <template v-if="saved?.configured">
      <SettingsTraefik :public-url="saved.publicUrl" />
      <SettingsSuspendedNotice />
    </template>

    <AppModal v-if="showCode" title="Kode untuk aplikasi klien" subtitle="Hanya untuk cara blokir Env SUSPENDED" size="lg" @close="showCode = false">
      <div class="space-y-4">
        <p class="text-sm text-ink-600">Untuk aplikasi Nuxt, simpan sebagai server/middleware/00-suspended.js lalu deploy sekali. Untuk framework lain, balas semua permintaan dengan status 503 bila env SUSPENDED bernilai true.</p>
        <pre class="max-h-80 overflow-auto rounded-panel bg-ink-900 p-4 text-xs text-ink-100">{{ code }}</pre>
        <p class="note-box bg-amber-100 text-amber-800">Bila health check memakai HTTP, kecualikan alamatnya di kode ini. Kalau tidak, status 503 membuat aplikasi dianggap rusak.</p>
        <div class="flex justify-end gap-2"><button type="button" class="btn-secondary" @click="showCode = false">Tutup</button><button type="button" class="btn-primary" @click="copyCode"><ClipboardDocumentIcon />Salin kode</button></div>
      </div>
    </AppModal>
  </div>
</template>

<style scoped>
.hint { @apply mt-1 text-xs text-ink-500; }
</style>
