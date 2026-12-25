<script setup>
import { DEFAULT_STATEMENTS } from '~/utils/deviceAccess.js'
import { DOC_DESIGNS, docDesignLabel } from '~/utils/docDesign.js'
import { QUOTE_STYLES, quoteStyleLabel } from '~/utils/quoteStyle.js'
import { ArrowDownTrayIcon, ArrowPathIcon, CheckIcon, PlusIcon } from '@heroicons/vue/24/outline'
import { formatBytes } from '~/utils/coolifyMonitor.js'
import { suggestedSalePrice } from '~/utils/rab.js'
import { QUOTE_OFFICIAL_DEFAULTS } from '~/utils/quoteOfficial.js'
import { SUBTOTAL_ROUNDING_OPTIONS } from '~/utils/systemQuote.js'

const quotePlaceholders = ['{{pekerjaan}}', '{{pelanggan}}', '{{perusahaan}}', '{{tipe}}', '{{nomor}}']

function officialFormFields(row = {}) {
  return {
    quoteOfficialTitle: row.quoteOfficialTitle || QUOTE_OFFICIAL_DEFAULTS.title,
    quoteOfficialGreeting: row.quoteOfficialGreeting || QUOTE_OFFICIAL_DEFAULTS.greeting,
    quoteOfficialIntro: row.quoteOfficialIntro || QUOTE_OFFICIAL_DEFAULTS.intro,
    quoteOfficialTerms: row.quoteOfficialTerms || QUOTE_OFFICIAL_DEFAULTS.terms,
    quoteOfficialClosing: row.quoteOfficialClosing || QUOTE_OFFICIAL_DEFAULTS.closing,
    quoteOfficialSignOff: row.quoteOfficialSignOff || QUOTE_OFFICIAL_DEFAULTS.signOff,
    quoteOfficialSigner: row.quoteOfficialSigner || '',
    quoteOfficialSignHint: row.quoteOfficialSignHint || QUOTE_OFFICIAL_DEFAULTS.signHint
  }
}

const { data: settings, refresh } = await useFetch('/api/settings')
const form = ref({
  invoiceBusinessName: 'OCN',
  invoiceAddress: '',
  invoicePhone: '',
  receiptCity: '',
  invoiceFooter: '',
  rabFooter: '',
  invoiceShareTtlDays: 7,
  docStyle: 'ringkas',
  docDesign: 'legacy',
  accessStatements: '',
  accessLinkDays: 7,
  accessHideSeconds: 30,
  defaultMarginPercent: 40,
  salePriceRounding: 500,
  systemSubtotalRounding: 0,
  systemHoursPerDay: 8,
  ...settings.value,
  ...officialFormFields(settings.value)
})
const saving = ref(false)
const usersRef = ref(null)
const isAdmin = computed(() => useState('authUser').value?.role === 'admin')
const isTechnician = computed(() => useState('authUser').value?.role === 'technician')

const tabs = computed(() => {
  const list = [
    { id: 'umum', label: 'Umum' },
    { id: 'invoice', label: 'Dokumen' },
    { id: 'hpp', label: 'Harga' },
    { id: 'integrasi', label: 'Integrasi' },
    { id: 'aplikasi', label: 'Aplikasi tablet' }
  ]
  if (isAdmin.value) {
    list.push({ id: 'user', label: 'User' }, { id: 'audit', label: 'Log aktivitas' })
  }
  return list
})
const formTabs = new Set(['umum', 'invoice', 'hpp'])
const route = useRoute()
const router = useRouter()
const tab = computed({
  get() {
    const id = String(route.query.tab || 'umum')
    return tabs.value.some((t) => t.id === id) ? id : 'umum'
  },
  set(id) {
    router.replace({ query: { ...route.query, tab: id } })
  }
})

// Di HP tab aktif bisa berada di luar layar.
const tabBar = ref(null)
function showActiveTab() {
  const el = tabBar.value?.querySelector('.tab--active')
  if (el) tabBar.value.scrollLeft = el.offsetLeft - (tabBar.value.clientWidth - el.offsetWidth) / 2
}
onMounted(showActiveTab)
watch(tab, () => nextTick(showActiveTab))

