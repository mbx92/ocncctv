<script setup>
import { shortDate } from '~/utils/dateText.js'

// Riwayat lot: satu lot = satu kedatangan barang, nomornya tetap walau sisanya pindah proyek.
const props = defineProps({
  packagingId: { type: [Number, String], default: null },
  projectId: { type: [Number, String], default: null },
  // Berubah = muat ulang, mis. saat status proyek berganti.
  version: { type: String, default: '' }
})
const emit = defineEmits(['changed'])

const { data: lots, refresh } = await useFetch(() =>
  props.packagingId ? `/api/packaging/${props.packagingId}/lots` : `/api/products/${props.projectId}/stock-lots`
)

watch(() => props.version, () => refresh())

const useForm = ref(null)
const busy = ref(false)
const projects = ref([])
const projectOptions = computed(() => projects.value.map((p) => ({ value: p.id, label: p.name, hint: p.customerName || '' })))
async function openUse(lot) {
  useForm.value = { lotId: lot.id, projectId: props.projectId ? Number(props.projectId) : null, quantity: left(lot), date: today }
  if (props.projectId || projects.value.length) return
  try {
    projects.value = await $fetch('/api/products')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal memuat daftar proyek')
  }
}
async function change(request, done, failed) {
  busy.value = true
  try {
    await request()
    useForm.value = null
    await refresh()
    emit('changed')
    useToast().success(done)
  } catch (e) {
    useToast().error(e.data?.statusMessage || failed)
  } finally {
    busy.value = false
  }
}
function saveUse() {
  const { lotId, ...body } = useForm.value
  if (!body.projectId) return useToast().error('Pilih proyek dulu')
  return change(() => $fetch(`/api/packaging-lots/${lotId}/use`, { method: 'POST', body }), 'Pemakaian tercatat, stok berkurang.', 'Gagal mencatat pemakaian')
}
async function undo(lot, move) {
  const ok = await useConfirm().confirm(`${formatNumber(move.quantity)} ${lot.unit} kembali ke stok ${lot.packagingName}.`, { title: 'Batalkan pemakaian', confirmText: 'Batalkan pemakaian', cancelText: 'Tutup', variant: 'warning' })
  if (ok) await change(() => $fetch(`/api/packaging-lot-moves/${move.id}`, { method: 'DELETE' }), 'Pemakaian dibatalkan, stok kembali.', 'Gagal membatalkan pemakaian')
}

const today = todayStr()
const left = (lot) => Math.max(Number(lot.remaining) || 0, 0)
function lotNote(lot) {
  const qty = (n) => `${formatNumber(n)} ${lot.unit}`
  return [
    !props.packagingId && lot.packagingName,
    lot.source === 'opening' ? `stok tanpa pembelian ${qty(lot.quantityIn)}`
      : `beli ${qty(lot.quantityIn)}${lot.originProjectName ? '' : ' untuk stok'}`,
    lot.originProjectName && `proyek pertama ${lot.originProjectName}`,
    `sisa ${qty(left(lot))}`
  ].filter(Boolean).join(', ').replace(/^[a-z]/, (c) => c.toUpperCase())
}
</script>

<template>
  <div class="space-y-3">
    <section v-for="lot in lots" :key="lot.id" class="rounded-panel border border-ink-200 p-4">
      <div class="flex items-baseline justify-between gap-3">
        <h3 class="text-sm font-semibold">{{ lot.code }}</h3>
        <span class="shrink-0 text-sm text-ink-500">{{ shortDate(lot.receivedDate, today) }}</span>
      </div>
      <p class="text-xs text-ink-500">{{ lotNote(lot) }}</p>
      <ul v-if="lot.moves.length" class="mt-2 -mb-2 divide-y divide-ink-200">
        <li v-for="move in lot.moves" :key="move.id" class="flex items-center justify-between gap-3 py-2 text-sm">
          <div class="min-w-0">
            <p class="font-medium break-words">{{ move.stockCountId ? 'Koreksi stok opname' : move.projectName || 'Tanpa proyek' }}</p>
            <p class="text-xs text-ink-500">{{ shortDate(move.date, today) }}{{ move.affectsStock ? '' : ', dipakai saat beli' }}</p>
          </div>
          <div class="shrink-0 text-right">
            <p class="font-semibold">{{ formatNumber(move.quantity) }} {{ lot.unit }}</p>
            <button v-if="move.affectsStock && !move.stockCountId" type="button" class="link-action" :disabled="busy" @click="undo(lot, move)">Batalkan</button>
          </div>
        </li>
      </ul>
      <p v-else class="mt-2 text-xs text-ink-500">Belum dipakai proyek.</p>
      <form v-if="useForm?.lotId === lot.id" class="mt-3 space-y-3 border-t border-ink-200 pt-3" @submit.prevent="saveUse">
        <div v-if="!projectId">
          <span class="label">Proyek</span>
          <AppSelect v-model="useForm.projectId" :options="projectOptions" searchable placeholder="Pilih proyek" search-placeholder="Cari proyek…" aria-label="Proyek" />
        </div>
        <div class="grid grid-cols-2 gap-3">
          <label class="block min-w-0">
            <span class="label">Dipakai, {{ lot.unit }}</span>
            <input v-model.number="useForm.quantity" type="number" min="1" :max="left(lot)" step="1" inputmode="numeric" class="input-num w-full" required />
          </label>
          <label class="block min-w-0">
            <span class="label">Tanggal</span>
            <DateInput v-model="useForm.date" :max="today" required />
          </label>
        </div>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="useForm = null">Batal</button>
          <button type="submit" class="btn-primary" :disabled="busy">Simpan</button>
        </div>
      </form>
      <button v-else-if="left(lot) > 0" type="button" class="link-action mt-3" @click="openUse(lot)">Catat pemakaian</button>
    </section>
    <p v-if="!lots?.length" class="py-4 text-sm text-ink-500">Belum ada lot. Lot dibuat saat barang dibeli lewat Pembelian.</p>
  </div>
</template>
