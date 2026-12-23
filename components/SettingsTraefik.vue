<script setup>
import { CheckIcon, ChevronRightIcon, PlusIcon, TrashIcon } from '@heroicons/vue/24/outline'

// Pengaturan, Integrasi: server Coolify yang Traefik-nya mengambil daftar blokir dari OCN.
const props = defineProps({ publicUrl: { type: String, default: '' } })
const { data: servers, refresh } = await useFetch('/api/coolify/servers', { default: () => [] })

const STATUS = {
  ok: { label: 'Tersambung', badge: 'bg-green-100 text-green-700' },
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
const connected = computed(() => guide.value?.status === 'ok')
</script>

<template>
  <section class="space-y-3">
    <div class="flex items-center justify-between gap-3">
      <div><h2 class="panel-title">Server klien</h2><p class="text-xs text-ink-500">Tiap server mengambil daftar domain yang ditangguhkan lewat Traefik</p></div>
      <button type="button" class="btn-secondary shrink-0" :disabled="busy || !props.publicUrl" @click="openAdd"><PlusIcon />Tambah<span class="max-sm:hidden -ml-1">server</span></button>
    </div>
    <p v-if="!props.publicUrl" class="note-box bg-amber-100 text-amber-800">Isi alamat publik OCN di atas lalu simpan sebelum menambah server.</p>
    <div v-for="s in down" :key="s.id" class="rounded-card bg-red-100 px-5 py-4 text-sm text-red-700" role="alert">
      <p class="font-semibold">{{ s.name }} terakhir mengambil daftar {{ ago(s) }}</p>
      <p class="mt-1">Penangguhan baru dan pengaktifan kembali belum berlaku di server ini. Biasanya baris konfigurasi hilang setelah proxy di-reset, atau server tidak bisa membuka OCN.</p>
    </div>
    <div class="panel overflow-hidden">
      <p v-if="!servers.length" class="px-4 py-10 text-center text-sm text-ink-500">Belum ada server. Tambahkan server tempat aplikasi klien berjalan.</p>
      <template v-else>
        <ul class="divide-y divide-ink-200 px-4 md:hidden">
          <li v-for="s in servers" :key="s.id" class="py-3.5">
            <div class="flex items-start justify-between gap-3"><div class="min-w-0"><p class="text-sm font-semibold break-words">{{ s.name }}</p><p class="text-xs text-ink-500">{{ s.apps }} aplikasi terhubung, {{ s.suspended }} ditangguhkan</p><p class="text-xs text-ink-500">Mengambil {{ ago(s) }}</p></div><span class="badge shrink-0" :class="STATUS[s.status].badge">{{ STATUS[s.status].label }}</span></div>
            <div class="mt-2.5 flex items-center justify-between"><button type="button" class="btn-secondary" @click="openGuide(s)">Pasang dan uji</button><RowMenu :label="`Aksi ${s.name}`" :items="[{ label: 'Hapus server', icon: TrashIcon, danger: true, disabled: busy, onClick: () => remove(s) }]" /></div>
          </li>
        </ul>
        <table class="table-std table-roomy hidden md:table">
          <thead><tr><th>Server</th><th>Terakhir mengambil</th><th>Ditangguhkan</th><th>Status</th><th><span class="sr-only">Aksi</span></th></tr></thead>
          <tbody>
            <tr v-for="s in servers" :key="s.id">
              <td><p class="font-medium">{{ s.name }}</p><p class="text-xs text-ink-500">{{ s.apps ? `${s.apps} aplikasi terhubung` : 'Belum ada aplikasi' }}</p></td>
              <td class="whitespace-nowrap">{{ ago(s) }}</td><td>{{ s.suspended }} aplikasi</td>
              <td><span class="badge" :class="STATUS[s.status].badge">{{ STATUS[s.status].label }}</span></td>
              <td class="!py-1.5"><div class="flex items-center justify-end gap-1"><button type="button" class="btn-secondary" @click="openGuide(s)">Pasang dan uji</button><RowMenu :label="`Aksi ${s.name}`" :items="[{ label: 'Hapus server', icon: TrashIcon, danger: true, disabled: busy, onClick: () => remove(s) }]" /></div></td>
            </tr>
          </tbody>
        </table>
      </template>
    </div>

    <AppModal v-if="picker" title="Tambah server" @close="picker = null">
      <form class="space-y-4" @submit.prevent="add">
        <div><label class="label">Server di Coolify</label><AppSelect v-model="picker.uuid" :options="picker.rows.map((r) => ({ value: r.uuid, label: r.name }))" placeholder="Pilih server" empty-text="Semua server sudah ditambahkan" /><p class="mt-1 text-xs text-ink-500">Server harus memakai Traefik. Caddy tidak didukung.</p></div>
        <div class="flex justify-end gap-2"><button type="button" class="btn-secondary" @click="picker = null">Batal</button><button type="submit" class="btn-primary" :disabled="busy || !picker.uuid"><ChevronRightIcon />Lanjut</button></div>
      </form>
    </AppModal>

    <AppModal v-if="guide" :title="`Pasang di ${guide.name}`" @close="closeGuide">
      <ol class="space-y-5 text-sm">
        <li class="flex gap-3">
          <span class="grid h-6 w-6 shrink-0 place-items-center rounded-full text-xs font-semibold" :class="connected ? 'bg-accent-500 text-white' : 'bg-ink-100 text-ink-600'"><CheckIcon v-if="connected" class="h-3.5 w-3.5" /><template v-else>1</template></span>
          <div class="min-w-0 flex-1 space-y-2"><p class="font-semibold leading-6">Buka konfigurasi proxy</p>
            <p class="text-ink-600 !mt-0.5">Di Coolify buka Servers, {{ guide.name }}, Proxy, Configuration. Pastikan proxy-nya Traefik.</p>
          </div>
        </li>
        <li class="flex gap-3">
          <span class="grid h-6 w-6 shrink-0 place-items-center rounded-full text-xs font-semibold" :class="connected ? 'bg-accent-500 text-white' : 'bg-ink-100 text-ink-600'"><CheckIcon v-if="connected" class="h-3.5 w-3.5" /><template v-else>2</template></span>
          <div class="min-w-0 flex-1 space-y-2"><p class="font-semibold leading-6">Tambahkan satu baris di bagian command</p>
            <p class="text-ink-600 !mt-0.5">Samakan indentasinya dengan baris lain. Jangan bagikan alamat ini.</p>
            <pre class="whitespace-pre-wrap break-all rounded-panel bg-ink-900 p-3.5 text-xs text-ink-100">{{ reveal ? line : masked }}</pre>
            <div class="flex flex-wrap gap-2"><button type="button" class="btn-secondary" :disabled="!line" @click="copyLine">Salin baris</button><button type="button" class="btn-secondary" @click="reveal = !reveal">{{ reveal ? 'Sembunyikan' : 'Tampilkan' }}</button><button type="button" class="btn-secondary" :disabled="busy" @click="rotate">Ganti rahasia</button></div>
          </div>
        </li>
        <li class="flex gap-3">
          <span class="grid h-6 w-6 shrink-0 place-items-center rounded-full text-xs font-semibold" :class="connected ? 'bg-accent-500 text-white' : 'bg-ink-100 text-ink-600'"><CheckIcon v-if="connected" class="h-3.5 w-3.5" /><template v-else>3</template></span>
          <div class="min-w-0 flex-1 space-y-2"><p class="font-semibold leading-6">Simpan, lalu mulai ulang proxy</p>
            <p class="text-ink-600 !mt-0.5">Semua situs di server ini terputus sebentar. Lakukan di jam sepi.</p>
          </div>
        </li>
        <li class="flex gap-3">
          <span class="grid h-6 w-6 shrink-0 place-items-center rounded-full text-xs font-semibold" :class="connected ? 'bg-accent-500 text-white' : 'bg-ink-100 text-ink-600'"><CheckIcon v-if="connected" class="h-3.5 w-3.5" /><template v-else>4</template></span>
          <div class="min-w-0 flex-1 space-y-2"><p class="font-semibold leading-6">Tunggu sambungan</p>
            <p class="text-ink-600 !mt-0.5">{{ guide.status === 'waiting' ? 'Menunggu Traefik mengambil daftar pertama kali…' : `Terakhir mengambil ${ago(guide)}.` }}</p>
            <span class="badge" :class="STATUS[guide.status].badge">{{ STATUS[guide.status].label }}</span>
          </div>
        </li>
        <li class="flex gap-3">
          <span class="grid h-6 w-6 shrink-0 place-items-center rounded-full text-xs font-semibold" :class="test?.ok ? 'bg-accent-500 text-white' : 'bg-ink-100 text-ink-600'"><CheckIcon v-if="test?.ok" class="h-3.5 w-3.5" /><template v-else>5</template></span>
          <div class="min-w-0 flex-1 space-y-2"><p class="font-semibold leading-6">Uji satu domain</p>
            <p class="text-ink-600 !mt-0.5">{{ connected ? 'Pilih aplikasi yang tidak penting. OCN membuka domainnya dan memastikan halaman pemberitahuan tampil.' : 'Bisa dilakukan setelah server tersambung.' }}</p>
            <template v-if="connected">
              <div v-if="test?.active" class="note-box space-y-2" :class="test.ok ? 'bg-green-100 text-green-700' : 'bg-amber-100 text-amber-800'" role="status">
                <p class="break-words"><a :href="test.domain" target="_blank" rel="noopener" class="font-semibold">{{ test.domain }}</a>: {{ test.detail }}</p>
                <button type="button" class="btn-secondary" :disabled="busy" @click="stopTest">Hentikan uji</button>
              </div>
              <div v-else class="flex gap-2"><AppSelect v-model="testUuid" class="min-w-0 flex-1" :options="testApps.map((a) => ({ value: a.uuid, label: `${a.name}, ${a.domain}` }))" placeholder="Pilih aplikasi" empty-text="Tidak ada aplikasi dengan domain" /><button type="button" class="btn-primary shrink-0" :disabled="busy || !testUuid" @click="startTest">Mulai uji</button></div>
            </template>
          </div>
        </li>
      </ol>
      <details class="mt-5 border-t border-ink-200 pt-4 text-sm">
        <summary class="cursor-pointer font-medium text-ink-600">Lanjutan, cert resolver</summary>
        <form class="mt-3 flex gap-2" @submit.prevent="saveResolver"><input v-model="resolver" class="input" aria-label="Cert resolver" placeholder="Kosong" /><button type="submit" class="btn-secondary" :disabled="busy">Simpan</button></form>
        <p class="mt-1 text-xs text-ink-500">Bawaan Coolify letsencrypt. Kosongkan bila server memakai sertifikat sendiri.</p>
      </details>
      <div class="flex justify-end pt-4"><button type="button" class="btn-secondary" @click="closeGuide">Tutup</button></div>
    </AppModal>
  </section>
</template>