async function save() {
  if (saving.value) return
  saving.value = true
  try {
    await $fetch('/api/settings', { method: 'PUT', body: form.value })
    await refresh()
    Object.assign(form.value, settings.value, officialFormFields(settings.value))
    useToast().success('Pengaturan tersimpan.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyimpan pengaturan')
  } finally {
    saving.value = false
  }
}

const PRICE_ROUNDING_OPTIONS = [
  { value: 0, label: 'Tidak dibulatkan' },
  { value: 100, label: 'Ke atas Rp 100' },
  { value: 500, label: 'Ke atas Rp 500' },
  { value: 1000, label: 'Ke atas Rp 1.000' },
  { value: 5000, label: 'Ke atas Rp 5.000' }
]
const previewCost = 100000
const marginSale = computed(() => suggestedSalePrice(previewCost, form.value.defaultMarginPercent, 0))
const previewSale = computed(() =>
  suggestedSalePrice(previewCost, form.value.defaultMarginPercent, form.value.salePriceRounding)
)

const { data: minioStatus, refresh: refreshMinio, status: minioFetchStatus } = await useFetch(
  '/api/system/minio-status',
  { immediate: !isTechnician.value }
)
const minio = computed(() => {
  const m = minioStatus.value
  if (!m) return { label: 'Memeriksa…', badge: 'bg-ink-100 text-ink-600', status: 'Memeriksa' }
  if (!m.reachable) return { label: 'MinIO tidak terhubung', badge: 'bg-red-100 text-red-700', status: 'Terputus' }
  if (!m.bucketExists) return { label: 'MinIO tersambung', note: 'Bucket dibuat otomatis saat unggahan pertama', badge: 'bg-amber-100 text-amber-700', status: 'Bucket belum ada' }
  return { label: 'MinIO tersambung', note: `${formatNumber(m.fileCount || 0)} file, ${m.totalBytes ? formatBytes(m.totalBytes) : '0 MB'}`, badge: 'bg-green-100 text-green-700', status: 'Aktif' }
})

const erpForm = ref({
  erpSyncBaseUrl: settings.value?.erpSyncBaseUrl || '',
  erpSyncApiKey: ''
})
const erpSaving = ref(false)
const erpSyncing = ref(false)
const erpPreviewLoading = ref(false)
const erpTesting = ref(false)
const erpTest = ref(null)
const showErpSyncModal = ref(false)
const erpPreviewProjects = ref([])
const erpPreviewCompany = ref('')
const backingUp = ref(false)

watch(
  () => settings.value?.erpSyncBaseUrl,
  (url) => {
    if (url != null) erpForm.value.erpSyncBaseUrl = url || ''
  }
)

async function saveErp() {
  if (!isAdmin.value) return
  erpSaving.value = true
  try {
    const saved = await $fetch('/api/settings', {
      method: 'PUT',
      body: {
        ...form.value,
        erpSyncBaseUrl: erpForm.value.erpSyncBaseUrl,
        erpSyncApiKey: erpForm.value.erpSyncApiKey
      }
    })
    await refresh()
    Object.assign(form.value, settings.value, officialFormFields(settings.value))
    erpForm.value.erpSyncApiKey = ''
    useToast().success(saved.erpSyncApiKeySet ? 'Integrasi ERP tersimpan.' : 'Alamat tersimpan. Isi API key untuk menyinkronkan.')
    return true
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyimpan integrasi ERP')
    return false
  } finally {
    erpSaving.value = false
  }
}

async function testErp() {
  if (erpTesting.value) return
  erpTesting.value = true
  erpTest.value = null
  try {
    erpTest.value = await $fetch('/api/projects/test-erp', {
      method: 'POST',
      body: {
        erpSyncBaseUrl: erpForm.value.erpSyncBaseUrl,
        erpSyncApiKey: erpForm.value.erpSyncApiKey
      },
      timeout: 30000
    })
    useToast().success('Koneksi ERP berhasil.')
  } catch (e) {
    erpTest.value = { ok: false, error: e.data?.statusMessage || 'Gagal menghubungi ERP' }
    useToast().error(erpTest.value.error)
  } finally {
    erpTesting.value = false
  }
}

