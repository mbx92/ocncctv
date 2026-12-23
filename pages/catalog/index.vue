<script setup>
import { ArrowPathIcon, BuildingStorefrontIcon, MagnifyingGlassIcon } from '@heroicons/vue/24/outline'
import { copyText } from '~/composables/copyText.js'
import { relativeDay, shortDate } from '~/utils/dateText.js'
import { priceChange } from '~/utils/stockView.js'

const isAdmin = computed(() => useState('authUser').value?.role === 'admin')
const { data: meta, refresh: refreshMeta } = await useFetch('/api/catalog')

const sheets = computed(() => meta.value?.sheets || [])
const supplierName = computed(() => meta.value?.supplierName || 'Supplier')
const lastSyncedAt = ref(meta.value?.lastSyncedAt || null)
watch(
  () => meta.value?.lastSyncedAt,
  (v) => {
    if (v) lastSyncedAt.value = v
  }
)

const activeSheet = ref(sheets.value[0]?.key || '')
watch(sheets, (list) => {
  if (!activeSheet.value && list[0]?.key) activeSheet.value = list[0].key
})

const search = ref('')
const items = ref([])
const source = ref('database')
const loading = ref(false)
const syncing = ref(false)
const errorMsg = ref('')

const { purchaseTabs } = useStockSummary()
const today = todayStr()

const { page, pageSize, paged, total, totalPages, rangeStart, rangeEnd, reset } = usePagination(
  computed(() => items.value),
  15
)
watch(items, reset)

// "hari ini 07.00" atau "20 Des 07.00"
const syncText = computed(() => {
  const d = new Date(lastSyncedAt.value || '')
  if (Number.isNaN(d.getTime())) return 'belum pernah disinkronkan'
  const day = d.toLocaleDateString('en-CA')
  const rel = relativeDay(day, today)
  const time = d.toLocaleTimeString('id-ID', { hour: '2-digit', minute: '2-digit' })
  return `disinkronkan ${['hari ini', 'kemarin'].includes(rel) ? rel : shortDate(day, today)} ${time}`
})
const rollText = (item) => (item.metersPerRoll ? `per roll ${formatNumber(item.metersPerRoll)} m` : '')
const copyName = (item) => copyText(String(item.name || '').trim(), 'Nama barang disalin')

async function fetchItems() {
  if (!activeSheet.value) return
  loading.value = true
  errorMsg.value = ''
  try {
    const data = await $fetch(`/api/catalog/${activeSheet.value}/items`, {
      query: search.value.trim() ? { q: search.value.trim() } : {}
    })
    items.value = data.items || []
    source.value = data.source || 'database'
    if (data.lastSyncedAt) lastSyncedAt.value = data.lastSyncedAt
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal memuat katalog.'
    items.value = []
  } finally {
    loading.value = false
  }
}

async function runSync() {
  if (syncing.value) return
  syncing.value = true
  errorMsg.value = ''
  try {
    const data = await $fetch('/api/catalog/sync', { method: 'POST', timeout: 300000 })
    if (data.lastSyncedAt) lastSyncedAt.value = data.lastSyncedAt
    await refreshMeta()
    await fetchItems()
    await refreshNotice()
    markSeen()
    useToast().success(data.message || 'Harga sudah disinkronkan.')
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal menyinkronkan harga dari Google Sheets.'
    useToast().error(errorMsg.value)
  } finally {
    syncing.value = false
  }
}

watch(activeSheet, () => { search.value = '' })

let timer
watch([activeSheet, search], () => {
  clearTimeout(timer)
  timer = setTimeout(fetchItems, 250)
})

const { notice, markSeen, refresh: refreshNotice } = useCatalogNotice()

onMounted(fetchItems)
onUnmounted(() => clearTimeout(timer))

watch(
  () => notice.value?.lastSyncedAt,
  (at) => {
    if (at) markSeen()
  },
  { immediate: true }
)
</script>

