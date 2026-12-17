<script setup>
import { CheckIcon, ArrowDownTrayIcon, ArrowPathIcon } from '@heroicons/vue/24/outline'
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
  defaultMarginPercent: 40,
  salePriceRounding: 500,
  systemSubtotalRounding: 0,
  systemHoursPerDay: 8,
  ...settings.value,
  ...officialFormFields(settings.value)
})
const savedMsg = ref('')
const isAdmin = computed(() => useState('authUser').value?.role === 'admin')
const isTechnician = computed(() => useState('authUser').value?.role === 'technician')

const tabs = computed(() => {
  if (isTechnician.value) return [{ id: 'tampilan', label: 'Tampilan' }]
  const list = [
    { id: 'umum', label: 'Umum' },
    { id: 'tampilan', label: 'Tampilan' },
    { id: 'integrasi', label: 'Integrasi' },
    { id: 'invoice', label: 'Dokumen' },
    { id: 'hpp', label: 'Harga' },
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
    const id = String(route.query.tab || (isTechnician.value ? 'tampilan' : 'umum'))
    return tabs.value.some((t) => t.id === id) ? id : isTechnician.value ? 'tampilan' : 'umum'
  },
  set(id) {
    router.replace({ query: { ...route.query, tab: id } })
  }
})

async function save() {
  await $fetch('/api/settings', { method: 'PUT', body: form.value })
  await refresh()
  Object.assign(form.value, settings.value, officialFormFields(settings.value))
  savedMsg.value = 'Pengaturan tersimpan.'
  setTimeout(() => (savedMsg.value = ''), 3000)
}

const PRICE_ROUNDING_OPTIONS = [
  { value: 0, label: 'Tidak dibulatkan' },
  { value: 100, label: 'Rp 100' },
  { value: 500, label: 'Rp 500' },
  { value: 1000, label: 'Rp 1.000' },
  { value: 5000, label: 'Rp 5.000' }
]
const previewCost = 100000
const previewSale = computed(() =>
  suggestedSalePrice(previewCost, form.value.defaultMarginPercent, form.value.salePriceRounding)
)

const { data: minioStatus, refresh: refreshMinio, status: minioFetchStatus } = await useFetch(
  '/api/system/minio-status',
  { immediate: !isTechnician.value }
)
const minioStatusLabel = computed(() => {
  if (!minioStatus.value) return 'Memeriksa…'
  if (!minioStatus.value.reachable) return 'Tidak terhubung'
  if (!minioStatus.value.bucketExists) return 'Terhubung — bucket belum dibuat (otomatis saat upload pertama)'
  return 'Terhubung & siap'
})
function formatBytes(bytes) {
  const n = Number(bytes) || 0
  if (n >= 1024 * 1024) return (n / 1024 / 1024).toFixed(1) + ' MB'
  if (n >= 1024) return (n / 1024).toFixed(0) + ' KB'
  return n + ' B'
}

const erpForm = ref({
  erpSyncBaseUrl: settings.value?.erpSyncBaseUrl || '',
  erpSyncApiKey: ''
})
const erpSaving = ref(false)
const erpSyncing = ref(false)
const erpPreviewLoading = ref(false)
const erpTesting = ref(false)
const erpMsg = ref('')
const erpTest = ref(null)
const showErpSyncModal = ref(false)
const erpPreviewProjects = ref([])
const erpPreviewCompany = ref('')
const backingUp = ref(false)
const backupMsg = ref('')
const backupError = ref('')

watch(
  () => settings.value?.erpSyncBaseUrl,
  (url) => {
    if (url != null) erpForm.value.erpSyncBaseUrl = url || ''
  }
)