async function syncErpProjects() {
  if (erpSyncing.value || erpPreviewLoading.value) return
  erpPreviewLoading.value = true
  try {
    if (erpForm.value.erpSyncBaseUrl !== (settings.value?.erpSyncBaseUrl || '') || erpForm.value.erpSyncApiKey) {
      const saved = await saveErp()
      if (!saved) return
    }
    const preview = await $fetch('/api/projects/preview-erp', {
      method: 'POST',
      body: {
        erpSyncBaseUrl: erpForm.value.erpSyncBaseUrl,
        erpSyncApiKey: erpForm.value.erpSyncApiKey
      },
      timeout: 120000
    })
    if (!preview.projects?.length) {
      useToast().info('Tidak ada proyek selesai di ERP untuk disinkronkan.')
      return
    }
    erpPreviewProjects.value = preview.projects
    erpPreviewCompany.value = preview.companyName || ''
    showErpSyncModal.value = true
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal mengambil daftar proyek dari ERP')
  } finally {
    erpPreviewLoading.value = false
  }
}

async function downloadDbBackup() {
  if (backingUp.value) return
  backingUp.value = true
  try {
    const res = await fetch('/api/system/db-backup', { credentials: 'include' })
    if (!res.ok) {
      const data = await res.json().catch(() => null)
      throw new Error(data?.statusMessage || data?.message || 'Gagal membuat cadangan')
    }
    const blob = await res.blob()
    const match = /filename="([^"]+)"/.exec(res.headers.get('content-disposition') || '')
    const name = match?.[1] || `ocncctv-${new Date().toISOString().slice(0, 10).replaceAll('-', '')}.sql`
    const url = URL.createObjectURL(blob)
    const a = document.createElement('a')
    a.href = url
    a.download = name
    document.body.appendChild(a)
    a.click()
    a.remove()
    URL.revokeObjectURL(url)
    useToast().success(`${name} diunduh.`)
  } catch (e) {
    useToast().error(e.message || 'Gagal membuat cadangan')
  } finally {
    backingUp.value = false
  }
}

