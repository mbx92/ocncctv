<script setup>
import { PlusIcon, TrashIcon, ClipboardDocumentIcon, EyeIcon, EyeSlashIcon, ArrowPathIcon } from '@heroicons/vue/24/outline'

// Pengaturan → Integrasi: server Coolify yang Traefik-nya mengambil daftar blokir dari OCN.
const props = defineProps({ publicUrl: { type: String, default: '' } })
const { data: servers, refresh } = await useFetch('/api/coolify/servers', { default: () => [] })

const STATUS = {
  ok: { label: 'Tersambung', badge: 'bg-emerald-100 text-emerald-700' },
  waiting: { label: 'Menunggu', badge: 'bg-amber-100 text-amber-700' },
  down: { label: 'Terputus', badge: 'bg-red-100 text-red-700' }
}
const down = computed(() => servers.value.filter((s) => s.status === 'down'))
const errorText = (e) => e.data?.data?.message || e.data?.statusMessage || 'Gagal'
function ago(s) {
  if (s.secondsAgo == null) return 'belum pernah'
  if (s.secondsAgo < 90) return `${s.secondsAgo} detik lalu`
  if (s.secondsAgo < 5400) return `${Math.round(s.secondsAgo / 60)} menit lalu`
  return s.secondsAgo < 172800 ? `${Math.round(s.secondsAgo / 3600)} jam lalu` : `${Math.round(s.secondsAgo / 86400)} hari lalu`
}

const busy = ref(false)
async function act(fn, done) {
  busy.value = true
  try {
    const r = await fn()
    if (done) useToast().success(done)
    return r
  } catch (e) {
    useToast().error(errorText(e))
    return null
  } finally {
    busy.value = false
  }
}

// ---------- Tambah ----------
const picker = ref(null)
async function openAdd() {
  const rows = await act(() => $fetch('/api/coolify/servers/available'))
  if (rows) picker.value = { uuid: rows.length === 1 ? rows[0].uuid : '', rows }
}
async function add() {
  const created = await act(() => $fetch('/api/coolify/servers', { method: 'POST', body: { uuid: picker.value.uuid } }))
  if (!created) return
  picker.value = null
  await refresh()
  openGuide(servers.value.find((s) => s.id === created.id))
}
async function remove(s) {
  if (!(await useConfirm().confirm(`Hapus "${s.name}"? Aplikasi di server ini tidak bisa lagi ditangguhkan lewat Traefik. Hapus juga barisnya dari konfigurasi proxy Coolify.`, { title: 'Hapus server', confirmText: 'Ya, hapus', variant: 'danger' }))) return
  await act(() => $fetch(`/api/coolify/servers/${s.id}`, { method: 'DELETE' }), 'Server dihapus')
  await refresh()
}