async function saveErp() {
  if (!isAdmin.value) return
  erpSaving.value = true
  erpMsg.value = ''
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
    erpMsg.value = saved.erpSyncApiKeySet ? 'Integrasi ERP tersimpan.' : 'URL tersimpan. Isi API key untuk sync.'
    setTimeout(() => (erpMsg.value = ''), 3000)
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
      useToast().info('Tidak ada proyek selesai di ERP untuk di-sync.')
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
  backupMsg.value = ''
  backupError.value = ''
  try {
    const res = await fetch('/api/system/db-backup', { credentials: 'include' })
    if (!res.ok) {
      const data = await res.json().catch(() => null)
      throw new Error(data?.statusMessage || data?.message || 'Gagal membuat backup')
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
    backupMsg.value = `Diunduh ${name}`
    useToast().success('Backup database diunduh.')
  } catch (e) {
    backupError.value = e.message || 'Gagal membuat backup'
    useToast().error(backupError.value)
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
    useToast().success(data.message || 'Sync ERP selesai.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal sync proyek dari ERP')
  } finally {
    erpSyncing.value = false
  }
}
</script>

<template>
  <div class="space-y-4" :class="tab === 'user' || tab === 'audit' ? 'max-w-5xl' : 'max-w-3xl'">
    <h1 class="text-xl font-bold">Pengaturan</h1>
    <p v-if="!isAdmin && !isTechnician && tab !== 'tampilan'" class="text-xs text-ink-500">Read-only — hanya admin yang bisa mengubah pengaturan usaha. Tema dapat diubah di tab Tampilan.</p>

    <div class="settings-tabs flex gap-1 overflow-x-auto no-scrollbar border-b border-ink-200 -mb-px">
      <button
        v-for="t in tabs"
        :key="t.id"
        type="button"
        class="shrink-0 px-3 py-2 text-sm font-medium border-b-2 -mb-px transition-colors"
        :class="tab === t.id ? 'border-accent-500 text-accent-700' : 'border-transparent text-ink-500 hover:text-ink-800'"
        :aria-pressed="tab === t.id"
        @click="tab = t.id"
      >
        {{ t.label }}
      </button>
    </div>

    <SettingsAppearance v-if="tab === 'tampilan'" />
    <NotificationSettings v-if="tab === 'umum' && !isTechnician" />

    <form v-if="formTabs.has(tab)" class="panel p-4 space-y-4" @submit.prevent="save">
      <template v-if="tab === 'umum'">
        <p class="text-xs text-ink-500">Identitas usaha dipakai di invoice dan tampilan internal.</p>
        <div>
          <label class="label">Nama usaha</label>
          <input v-model="form.invoiceBusinessName" class="input" :disabled="!isAdmin" placeholder="OCN" />
        </div>
        <div>
          <label class="label">Alamat</label>
          <textarea v-model="form.invoiceAddress" class="input min-h-[4.5rem]" :disabled="!isAdmin" placeholder="opsional" />
        </div>
        <div>
          <label class="label">Telepon / WhatsApp</label>
          <input v-model="form.invoicePhone" class="input" :disabled="!isAdmin" placeholder="opsional" />
        </div>
      </template>

      <template v-else-if="tab === 'invoice'">
        <p class="text-xs text-ink-500">
          Kop memakai nama, alamat, dan telepon dari tab Umum. Catatan kaki bisa berbeda untuk invoice dan penawaran RAB.
        </p>
        <div>
          <label class="label">Catatan kaki invoice</label>
          <textarea
            v-model="form.invoiceFooter"
            class="input min-h-[7rem]"
            rows="5"
            :disabled="!isAdmin"
            placeholder="Terima kasih telah berbelanja.&#10;BCA 1234567890 a.n. OCN"
          ></textarea>
          <p class="text-xs text-ink-500 mt-1">Tampil di bawah total invoice. Bisa beberapa baris — rekening, QRIS, atau syarat pembayaran.</p>
        </div>
        <div>
          <label class="label">Catatan kaki penawaran RAB</label>
          <textarea
            v-model="form.rabFooter"
            class="input min-h-[7rem]"
            rows="5"
            :disabled="!isAdmin"
            placeholder="Terima kasih atas kepercayaannya.&#10;Penawaran berlaku 14 hari."
          ></textarea>
          <p class="text-xs text-ink-500 mt-1">Opsional. Tampil di tampilan Ringkas. Kosong = tidak ditampilkan.</p>
        </div>
        <div>
          <label class="label">Kota pada kwitansi</label>
          <input v-model="form.receiptCity" class="input" :disabled="!isAdmin" maxlength="80" placeholder="Denpasar" />
          <p class="text-xs text-ink-500 mt-1">Tampil di atas tanda tangan kwitansi DP &amp; pelunasan. Kosong = Denpasar.</p>
        </div>

        <div class="border-t border-ink-100 pt-4 space-y-3">
          <div>
            <div class="text-sm font-semibold text-ink-800">Penawaran resmi</div>
            <p class="text-xs text-ink-500 mt-0.5">
              Teks surat pada tampilan Resmi. Placeholder:
              <span v-for="(token, i) in quotePlaceholders" :key="token">
                <span class="font-mono">{{ token }}</span><span v-if="i < quotePlaceholders.length - 1">, </span>
              </span>.
            </p>
          </div>
          <div>
            <label class="label">Judul dokumen</label>
            <input v-model="form.quoteOfficialTitle" class="input" :disabled="!isAdmin" :placeholder="QUOTE_OFFICIAL_DEFAULTS.title" />
          </div>
          <div>
            <label class="label">Sapaan</label>
            <input v-model="form.quoteOfficialGreeting" class="input" :disabled="!isAdmin" :placeholder="QUOTE_OFFICIAL_DEFAULTS.greeting" />
          </div>
          <div>
            <label class="label">Kalimat pembuka</label>
            <textarea
              v-model="form.quoteOfficialIntro"
              class="input min-h-[4.5rem]"
              rows="3"
              :disabled="!isAdmin"
              :placeholder="QUOTE_OFFICIAL_DEFAULTS.intro"
            />
          </div>
          <div>
            <label class="label">Keterangan / syarat</label>
            <textarea
              v-model="form.quoteOfficialTerms"
              class="input min-h-[5.5rem]"
              rows="4"
              :disabled="!isAdmin"
              :placeholder="QUOTE_OFFICIAL_DEFAULTS.terms"
            />
            <p class="text-xs text-ink-500 mt-1">Satu baris = satu poin. Catatan RAB tetap ditambahkan otomatis di bawahnya.</p>
          </div>
          <div>
            <label class="label">Kalimat penutup</label>
            <textarea
              v-model="form.quoteOfficialClosing"
              class="input min-h-[4.5rem]"
              rows="3"
              :disabled="!isAdmin"
              :placeholder="QUOTE_OFFICIAL_DEFAULTS.closing"
            />
          </div>
          <div class="grid grid-cols-1 sm:grid-cols-2 gap-3">
            <div>
              <label class="label">Salam penutup</label>
              <input v-model="form.quoteOfficialSignOff" class="input" :disabled="!isAdmin" :placeholder="QUOTE_OFFICIAL_DEFAULTS.signOff" />
            </div>
            <div>
              <label class="label">Nama penandatangan</label>
              <input v-model="form.quoteOfficialSigner" class="input" :disabled="!isAdmin" placeholder="kosong = nama usaha" />
            </div>
          </div>
          <div>
            <label class="label">Teks di bawah tanda tangan</label>
            <input v-model="form.quoteOfficialSignHint" class="input" :disabled="!isAdmin" :placeholder="QUOTE_OFFICIAL_DEFAULTS.signHint" />
          </div>
        </div>

        <div>
          <label class="label">Umur tautan bagikan (hari)</label>
          <input
            v-model.number="form.invoiceShareTtlDays"
            type="number"
            min="1"
            max="365"
            class="input-num"
            :disabled="!isAdmin"
          />
          <p class="text-xs text-ink-500 mt-1">
            Tautan publik invoice dan penawaran RAB dari tombol Bagikan berlaku selama ini (1–365 hari). Tautan yang sudah dibuat tidak berubah umurnya.
          </p>
        </div>
        <div class="grid grid-cols-1 sm:grid-cols-2 gap-3">
          <div class="rounded-panel border border-ink-200 bg-ink-50 p-3 text-sm space-y-1">
            <div class="text-[10px] uppercase font-semibold tracking-wide text-ink-400">Pratinjau invoice</div>
            <div class="font-semibold">{{ form.invoiceBusinessName || 'OCN' }}</div>
            <div v-if="form.invoiceAddress" class="text-ink-600 whitespace-pre-line text-xs">{{ form.invoiceAddress }}</div>
            <div v-if="form.invoicePhone" class="text-ink-600 text-xs">{{ form.invoicePhone }}</div>
            <div class="text-ink-500 text-xs pt-2 whitespace-pre-line">{{ form.invoiceFooter || 'Terima kasih telah berbelanja.' }}</div>
          </div>
          <div class="rounded-panel border border-ink-200 bg-ink-50 p-3 text-sm space-y-1">
            <div class="text-[10px] uppercase font-semibold tracking-wide text-ink-400">Pratinjau penawaran RAB</div>
            <div class="font-semibold">{{ form.invoiceBusinessName || 'OCN' }}</div>
            <div v-if="form.invoiceAddress" class="text-ink-600 whitespace-pre-line text-xs">{{ form.invoiceAddress }}</div>
            <div v-if="form.invoicePhone" class="text-ink-600 text-xs">{{ form.invoicePhone }}</div>
            <div class="text-ink-500 text-xs pt-2 whitespace-pre-line">{{ form.rabFooter || '—' }}</div>
          </div>
        </div>
      </template>

      <template v-else-if="tab === 'hpp'">
        <p class="text-xs text-ink-500">
          Dipakai saat menambah barang katalog ke RAB: harga jual diisi dari modal + margin, lalu dibulatkan.
        </p>
        <div>
          <label class="label">Target margin default (%)</label>
          <input
            v-model.number="form.defaultMarginPercent"
            type="number"
            min="0"
            max="95"
            class="input-num"
            required
            :disabled="!isAdmin"
          />
          <p class="text-xs text-ink-500 mt-1">Harga jual = modal ÷ (1 − margin). Contoh 40% dari modal Rp 100.000 → Rp 166.667 sebelum pembulatan.</p>
        </div>
        <div>
          <label class="label">Pembulatan harga jual</label>
          <select v-model.number="form.salePriceRounding" class="input" :disabled="!isAdmin">
            <option v-for="opt in PRICE_ROUNDING_OPTIONS" :key="opt.value" :value="opt.value">{{ opt.label }}</option>
          </select>
          <p class="text-xs text-ink-500 mt-1">Dibulatkan ke atas agar margin tidak turun di bawah target.</p>
        </div>
        <div class="rounded-panel border border-ink-200 bg-ink-50 p-3 text-sm space-y-1">
          <div class="text-[10px] uppercase font-semibold tracking-wide text-ink-400">Contoh</div>
          <div class="flex justify-between gap-2">
            <span class="text-ink-500">Modal</span>
            <span class="font-mono">{{ formatIDR(previewCost) }}</span>
          </div>
          <div class="flex justify-between gap-2">
            <span class="text-ink-500">Harga jual saran</span>
            <span class="font-mono font-semibold">{{ formatIDR(previewSale) }}</span>
          </div>
        </div>
        <div class="border-t border-ink-100 pt-4 space-y-3">
          <div class="text-sm font-semibold text-ink-800">Proyek Sistem</div>
          <div class="grid grid-cols-1 sm:grid-cols-2 gap-3">
            <div>
              <label class="label">Pembulatan harga modul</label>
              <select v-model.number="form.systemSubtotalRounding" class="input" :disabled="!isAdmin">
                <option v-for="opt in SUBTOTAL_ROUNDING_OPTIONS" :key="opt" :value="opt">{{ opt ? `Ke atas ${formatIDR(opt)}` : 'Tidak dibulatkan' }}</option>
              </select>
            </div>
            <div>
              <label class="label">Jam kerja per hari</label>
              <input v-model.number="form.systemHoursPerDay" type="number" min="1" max="24" class="input-num" :disabled="!isAdmin" />
              <p class="text-xs text-ink-500 mt-1">Hanya informasi estimasi; harga dihitung per hari.</p>
            </div>
          </div>
        </div>
      </template>

      <div v-if="isAdmin" class="flex items-center gap-3 pt-1">
        <button type="submit" class="btn-primary"><CheckIcon class="w-4 h-4" />Simpan</button>
        <span v-if="savedMsg" class="text-sm text-green-600">{{ savedMsg }}</span>
      </div>
    </form>

    <SystemRoleRates v-if="tab === 'hpp'" :editable="isAdmin" />

    <div v-if="tab === 'umum' && isAdmin" class="panel">
      <div class="panel-header">
        <span class="panel-title">Backup database</span>
      </div>
      <div class="p-4 space-y-3">
        <p class="text-sm text-ink-500">
          Unduh salinan SQL dari database yang sedang dipakai. File ini untuk cadangan atau restore manual.
        </p>
        <div class="flex flex-wrap items-center gap-3">
          <button type="button" class="btn-primary" :disabled="backingUp" @click="downloadDbBackup">
            <ArrowDownTrayIcon class="w-4 h-4" :class="backingUp ? 'animate-pulse' : ''" />
            {{ backingUp ? 'Membuat dump…' : 'Unduh SQL dump' }}
          </button>
          <span v-if="backupMsg" class="text-sm text-green-600">{{ backupMsg }}</span>
        </div>
        <p v-if="backupError" class="text-sm text-red-600">{{ backupError }}</p>
      </div>
    </div>

    <div v-else-if="tab === 'user'">
      <SettingsUsers />
    </div>
    <div v-else-if="tab === 'audit'">
      <SettingsAuditLog />
    </div>
    <div v-else-if="tab === 'aplikasi' && !isTechnician">
      <SettingsAppReleases />
    </div>
    <div v-else-if="tab === 'integrasi' && !isTechnician" class="space-y-4">
      <div class="panel">
        <div class="panel-header">
          <span class="panel-title">MinIO (file 3D)</span>
          <button class="btn-secondary" :disabled="minioFetchStatus === 'pending'" @click="refreshMinio">
            <ArrowPathIcon class="w-3.5 h-3.5" />Cek ulang
          </button>
        </div>
        <div class="p-4 space-y-3">
          <div class="flex items-center gap-2">
            <span
              class="inline-block w-2.5 h-2.5 rounded-full shrink-0"
              :class="minioStatus?.reachable && minioStatus?.bucketExists ? 'bg-green-500' : minioStatus?.reachable ? 'bg-amber-500' : 'bg-red-500'"
            ></span>
            <span class="text-sm font-medium">{{ minioStatusLabel }}</span>
          </div>
          <dl class="grid grid-cols-2 gap-x-4 gap-y-2 text-sm">
            <div>
              <dt class="text-xs uppercase text-ink-500">Endpoint</dt>
              <dd class="font-mono break-all">{{ minioStatus?.endpoint }}{{ minioStatus?.useSSL ? ' (SSL)' : '' }}</dd>
            </div>
            <div>
              <dt class="text-xs uppercase text-ink-500">Bucket</dt>
              <dd class="font-mono">{{ minioStatus?.bucket }}</dd>
            </div>
            <div>
              <dt class="text-xs uppercase text-ink-500">Latency</dt>
              <dd class="font-mono">{{ minioStatus?.latencyMs ?? '-' }} ms</dd>
            </div>
            <div>
              <dt class="text-xs uppercase text-ink-500">File tersimpan</dt>
              <dd class="font-mono">{{ minioStatus?.fileCount ?? 0 }} file · {{ formatBytes(minioStatus?.totalBytes) }}</dd>
            </div>
          </dl>
          <p v-if="minioStatus?.error" class="text-sm text-red-600">{{ minioStatus.error }}</p>
          <p class="text-xs text-ink-400">Kredensial diatur lewat environment (`MINIO_*`).</p>
        </div>
      </div>

      <div class="panel">
        <div class="panel-header">
          <span class="panel-title">ERP OCN (proyek selesai)</span>
        </div>
        <div class="p-4 space-y-3">
          <p class="text-xs text-ink-500">
            Ambil proyek selesai tahun 2026 dari OC Networks (item, upah, nilai). Status di sini: <strong>Pending</strong> — diproses manual.
          </p>
          <div>
            <label class="label">URL ERP</label>
            <input
              v-model="erpForm.erpSyncBaseUrl"
              class="input"
              :disabled="!isAdmin"
              placeholder="http://localhost:8000"
              autocomplete="off"
            />
          </div>
          <div>
            <label class="label">API key</label>
            <input
              v-model="erpForm.erpSyncApiKey"
              class="input"
              type="password"
              :disabled="!isAdmin"
              :placeholder="settings?.erpSyncApiKeyHint || 'sama dengan OCN_CCTV_API_KEY di ERP'"
              autocomplete="new-password"
            />
            <p class="text-xs text-ink-400 mt-1">
              Key di ERP: `OCN_CCTV_API_KEY`. Usaha: `OCN_CCTV_COMPANY_NAME` (default OC Networks).
            </p>
          </div>
          <p v-if="settings?.erpSyncLastAt" class="text-xs text-ink-400">
            Terakhir sync {{ formatDate(settings.erpSyncLastAt) }}
          </p>
          <div v-if="erpTest" class="rounded-panel border p-3 text-sm space-y-1" :class="erpTest.ok ? 'border-green-200 bg-green-50' : 'border-red-200 bg-red-50'">
            <div class="flex items-center gap-2">
              <span
                class="inline-block w-2.5 h-2.5 rounded-full shrink-0"
                :class="erpTest.ok ? 'bg-green-500' : 'bg-red-500'"
              ></span>
              <span class="font-medium">{{ erpTest.ok ? 'ERP terhubung' : 'ERP tidak terhubung' }}</span>
            </div>
            <template v-if="erpTest.ok">
              <p v-if="erpTest.companyName" class="text-ink-600">Usaha: {{ erpTest.companyName }}</p>
              <p class="text-xs text-ink-500 font-mono">
                Halaman 1: {{ erpTest.pageProjects }} proyek
                <span v-if="erpTest.totalProjects != null"> · total {{ erpTest.totalProjects }}</span>
                · {{ erpTest.latencyMs }} ms
              </p>
            </template>
            <p v-else class="text-red-600 text-xs">{{ erpTest.error }}</p>
          </div>
          <div v-if="isAdmin" class="flex flex-wrap items-center gap-2 pt-1">
            <button type="button" class="btn-secondary" :disabled="erpSaving" @click="saveErp">
              <CheckIcon class="w-4 h-4" />{{ erpSaving ? 'Menyimpan…' : 'Simpan' }}
            </button>
            <button type="button" class="btn-secondary" :disabled="erpTesting || erpSaving" @click="testErp">
              <ArrowPathIcon class="w-4 h-4" :class="erpTesting ? 'animate-spin' : ''" />
              {{ erpTesting ? 'Mengecek…' : 'Test koneksi' }}
            </button>
            <button type="button" class="btn-primary" :disabled="erpSyncing || erpPreviewLoading || erpSaving || erpTesting" @click="syncErpProjects">
              <ArrowPathIcon class="w-4 h-4" :class="erpSyncing || erpPreviewLoading ? 'animate-spin' : ''" />
              {{ erpPreviewLoading ? 'Memuat…' : erpSyncing ? 'Sync…' : 'Sync sekarang' }}
            </button>
            <span v-if="erpMsg" class="text-sm text-green-600">{{ erpMsg }}</span>
          </div>
          <p v-else class="text-sm text-ink-500">Integrasi ERP hanya diubah oleh admin.</p>
        </div>
      </div>
    </div>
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