async function confirmErpSync(projectIds) {
  if (erpSyncing.value || !projectIds?.length) return
  erpSyncing.value = true
  try {
    const data = await $fetch('/api/projects/sync-erp', {
      method: 'POST',
      body: { projectIds },
      timeout: 120000
    })
    showErpSyncModal.value = false
    await refresh()
    useToast().success(data.message || 'Sinkronisasi ERP selesai.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyinkronkan proyek dari ERP')
  } finally {
    erpSyncing.value = false
  }
}
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <div class="flex items-center justify-between gap-3">
      <h1 class="page-title">Pengaturan</h1>
      <button v-if="isAdmin && formTabs.has(tab)" type="submit" form="settings-form" class="btn-primary" :disabled="saving"><CheckIcon />{{ saving ? 'Menyimpan…' : 'Simpan' }}</button>
      <button v-else-if="tab === 'user'" type="button" class="btn-primary" @click="usersRef?.openAdd()"><PlusIcon />Tambah<span class="max-sm:hidden -ml-1">user</span></button>
    </div>
    <div ref="tabBar" class="tab-bar relative" role="group" aria-label="Bagian pengaturan">
      <button v-for="t in tabs" :key="t.id" type="button" class="tab" :class="tab === t.id ? 'tab--active' : ''" :aria-pressed="tab === t.id" @click="tab = t.id">{{ t.label }}</button>
    </div>
    <p v-if="!isAdmin && formTabs.has(tab)" class="note-box bg-accent-100 text-accent-700">Hanya admin yang bisa mengubah pengaturan usaha.</p>

    <form v-if="formTabs.has(tab)" id="settings-form" class="set-form" :class="tab === 'hpp' ? 'set-form--even' : ''" @submit.prevent="save">
      <template v-if="tab === 'umum'">
        <section class="set-card">
          <h2 class="panel-title">Data usaha</h2>
          <div class="grid gap-3 sm:grid-cols-2">
            <div><label class="label" for="set-name">Nama usaha</label><input id="set-name" v-model="form.invoiceBusinessName" class="input" :disabled="!isAdmin" placeholder="OCN" /></div>
            <div><label class="label" for="set-phone">Telepon atau WhatsApp</label><input id="set-phone" v-model="form.invoicePhone" class="input" :disabled="!isAdmin" inputmode="tel" placeholder="Opsional" /></div>
          </div>
          <div><label class="label" for="set-address">Alamat</label><textarea id="set-address" v-model="form.invoiceAddress" class="input" rows="2" :disabled="!isAdmin" placeholder="Opsional" /></div>
          <p class="text-xs text-ink-500">Dipakai di kop invoice, penawaran, dan kwitansi.</p>
        </section>
        <div class="space-y-3 md:space-y-4">
          <section class="set-card">
            <h2 class="panel-title">Tema</h2>
            <ThemePicker />
            <p class="text-xs text-ink-500">Berlaku di perangkat ini. Dokumen dan halaman pelanggan selalu terang.</p>
          </section>
          <NotificationSettings v-if="!isTechnician" />
          <section v-if="isAdmin" class="set-card">
            <h2 class="panel-title">Cadangan database</h2>
            <p class="text-sm text-ink-500">Unduh salinan seluruh data dalam satu file SQL. Simpan di tempat lain untuk berjaga-jaga.</p>
            <button type="button" class="btn-secondary" :disabled="backingUp" @click="downloadDbBackup"><ArrowDownTrayIcon />{{ backingUp ? 'Menyiapkan…' : 'Unduh cadangan' }}</button>
          </section>
        </div>
      </template>

      <template v-else-if="tab === 'invoice'">
        <div class="space-y-3 md:space-y-4">
          <section class="set-card">
            <h2 class="panel-title">Isi dokumen</h2>
            <div class="grid gap-3 sm:grid-cols-2">
              <div><label class="label" for="set-signer">Penanda tangan</label><input id="set-signer" v-model="form.quoteOfficialSigner" class="input" :disabled="!isAdmin" placeholder="Kosong berarti nama usaha" /></div>
              <div><label class="label" for="set-city">Kota di kwitansi</label><input id="set-city" v-model="form.receiptCity" class="input" :disabled="!isAdmin" maxlength="80" placeholder="Denpasar" /></div>
            </div>
            <div><label class="label" for="set-inv-foot">Catatan kaki invoice</label><textarea id="set-inv-foot" v-model="form.invoiceFooter" class="input" rows="4" :disabled="!isAdmin" placeholder="Terima kasih telah berbelanja.&#10;Bank Contoh 000 000 0000 a.n. OCN" /><p class="hint">Tampil di bawah total. Bisa beberapa baris, misalnya rekening atau syarat pembayaran.</p></div>
            <div><label class="label" for="set-rab-foot">Catatan kaki penawaran</label><textarea id="set-rab-foot" v-model="form.rabFooter" class="input" rows="4" :disabled="!isAdmin" placeholder="Terima kasih atas kepercayaannya.&#10;Penawaran berlaku 14 hari." /><p class="hint">Hanya di tampilan Ringkas. Boleh kosong.</p></div>
          </section>
          <section class="set-card">
            <div><h2 class="panel-title">Surat penawaran resmi</h2><p class="mt-0.5 text-sm text-ink-500">Isian otomatis yang bisa dipakai: {{ quotePlaceholders.join(', ') }}</p></div>
            <div><label class="label" for="set-q-title">Judul dokumen</label><input id="set-q-title" v-model="form.quoteOfficialTitle" class="input" :disabled="!isAdmin" :placeholder="QUOTE_OFFICIAL_DEFAULTS.title" /></div>
            <div><label class="label" for="set-q-greet">Sapaan</label><input id="set-q-greet" v-model="form.quoteOfficialGreeting" class="input" :disabled="!isAdmin" :placeholder="QUOTE_OFFICIAL_DEFAULTS.greeting" /></div>
            <div><label class="label" for="set-q-intro">Kalimat pembuka</label><textarea id="set-q-intro" v-model="form.quoteOfficialIntro" class="input" rows="3" :disabled="!isAdmin" :placeholder="QUOTE_OFFICIAL_DEFAULTS.intro" /></div>
            <div><label class="label" for="set-q-terms">Syarat</label><textarea id="set-q-terms" v-model="form.quoteOfficialTerms" class="input" rows="4" :disabled="!isAdmin" :placeholder="QUOTE_OFFICIAL_DEFAULTS.terms" /><p class="hint">Satu baris jadi satu poin. Catatan RAB ditambahkan otomatis di bawahnya.</p></div>
            <div><label class="label" for="set-q-close">Kalimat penutup</label><textarea id="set-q-close" v-model="form.quoteOfficialClosing" class="input" rows="3" :disabled="!isAdmin" :placeholder="QUOTE_OFFICIAL_DEFAULTS.closing" /></div>
            <div class="grid gap-3 sm:grid-cols-2">
              <div><label class="label" for="set-q-off">Salam penutup</label><input id="set-q-off" v-model="form.quoteOfficialSignOff" class="input" :disabled="!isAdmin" :placeholder="QUOTE_OFFICIAL_DEFAULTS.signOff" /></div>
              <div><label class="label" for="set-q-hint">Teks di bawah tanda tangan</label><input id="set-q-hint" v-model="form.quoteOfficialSignHint" class="input" :disabled="!isAdmin" :placeholder="QUOTE_OFFICIAL_DEFAULTS.signHint" /></div>
            </div>
          </section>
          <section class="set-card">
            <div><h2 class="panel-title">Serah terima akses</h2><p class="mt-0.5 text-sm text-ink-500">Dipakai saat menyerahkan password perangkat ke pelanggan.</p></div>
            <div><label class="label" for="set-acc-text">Pernyataan pelanggan</label><textarea id="set-acc-text" v-model="form.accessStatements" class="input" rows="5" :disabled="!isAdmin" :placeholder="DEFAULT_STATEMENTS.join('\n')" /><p class="hint">Satu baris jadi satu pernyataan. Baris soal menyimpan salinan menyesuaikan pilihan saat diserahkan.</p></div>
            <div class="grid gap-3 sm:grid-cols-2">
              <div><label class="label">Masa berlaku tautan</label><AppSelect v-model="form.accessLinkDays" :disabled="!isAdmin" :options="[1, 3, 7, 14, 30].map((n) => ({ value: n, label: `${n} hari` }))" /></div>
              <div><label class="label">Password tertutup lagi setelah</label><AppSelect v-model="form.accessHideSeconds" :disabled="!isAdmin" :options="[15, 30, 60, 120].map((n) => ({ value: n, label: `${n} detik` }))" /></div>
            </div>
          </section>
        </div>
        <div class="space-y-3 md:space-y-4">
          <section class="set-card">
            <h2 class="panel-title">Desain dokumen</h2>
            <div class="tab-bar" role="group" aria-label="Desain dokumen">
              <button v-for="d in DOC_DESIGNS" :key="d" type="button" class="tab disabled:opacity-60" :class="form.docDesign === d ? 'tab--active' : ''" :aria-pressed="form.docDesign === d" :disabled="!isAdmin" @click="form.docDesign = d">{{ docDesignLabel[d] }}</button>
            </div>
            <p class="hint">Untuk kwitansi, invoice, dan penawaran di web dan PDF, termasuk yang sudah terbit dan tautan pelanggan. Legacy memakai pita gelap dan cap.</p>
          </section>
          <section class="set-card">
            <h2 class="panel-title">Tampilan bawaan</h2>
            <div class="tab-bar" role="group" aria-label="Tampilan bawaan dokumen">
              <button v-for="s in QUOTE_STYLES" :key="s" type="button" class="tab disabled:opacity-60" :class="form.docStyle === s ? 'tab--active' : ''" :aria-pressed="form.docStyle === s" :disabled="!isAdmin" @click="form.docStyle = s">{{ quoteStyleLabel[s] }}</button>
            </div>
            <p class="hint">Untuk invoice dan penawaran. Tetap bisa diganti per dokumen.</p>
          </section>
          <section class="set-card">
            <h2 class="panel-title">Tautan publik</h2>
            <div>
              <label class="label" for="set-ttl">Masa berlaku</label>
              <label class="unit-input"><input id="set-ttl" v-model.number="form.invoiceShareTtlDays" type="number" min="1" max="365" required :disabled="!isAdmin" /><span>hari</span></label>
              <p class="hint">Untuk tautan invoice dan penawaran yang dibuat setelah ini. Tautan lama tidak berubah.</p>
            </div>
          </section>
          <section class="set-card">
            <h2 class="panel-title">Pratinjau kaki dokumen</h2>
            <div v-for="d in [['Invoice', form.invoiceFooter || 'Terima kasih telah berbelanja.'], ['Penawaran', form.rabFooter]]" :key="d[0]" class="rounded-panel bg-ink-50 p-4 text-sm">
              <p class="text-xs text-ink-500">{{ d[0] }}</p>
              <p class="mt-1 whitespace-pre-line break-words">{{ d[1] || 'Tanpa catatan kaki' }}</p>
              <p class="mt-2 text-xs text-ink-500 whitespace-pre-line break-words">{{ [form.invoiceBusinessName || 'OCN', form.invoiceAddress, form.invoicePhone].filter(Boolean).join('\n') }}</p>
            </div>
          </section>
        </div>
      </template>

      <template v-else>
        <section class="set-card">
          <h2 class="panel-title">Harga jual otomatis</h2>
          <div class="grid gap-3 sm:grid-cols-2">
            <div><label class="label" for="set-margin">Target margin</label><label class="unit-input"><input id="set-margin" v-model.number="form.defaultMarginPercent" type="number" min="0" max="95" required :disabled="!isAdmin" /><span>%</span></label></div>
            <div><label class="label">Pembulatan</label><AppSelect v-model="form.salePriceRounding" :options="PRICE_ROUNDING_OPTIONS" :disabled="!isAdmin" /></div>
          </div>
          <p class="text-xs text-ink-500">Dipakai saat barang katalog masuk ke RAB. Dibulatkan ke atas supaya margin tidak turun.</p>
          <dl class="sum-box">
            <div><dt>Contoh modal</dt><dd>{{ formatIDR(previewCost) }}</dd></div>
            <div><dt>Dengan margin {{ form.defaultMarginPercent || 0 }}%</dt><dd>{{ formatIDR(marginSale) }}</dd></div>
            <div><dt>Harga jual</dt><dd>{{ formatIDR(previewSale) }}</dd></div>
          </dl>
        </section>
        <section class="set-card">
          <h2 class="panel-title">Proyek sistem</h2>
          <div class="grid gap-3 sm:grid-cols-2">
            <div><label class="label">Pembulatan harga modul</label><AppSelect v-model="form.systemSubtotalRounding" :options="SUBTOTAL_ROUNDING_OPTIONS.map((opt) => ({ value: opt, label: opt ? `Ke atas ${formatIDR(opt)}` : 'Tidak dibulatkan' }))" :disabled="!isAdmin" /></div>
            <div><label class="label" for="set-hours">Jam kerja per hari</label><label class="unit-input"><input id="set-hours" v-model.number="form.systemHoursPerDay" type="number" min="1" max="24" :disabled="!isAdmin" /><span>jam</span></label></div>
          </div>
          <p class="text-xs text-ink-500">Harga modul dihitung per hari kerja. Jam kerja hanya dipakai untuk perkiraan waktu.</p>
        </section>
      </template>
    </form>

    <SystemRoleRates v-if="tab === 'hpp'" :editable="isAdmin" />
    <SettingsUsers v-else-if="tab === 'user'" ref="usersRef" />
    <SettingsAuditLog v-else-if="tab === 'audit'" />
    <SettingsAppReleases v-else-if="tab === 'aplikasi' && !isTechnician" />
    <template v-else-if="tab === 'integrasi' && !isTechnician">
      <div class="grid grid-cols-1 items-start gap-3 md:gap-4 lg:grid-cols-2">
        <SettingsClaude />
        <div class="space-y-3 md:space-y-4 min-w-0">
          <section class="set-card">
            <div class="flex items-baseline justify-between gap-3"><h2 class="panel-title">Penyimpanan file</h2><button type="button" class="link-action" :disabled="minioFetchStatus === 'pending'" @click="refreshMinio()">{{ minioFetchStatus === 'pending' ? 'Mengecek…' : 'Cek ulang' }}</button></div>
            <div class="flex items-start justify-between gap-3">
              <div class="min-w-0"><p class="text-sm font-semibold">{{ minio.label }}</p><p v-if="minio.note" class="text-xs text-ink-500">{{ minio.note }}</p></div>
              <span class="badge shrink-0" :class="minio.badge">{{ minio.status }}</span>
            </div>
            <p v-if="minioStatus?.error" class="text-sm text-red-600 break-words">{{ minioStatus.error }}</p>
            <p v-if="minioStatus" class="text-xs text-ink-500 break-words">Bucket {{ minioStatus.bucket }} di {{ minioStatus.endpoint }}{{ minioStatus.latencyMs != null ? `, jawaban ${minioStatus.latencyMs} ms` : '' }}. Kredensial diatur di server.</p>
          </section>

          <form class="set-card" @submit.prevent="saveErp">
            <div class="flex items-center justify-between gap-3"><h2 class="panel-title">ERP</h2><span class="badge" :class="settings?.erpSyncApiKeySet ? 'bg-green-100 text-green-700' : 'bg-ink-100 text-ink-600'">{{ settings?.erpSyncApiKeySet ? 'Tersimpan' : 'Belum diatur' }}</span></div>
            <div class="grid gap-3 sm:grid-cols-2">
              <div><label class="label" for="erp-url">Alamat ERP</label><input id="erp-url" v-model="erpForm.erpSyncBaseUrl" class="input" :disabled="!isAdmin" placeholder="https://erp.contoh.id" autocomplete="off" /></div>
              <div><label class="label" for="erp-key">API key</label><input id="erp-key" v-model="erpForm.erpSyncApiKey" class="input" type="password" :disabled="!isAdmin" :placeholder="settings?.erpSyncApiKeyHint || 'OCN_CCTV_API_KEY di ERP'" autocomplete="new-password" /></div>
            </div>
            <p class="text-xs text-ink-500">Mengambil proyek selesai tahun 2026 beserta item, upah, dan nilainya. Proyek masuk dengan status Pending.{{ settings?.erpSyncLastAt ? ` Terakhir disinkronkan ${formatDate(settings.erpSyncLastAt)}.` : '' }}</p>
            <p v-if="erpTest" class="note-box" :class="erpTest.ok ? 'bg-green-100 text-green-700' : 'bg-red-100 text-red-700'" role="status">{{ erpTest.ok ? ['ERP terhubung', erpTest.companyName, `${erpTest.totalProjects ?? erpTest.pageProjects} proyek`, `jawaban ${erpTest.latencyMs} ms`].filter(Boolean).join(', ') : erpTest.error }}</p>
            <div v-if="isAdmin" class="flex flex-wrap gap-2">
              <button type="button" class="btn-primary" :disabled="erpSyncing || erpPreviewLoading || erpSaving || erpTesting" @click="syncErpProjects"><ArrowPathIcon :class="erpSyncing || erpPreviewLoading ? 'animate-spin' : ''" />{{ erpPreviewLoading ? 'Memuat…' : erpSyncing ? 'Menyinkronkan…' : 'Sinkronkan' }}</button>
              <button type="button" class="btn-secondary" :disabled="erpTesting || erpSaving" @click="testErp">{{ erpTesting ? 'Mengecek…' : 'Tes koneksi' }}</button>
              <button type="submit" class="btn-secondary" :disabled="erpSaving">{{ erpSaving ? 'Menyimpan…' : 'Simpan' }}</button>
            </div>
            <p v-else class="text-sm text-ink-500">Hanya admin yang bisa mengubah integrasi ERP.</p>
          </form>
        </div>
      </div>
      <SettingsCoolify v-if="isAdmin" :settings="settings" />
    </template>

    <ErpSyncProjectPickerModal
      v-if="showErpSyncModal"
      :projects="erpPreviewProjects"
      :company-name="erpPreviewCompany"
      :syncing="erpSyncing"
      @close="showErpSyncModal = false"
      @sync="confirmErpSync"
    />
  </div>
</template>

<style scoped>
.set-form { @apply grid grid-cols-1 items-start gap-3 md:gap-4 lg:grid-cols-[minmax(0,1fr)_20rem]; }
.set-form--even { @apply lg:grid-cols-2; }
.hint { @apply mt-1 text-xs text-ink-500; }
</style>
