<script setup>
import { ArrowPathIcon, CheckIcon, BoltIcon, ClipboardDocumentIcon } from '@heroicons/vue/24/outline'
import { BLOCK_MODES, waNumber } from '~/utils/serviceBlock.js'
import { suspendedSnippet } from '~/utils/suspendedSnippet.js'

// Pengaturan → Integrasi: blokir otomatis aplikasi klien lewat Coolify (khusus admin).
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
    useToast()[r.error ? 'error' : 'success'](`${r.checked} langganan dicek · ${parts.join(', ') || 'tidak ada perubahan'}`)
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
  <div class="space-y-4">
  <form class="panel" @submit.prevent="save">
    <div class="panel-header">
      <span class="panel-title">Coolify (blokir otomatis langganan)</span>
      <span v-if="saved?.configured" class="badge" :class="saved.dryRun ? 'bg-amber-100 text-amber-700' : 'bg-emerald-100 text-emerald-700'">{{ saved.dryRun ? 'Mode uji' : 'Aktif' }}</span>
      <span v-else class="badge bg-ink-200 text-ink-500">Belum diatur</span>
    </div>
    <div class="p-4 space-y-4">
      <p class="text-xs text-ink-500">Aplikasi klien yang dihubungkan ke langganan ditangguhkan otomatis saat invoicenya melewati tenggat, dan aktif lagi setelah lunas. Dicek tiap hari mulai 07.00 WIB.</p>

      <div>
        <label class="label" for="coolify-url">URL panel Coolify</label>
        <input id="coolify-url" v-model="form.baseUrl" class="input" placeholder="https://coolify.domain-anda.com" autocomplete="off" />
      </div>
      <div>
        <label class="label" for="coolify-token">API token</label>
        <input id="coolify-token" v-model="form.token" class="input" type="password" :placeholder="saved?.tokenHint || 'Coolify → Keys & Tokens → API tokens'" autocomplete="new-password" />
        <p class="text-xs text-ink-400 mt-1">Disimpan terenkripsi dan tidak pernah ditampilkan lagi. Kosongkan bila tidak diganti. API harus diaktifkan di Coolify; untuk cara Traefik cukup izin read, dua cara lain perlu write dan deploy.</p>
      </div>

      <div v-if="test" class="rounded-panel border p-3 text-sm" :class="test.ok ? 'border-green-200 bg-green-50' : 'border-red-200 bg-red-50'">
        <div class="font-medium">{{ test.ok ? 'Coolify terhubung' : 'Coolify tidak terhubung' }}</div>
        <p v-if="test.ok" class="text-xs text-ink-500 tabular-nums">{{ test.version ? `versi ${test.version} · ` : '' }}{{ test.applications }} aplikasi · {{ test.latencyMs }} ms</p>
        <p v-if="test.ok" class="text-xs text-ink-500 mt-1">Tes ini hanya membaca. Izin write dan deploy hanya dipakai cara Hentikan aplikasi dan Env SUSPENDED.</p>
        <p v-else class="text-xs text-red-600">{{ test.error }}</p>
      </div>

      <div class="grid grid-cols-2 gap-3">
        <div><label class="label" for="coolify-warn">Peringatan (hari setelah jatuh tempo)</label><input id="coolify-warn" v-model.number="form.warnDays" type="number" min="1" max="60" class="input" /></div>
        <div><label class="label" for="coolify-suspend">Tangguhkan (hari setelah jatuh tempo)</label><input id="coolify-suspend" v-model.number="form.suspendDays" type="number" min="2" max="90" class="input" /></div>
      </div>

      <div>
        <div class="label">Cara memblokir</div>
        <div class="grid sm:grid-cols-3 gap-3">
          <label v-for="(m, key) in BLOCK_MODES" :key="key" class="rounded-lg border p-3 cursor-pointer" :class="form.mode === key ? 'border-accent-500 bg-accent-50' : 'border-ink-200 hover:border-ink-300'">
            <span class="flex items-center gap-2 text-sm font-medium">
              <input v-model="form.mode" type="radio" name="coolify-mode" :value="key" class="accent-accent-600" />{{ m.label }}
              <span v-if="key === 'traefik'" class="badge bg-emerald-100 text-emerald-700">Disarankan</span>
            </span>
            <span class="block text-xs text-ink-500 mt-1">{{ m.description }}</span>
          </label>
        </div>
        <button v-if="form.mode === 'env'" type="button" class="text-xs text-accent-700 hover:underline mt-2" @click="showCode = true">Lihat kode untuk aplikasi klien</button>
      </div>
      <div v-if="form.mode === 'traefik'">
        <label class="label" for="ocn-url">Alamat publik OCN</label>
        <input id="ocn-url" v-model="form.publicUrl" class="input" placeholder="https://ocn.domain-anda.com" autocomplete="off" />
        <p class="text-xs mt-1" :class="localUrl || plainHttp ? 'text-red-600' : 'text-ink-400'">{{ localUrl ? 'Alamat lokal tidak bisa dibuka dari server klien. Isi domain publik OCN.' : plainHttp ? 'Pakai https://. Alamat http biasanya dialihkan ke https, sehingga halaman pemberitahuan tidak tampil.' : 'Dibuka Traefik di server klien untuk mengambil daftar blokir dan menampilkan halaman pemberitahuan.' }}</p>
      </div>
      <p class="text-xs text-ink-500">Hari dan cara memblokir adalah bawaan untuk langganan yang baru dihubungkan. Yang sudah terhubung diatur di halaman langganannya.</p>

      <div class="space-y-3 border-t border-ink-100 pt-4">
        <AppSwitch v-model="form.autoResume" label="Aktifkan lagi otomatis setelah lunas" hint="Berjalan begitu invoice ditandai lunas, selama tidak ada invoice lain yang lewat tenggat." />
        <AppSwitch v-model="form.dryRun" label="Mode uji" hint="Penangguhan otomatis hanya dicatat di log, aplikasi klien tidak disentuh. Tombol manual tetap berjalan sungguhan." />
      </div>

      <div class="flex flex-wrap gap-2">
        <button type="submit" class="btn-primary" :disabled="!!busy"><CheckIcon class="w-4 h-4" />{{ busy === 'save' ? 'Menyimpan…' : 'Simpan' }}</button>
        <button type="button" class="btn-secondary" :disabled="!!busy" @click="runTest"><ArrowPathIcon class="w-4 h-4" :class="busy === 'test' ? 'animate-spin' : ''" />Test koneksi</button>
        <button v-if="saved?.configured" type="button" class="btn-secondary" :disabled="!!busy" @click="runNow"><BoltIcon class="w-4 h-4" />{{ busy === 'run' ? 'Mengecek…' : 'Jalankan pengecekan sekarang' }}</button>
      </div>
    </div>

    <AppModal v-if="showCode" title="Kode untuk aplikasi klien" size="lg" @close="showCode = false">
      <div class="space-y-3">
        <p class="text-sm text-ink-600">Untuk aplikasi Nuxt: simpan sebagai <code class="font-mono text-xs">server/middleware/00-suspended.js</code>, lalu deploy sekali. Untuk framework lain, buat hal yang sama: bila env <code class="font-mono text-xs">SUSPENDED</code> bernilai <code class="font-mono text-xs">true</code>, balas semua permintaan dengan status 503 dan halaman pemberitahuan.</p>
        <p class="text-sm text-ink-600">Bila health check aplikasi di Coolify memakai HTTP, kecualikan alamatnya di kode ini. Kalau tidak, status 503 membuat aplikasi dianggap rusak.</p>
        <pre class="text-xs tabular-nums bg-ink-900 text-ink-100 rounded-lg p-3 overflow-auto max-h-80">{{ code }}</pre>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="showCode = false">Tutup</button>
          <button type="button" class="btn-primary" @click="copyCode"><ClipboardDocumentIcon class="w-4 h-4" />Salin kode</button>
        </div>
      </div>
    </AppModal>
  </form>

  <template v-if="saved?.configured">
    <SettingsTraefik :public-url="saved.publicUrl" />
    <SettingsSuspendedNotice />
  </template>
  </div>
</template>