<template>
  <div class="space-y-3 md:space-y-4">
    <div class="flex items-start justify-between gap-3">
      <div class="min-w-0">
        <h1 class="page-title">Pembelian</h1>
        <ClientOnly>
          <p class="mt-0.5 text-sm text-ink-500">Harga {{ supplierName }} {{ syncText }}</p>
          <template #fallback><p class="mt-0.5 text-sm text-ink-500">Harga {{ supplierName }}</p></template>
        </ClientOnly>
      </div>
      <button v-if="isAdmin" class="btn-primary shrink-0" :disabled="loading || syncing" @click="runSync">
        <ArrowPathIcon :class="syncing ? 'animate-spin' : ''" />{{ syncing ? 'Memproses…' : 'Sync' }}<span v-if="!syncing" class="hidden sm:inline -ml-1">harga</span>
      </button>
    </div>

    <div class="flex flex-col gap-2 lg:flex-row lg:items-center lg:justify-between">
      <SectionTabs :tabs="purchaseTabs" class="order-last lg:order-first" />
      <div class="flex gap-2">
        <div class="relative flex-1 min-w-0 md:order-last lg:w-56 lg:flex-none">
          <MagnifyingGlassIcon class="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-ink-400 pointer-events-none" />
          <input v-model="search" class="input pl-9" type="search" enterkeyhint="search" autocomplete="off" placeholder="Kode, nama, jenis" aria-label="Cari di katalog" />
        </div>
        <AppSelect v-model="activeSheet" class="flex-1 min-w-0 md:w-60 md:flex-none" :options="sheets.map((s) => ({ value: s.key, label: s.label }))" search-placeholder="Cari merek…" aria-label="Merek" />
      </div>
    </div>

    <p v-if="errorMsg" class="note-box bg-red-100 text-red-700">{{ errorMsg }} <button type="button" class="font-semibold underline underline-offset-2" @click="fetchItems">Coba lagi</button></p>
    <p v-else-if="source === 'remote' && total" class="note-box bg-amber-100 text-amber-700">Harga ini langsung dari Google Sheets dan belum tersimpan.{{ isAdmin ? ' Tekan Sync untuk menyimpannya.' : '' }}</p>

    <p v-if="loading && !total" class="panel px-4 py-10 text-center text-sm text-ink-500">Memuat…</p>
    <EmptyState v-else-if="!total" :icon="BuildingStorefrontIcon" :filtered="Boolean(search)" title="Katalog merek ini masih kosong" none="Tidak ada barang yang cocok" :text="isAdmin ? 'Tekan Sync untuk mengisinya dari Google Sheets.' : 'Minta admin memperbarui harganya.'" @reset="search = ''" />
    <div v-else class="panel overflow-hidden" :class="loading ? 'opacity-60' : ''">
      <!-- Tabel (desktop) -->
      <div class="hidden md:block overflow-x-auto">
        <table class="table-std table-roomy">
          <thead>
            <tr>
              <th>Barang</th>
              <th>Jenis</th>
              <th class="text-right">Sebelumnya</th>
              <th class="text-right !pr-6">Harga supplier</th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="item in paged" :key="item.ref" class="cursor-pointer hover:bg-ink-50/60" @click="copyName(item)">
              <td class="min-w-[16rem]">
                <CopyableText :text="item.name" class="font-medium">{{ item.name }}</CopyableText>
                <p class="text-xs text-ink-500">{{ item.code }}</p>
              </td>
              <td>{{ item.category }}</td>
              <td class="num"><template v-if="item.lastPrice != null">{{ formatIDR(item.lastPrice) }}</template><span v-else class="text-ink-500">–</span></td>
              <td class="num !pr-6">
                <p class="font-medium">{{ formatIDR(item.supplierPrice) }}</p>
                <p v-if="rollText(item)" class="text-xs text-ink-500">{{ rollText(item) }}</p>
                <p v-if="priceChange(item)" class="text-xs" :class="priceChange(item).class">{{ priceChange(item).text }}</p>
              </td>
            </tr>
          </tbody>
        </table>
      </div>

      <!-- Daftar (HP) -->
      <ul class="md:hidden divide-y divide-ink-200 px-4">
        <li v-for="item in paged" :key="item.ref">
          <button type="button" class="w-full py-3.5 text-left touch-manipulation" :aria-label="`Salin nama ${item.name}`" @click="copyName(item)">
            <span class="flex items-start gap-3">
              <span class="min-w-0 flex-1">
                <span class="block text-sm font-semibold break-words">{{ item.name }}</span>
                <span class="block text-xs text-ink-500">{{ item.code }}</span>
              </span>
              <span class="shrink-0 text-right">
                <span class="block text-sm font-semibold">{{ formatIDR(item.supplierPrice) }}</span>
                <span v-if="priceChange(item)" class="block text-xs" :class="priceChange(item).class">{{ priceChange(item).text }}</span>
              </span>
            </span>
            <span class="mt-1 block text-xs text-ink-600">{{ [item.category, rollText(item), item.lastPrice != null && `Sebelumnya ${formatIDR(item.lastPrice)}`].filter(Boolean).join(' / ') }}</span>
          </button>
        </li>
      </ul>
      <AppPagination v-model:page="page" v-model:page-size="pageSize" :total-pages="totalPages" :total="total" :range-start="rangeStart" :range-end="rangeEnd" :page-size-options="[15, 25, 50, 100]" />
    </div>
    <p class="text-xs text-ink-500">Harga diperbarui otomatis setiap hari pukul 06.00 WIB. Tekan barang untuk menyalin namanya.</p>
  </div>
</template>
