<script setup>
import {
  ArrowDownTrayIcon,
  ArrowPathIcon,
  CheckIcon,
  TrashIcon
} from '@heroicons/vue/24/outline'

const route = useRoute()
const id = route.params.id
const { data: pkg, refresh } = await useFetch(`/api/packages/${id}`)
const { data: settings } = await useFetch('/api/settings')

const form = ref({
  name: pkg.value?.name || '',
  description: pkg.value?.description || '',
  notes: pkg.value?.notes || ''
})
const lineDraft = ref([...(pkg.value?.lines || [])])
const saving = ref(false)
const syncing = ref(false)
const shareBusy = ref(false)
const pdfBusy = ref(false)
const shareInfo = computed(() => {
  const link = pkg.value?.share
  return link ? { url: `${useRequestURL().origin}${link.path}`, expiresAt: link.expiresAt } : null
})
const errorMsg = ref('')

const marginPercent = computed(() => settings.value?.defaultMarginPercent ?? 40)
const priceRounding = computed(() => settings.value?.salePriceRounding ?? 500)

watch(
  () => pkg.value && `${pkg.value.id}|${pkg.value.name}`,
  () => {
    if (!pkg.value || saving.value) return
    form.value = {
      name: pkg.value.name,
      description: pkg.value.description || '',
      notes: pkg.value.notes || ''
    }
    lineDraft.value = [...(pkg.value.lines || [])]
  }
)

const snapshot = () => JSON.stringify([form.value, lineDraft.value])
const savedState = ref(snapshot())
const dirty = computed(() => snapshot() !== savedState.value)

const totals = computed(() => {
  let cost = 0
  let sale = 0
  for (const l of lineDraft.value) {
    const qty = Number(l.quantity) || 0
    sale += qty * (Number(l.salePrice) || 0)
    cost += qty * (Number(l.costPrice) || 0)
  }
  return { cost, sale, profit: sale - cost, margin: sale ? Math.round(((sale - cost) / sale) * 100) : 0 }
})

async function persist() {
  await $fetch(`/api/packages/${id}`, { method: 'PUT', body: { ...form.value, lines: lineDraft.value } })
  await refresh()
  savedState.value = snapshot()
}

async function save() {
  errorMsg.value = ''
  saving.value = true
  try {
    await persist()
    useToast().success('Paket tersimpan.')
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal menyimpan'
  } finally {
    saving.value = false
  }
}

async function syncPrices() {
  syncing.value = true
  try {
    await persist()
    await $fetch(`/api/packages/${id}/sync`, { method: 'POST' })
    await refresh()
    lineDraft.value = [...(pkg.value?.lines || [])]
    savedState.value = snapshot()
    useToast().success('Harga diperbarui dari katalog dan produk.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal sync harga')
  } finally {
    syncing.value = false
  }
}

async function sharePackage() {
  shareBusy.value = true
  try {
    await persist()
    await $fetch(`/api/packages/${id}/share`, { method: 'POST' })
    await refresh()
    await copyShareUrl()
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal membuat tautan')
  } finally {
    shareBusy.value = false
  }
}

async function copyShareUrl() {
  if (!shareInfo.value?.url) return
  try {
    await navigator.clipboard.writeText(shareInfo.value.url)
    useToast().success('Tautan disalin.')
  } catch {
    useToast().info('Tautan siap. Salin dari kotak tautan.')
  }
}
const waUrl = computed(() => `https://wa.me/?text=${encodeURIComponent(`${form.value.name}\n${shareInfo.value?.url || ''}`)}`)

async function removePackage() {
  if (!(await useConfirm().confirm(`Hapus paket "${pkg.value.name}"?`))) return
  try {
    await $fetch(`/api/packages/${id}`, { method: 'DELETE' })
    await navigateTo('/packages')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus')
  }
}
const menuItems = computed(() => [
  { label: 'Sync harga', hint: 'Dari katalog dan produk stok', icon: ArrowPathIcon, disabled: syncing.value || !lineDraft.value.length, onClick: syncPrices },
  { label: 'Unduh PDF', icon: ArrowDownTrayIcon, disabled: pdfBusy.value, onClick: downloadPdf },
  { label: 'Hapus paket', icon: TrashIcon, danger: true, onClick: removePackage }
])

async function downloadPdf() {
  pdfBusy.value = true
  try {
    const blob = await $fetch(`/api/packages/${id}/quote/pdf`, { responseType: 'blob' })
    const href = URL.createObjectURL(blob)
    const a = document.createElement('a')
    a.href = href
    a.download = `PKT-${String(id).padStart(4, '0')}.pdf`
    document.body.appendChild(a)
    a.click()
    a.remove()
    URL.revokeObjectURL(href)
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal mengunduh PDF')
  } finally {
    pdfBusy.value = false
  }
}
</script>