// ---------- Cara pasang & uji ----------
const guideId = ref(null)
const guide = computed(() => servers.value.find((s) => s.id === guideId.value) || null)
const line = ref('')
const reveal = ref(false)
const resolver = ref('')
const masked = computed(() => line.value.replace(/(traefik\/).+(')$/, '$1••••••••$2'))
const testApps = ref([])
const testUuid = ref('')
const test = ref(null)
let timer = null

async function openGuide(s) {
  guideId.value = s.id
  resolver.value = s.certResolver
  reveal.value = false
  test.value = null
  testUuid.value = ''
  testApps.value = []
  line.value = (await act(() => $fetch(`/api/coolify/servers/${s.id}/token`)))?.line || ''
  tick()
}
function closeGuide() {
  clearTimeout(timer)
  if (test.value?.active) stopTest()
  guideId.value = null
}
// Selama panduan terbuka: pantau sambungan, dan hasil uji bila sedang berjalan.
async function tick() {
  clearTimeout(timer)
  const id = guideId.value
  if (!id) return
  await refresh()
  if (test.value?.active) {
    const r = await $fetch(`/api/coolify/servers/${id}/test`).catch(() => null)
    if (r && test.value) test.value = { ...test.value, ...r }
  }
  if (guide.value?.status === 'ok' && !testApps.value.length) testApps.value = (await $fetch(`/api/coolify/servers/${id}/apps`).catch(() => [])) || []
  if (guideId.value === id) timer = setTimeout(tick, 3000)
}
onBeforeUnmount(() => clearTimeout(timer))

async function copyLine() {
  try {
    await navigator.clipboard.writeText(line.value)
    useToast().success('Baris disalin')
  } catch {
    reveal.value = true
    useToast().error('Gagal menyalin. Salin manual dari teksnya.')
  }
}
async function rotate() {
  if (!(await useConfirm().confirm('Buat URL rahasia baru? Yang lama langsung tidak berlaku, dan penangguhan di server ini berhenti sampai baris baru dipasang.', { title: 'Ganti URL rahasia', confirmText: 'Ya, ganti', variant: 'warning' }))) return
  if (await act(() => $fetch(`/api/coolify/servers/${guideId.value}/token`, { method: 'POST' }), 'URL rahasia diganti')) {
    line.value = (await act(() => $fetch(`/api/coolify/servers/${guideId.value}/token`)))?.line || ''
    await refresh()
  }
}
async function saveResolver() {
  await act(() => $fetch(`/api/coolify/servers/${guideId.value}`, { method: 'PUT', body: { certResolver: resolver.value } }), 'Cert resolver disimpan')
}
async function startTest() {
  const app = testApps.value.find((a) => a.uuid === testUuid.value)
  if (!(await useConfirm().confirm(`Selama uji, pengunjung ${app.domain} melihat halaman pemberitahuan. Berhenti sendiri setelah 3 menit.`, { title: 'Uji satu domain', confirmText: 'Mulai uji', variant: 'warning' }))) return
  const r = await act(() => $fetch(`/api/coolify/servers/${guideId.value}/test`, { method: 'POST', body: { uuid: testUuid.value } }))
  if (r) { test.value = { active: true, domain: r.domain, ok: false, detail: 'menunggu Traefik…' }; timer = setTimeout(tick, 3000) }
}
async function stopTest() {
  const id = guideId.value
  test.value = null
  await act(() => $fetch(`/api/coolify/servers/${id}/test`, { method: 'POST', body: {} }), 'Uji dihentikan, domain kembali normal')
}
</script>

<template>
  <div class="panel">
    <div class="panel-header">
      <span class="panel-title">Traefik · server</span>
      <button type="button" class="btn-secondary" :disabled="busy || !props.publicUrl" @click="openAdd"><PlusIcon class="w-4 h-4" />Tambah server</button>
    </div>
    <div class="p-4 space-y-3">
      <p class="text-xs text-ink-500">Setiap server Coolify punya URL rahasia sendiri dan hanya menerima domain miliknya. Pasang sekali per server.</p>
      <p v-if="!props.publicUrl" class="text-sm text-amber-700">Isi alamat publik OCN di atas lalu Simpan sebelum menambah server.</p>

      <div v-for="s in down" :key="s.id" class="rounded-lg border border-red-200 bg-red-50 px-4 py-3 text-sm text-red-800 space-y-1">
        <b>Traefik di {{ s.name }} terakhir mengambil daftar {{ ago(s) }}</b>
        <p>Penangguhan baru dan pengaktifan kembali belum berlaku di server ini. Biasanya baris konfigurasi hilang setelah proxy di-reset, atau server tidak bisa membuka OCN.</p>
      </div>

      <div v-if="servers.length" class="overflow-x-auto">
        <table class="table-std">
          <thead><tr><th>Server</th><th>Terakhir mengambil</th><th>Ditangguhkan</th><th>Status</th><th class="text-right">Aksi</th></tr></thead>
          <tbody>
            <tr v-for="s in servers" :key="s.id">
              <td><div class="font-medium">{{ s.name }}</div><div class="text-xs text-ink-500">{{ s.apps }} aplikasi terhubung</div></td>
              <td class="text-sm whitespace-nowrap">{{ ago(s) }}</td>
              <td class="text-sm">{{ s.suspended }} aplikasi</td>
              <td><span class="badge" :class="STATUS[s.status].badge">{{ STATUS[s.status].label }}</span></td>
              <td>
                <div class="btn-actions justify-end">
                  <button type="button" class="btn-secondary whitespace-nowrap" @click="openGuide(s)">Pasang & uji</button>
                  <button type="button" class="btn-action-danger" title="Hapus server" :disabled="busy" @click="remove(s)"><TrashIcon class="w-4 h-4" /></button>
                </div>
              </td>
            </tr>
          </tbody>
        </table>
      </div>
      <p v-else class="text-sm text-ink-500">Belum ada server. Tambahkan server tempat aplikasi klien berjalan.</p>
    </div>

    <AppModal v-if="picker" title="Tambah server" @close="picker = null">
      <form class="space-y-3" @submit.prevent="add">
        <div><label class="label">Server di Coolify</label><AppSelect v-model="picker.uuid" :options="picker.rows.map((r) => ({ value: r.uuid, label: r.name }))" placeholder="Pilih server" empty-text="Semua server sudah ditambahkan" /></div>
        <p class="text-xs text-ink-500">Server harus memakai Traefik. Caddy tidak didukung.</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="picker = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="busy || !picker.uuid">Lanjut</button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="guide" :title="`Pasang di ${guide.name}`" size="lg" @close="closeGuide">
      <ol class="space-y-5 text-sm">
        <li class="space-y-1">
          <div class="font-semibold">1. Buka konfigurasi proxy</div>
          <p class="text-ink-600">Di Coolify: Servers → {{ guide.name }} → Proxy → Configuration. Pastikan proxy-nya Traefik.</p>
        </li>
        <li class="space-y-2">
          <div class="font-semibold">2. Tambahkan satu baris di bagian <code class="font-mono">command</code></div>
          <pre class="text-xs tabular-nums bg-ink-900 text-ink-100 rounded-lg p-3 whitespace-pre-wrap break-all">{{ reveal ? line : masked }}</pre>
          <div class="flex flex-wrap gap-2">
            <button type="button" class="btn-primary" :disabled="!line" @click="copyLine"><ClipboardDocumentIcon class="w-4 h-4" />Salin baris</button>
            <button type="button" class="btn-secondary" @click="reveal = !reveal"><component :is="reveal ? EyeSlashIcon : EyeIcon" class="w-4 h-4" />{{ reveal ? 'Sembunyikan' : 'Tampilkan' }}</button>
            <button type="button" class="btn-secondary" :disabled="busy" @click="rotate"><ArrowPathIcon class="w-4 h-4" />Ganti URL rahasia</button>
          </div>
          <p class="text-xs text-ink-500">Samakan indentasinya dengan baris lain di command. Jangan bagikan URL ini.</p>
        </li>
        <li class="space-y-2">
          <div class="font-semibold">3. Simpan, lalu restart proxy</div>
          <p class="rounded-lg bg-amber-50 text-amber-900 px-3 py-2">Semua situs di server ini terputus sebentar saat proxy di-restart. Lakukan di jam sepi.</p>
        </li>
        <li class="space-y-2">
          <div class="font-semibold">4. Tunggu sambungan</div>
          <div class="flex items-center justify-between gap-3 rounded-lg bg-ink-50 px-3 py-2">
            <span>{{ guide.status === 'waiting' ? 'Menunggu Traefik mengambil daftar pertama kali…' : `Terakhir mengambil ${ago(guide)}` }}</span>
            <span class="badge" :class="STATUS[guide.status].badge">{{ STATUS[guide.status].label }}</span>
          </div>
        </li>
        <li v-if="guide.status === 'ok'" class="space-y-2">
          <div class="font-semibold">5. Uji satu domain</div>
          <p class="text-ink-600">Pilih aplikasi yang tidak penting. OCN membuka domainnya dan memastikan halaman pemberitahuan tampil, termasuk HTTPS-nya.</p>
          <div v-if="test?.active" class="rounded-lg border p-3 flex flex-wrap items-center justify-between gap-2" :class="test.ok ? 'border-green-200 bg-green-50' : 'border-amber-200 bg-amber-50'">
            <span><a :href="test.domain" target="_blank" rel="noopener" class="font-medium hover:underline">{{ test.domain }}</a>: {{ test.detail }}</span>
            <button type="button" class="btn-secondary" :disabled="busy" @click="stopTest">Hentikan uji</button>
          </div>
          <div v-else class="flex flex-wrap items-center gap-2">
            <AppSelect v-model="testUuid" class="w-full sm:w-80" :options="testApps.map((a) => ({ value: a.uuid, label: `${a.name} · ${a.domain}` }))" placeholder="Pilih aplikasi" empty-text="Tidak ada aplikasi dengan domain" />
            <button type="button" class="btn-primary" :disabled="busy || !testUuid" @click="startTest">Mulai uji</button>
          </div>
        </li>
        <li>
          <details>
            <summary class="cursor-pointer text-xs text-ink-500">Lanjutan: cert resolver</summary>
            <form class="mt-2 flex flex-wrap items-center gap-2" @submit.prevent="saveResolver">
              <input v-model="resolver" class="input w-48" aria-label="Cert resolver" placeholder="kosong" />
              <button type="submit" class="btn-secondary" :disabled="busy">Simpan</button>
              <span class="text-xs text-ink-500 w-full">Bawaan Coolify: letsencrypt. Kosongkan bila server memakai sertifikat sendiri.</span>
            </form>
          </details>
        </li>
      </ol>
      <div class="flex justify-end pt-4"><button type="button" class="btn-secondary" @click="closeGuide">Tutup</button></div>
    </AppModal>
  </div>
</template>