<template>
  <div v-if="pkg" class="space-y-3 md:space-y-4">
    <div>
      <NuxtLink to="/packages" class="link-action">‹ Paket</NuxtLink>
      <div class="mt-0.5 flex items-start justify-between gap-3">
        <h1 class="page-title min-w-0 break-words">{{ pkg.name }}</h1>
        <div class="flex shrink-0 gap-2">
          <button type="button" class="btn-secondary hidden md:inline-flex" :disabled="pdfBusy" @click="downloadPdf"><ArrowDownTrayIcon />{{ pdfBusy ? 'Membuat…' : 'Unduh PDF' }}</button>
          <button type="button" class="btn-primary" :disabled="saving" @click="save"><CheckIcon />{{ saving ? 'Menyimpan…' : 'Simpan' }}<span v-if="!saving" class="hidden sm:inline -ml-1">paket</span></button>
          <RowMenu :items="menuItems" label="Aksi paket" />
        </div>
      </div>
      <p v-if="dirty" class="mt-1 text-sm text-amber-700" role="status">Ada perubahan yang belum disimpan.</p>
      <p v-if="errorMsg" class="mt-1 text-sm text-red-600">{{ errorMsg }}</p>
    </div>

    <div class="grid grid-cols-1 gap-3 md:gap-4 lg:grid-cols-[minmax(0,1fr)_20rem] items-start">
      <div class="min-w-0 space-y-3 md:space-y-4">
        <section class="panel p-5 md:p-6 space-y-4" aria-label="Data paket">
          <label class="block">
            <span class="label">Nama paket</span>
            <input v-model="form.name" class="input" required />
          </label>
          <label class="block">
            <span class="label">Deskripsi untuk pelanggan</span>
            <textarea v-model="form.description" class="input" rows="2" placeholder="Opsional, tampil di tautan pelanggan" />
          </label>
        </section>
        <section class="panel overflow-hidden">
          <div class="flex items-center justify-between gap-3 px-4 pt-4 pb-1 md:px-6 md:pt-6">
            <h2 class="panel-title">Isi paket</h2>
            <span class="text-sm text-ink-500">{{ lineDraft.length }} item</span>
          </div>
          <RabLinesEditor v-model="lineDraft" :margin-percent="marginPercent" :price-rounding="priceRounding" :show-totals="false" />
        </section>
      </div>

      <aside class="space-y-3 md:space-y-4 lg:sticky lg:top-sticky-safe">
        <section class="panel-dark p-5">
          <h2 class="text-[1.0625rem] font-semibold">Harga paket</h2>
          <dl class="mt-3 space-y-2.5 text-sm">
            <div class="flex justify-between gap-3"><dt class="text-ink-300">Modal</dt><dd class="font-semibold">{{ formatIDR(totals.cost) }}</dd></div>
            <div class="flex justify-between gap-3"><dt class="text-ink-300">{{ totals.profit < 0 ? 'Rugi' : 'Laba' }}, margin {{ totals.margin }}%</dt><dd class="font-semibold" :class="totals.profit < 0 ? 'text-red-300' : ''">{{ formatIDR(totals.profit) }}</dd></div>
            <div class="flex justify-between gap-3"><dt class="text-ink-300">Harga jual</dt><dd class="font-semibold">{{ formatIDR(totals.sale) }}</dd></div>
          </dl>
        </section>
        <section class="panel p-5">
          <h2 class="panel-title">Bagikan ke pelanggan</h2>
          <template v-if="shareInfo">
            <label class="mt-3 block">
              <span class="label">Tautan publik</span>
              <input :value="shareInfo.url" readonly class="input" @focus="$event.target.select()" />
            </label>
            <div class="mt-2.5 grid grid-cols-2 gap-2">
              <button type="button" class="btn-primary" @click="copyShareUrl">Salin tautan</button>
              <a :href="waUrl" target="_blank" rel="noopener" class="btn-secondary">WhatsApp</a>
            </div>
            <p class="mt-3 text-xs text-ink-500">Berlaku sampai {{ formatShareExpiry(shareInfo.expiresAt) }}</p>
          </template>
          <template v-else>
            <p class="mt-1 text-sm text-ink-500">Pelanggan melihat isi dan harga jual, tanpa modal.</p>
            <button type="button" class="btn-primary mt-3 w-full" :disabled="shareBusy || !lineDraft.length" @click="sharePackage">{{ shareBusy ? 'Membuat…' : 'Buat tautan' }}</button>
          </template>
        </section>
      </aside>
    </div>
  </div>
</template>
