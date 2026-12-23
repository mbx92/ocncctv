<script setup>
import { CheckIcon } from '@heroicons/vue/24/outline'

// Periksa dan samakan data stok. kind: 'packaging' (barang jual) atau 'materials' (perlengkapan).
const props = defineProps({ kind: { type: String, required: true } })
const emit = defineEmits(['close', 'done'])

const isMaterials = computed(() => props.kind === 'materials')
const endpoint = computed(() => `/api/${isMaterials.value ? 'materials' : 'packaging'}/stock-repair`)

const applying = ref(false)
const errorMsg = ref('')
const { data: preview, pending, error } = useFetch(endpoint, { key: `stock-repair-${props.kind}`, server: false, lazy: true })
const items = computed(() => preview.value?.items || [])
const changedCount = computed(() => items.value.filter((r) => r.changed).length)
// Yang perlu diperbaiki di atas.
const rows = computed(() =>
  [...items.value].sort((a, b) => Number(b.changed) - Number(a.changed)).map((r) => ({
    ...r,
    stock: `${formatNumber(r.current)}${r.current !== r.next ? ` jadi ${formatNumber(r.next)}` : ''} ${r.unit}`,
    ledger: isMaterials.value ? `${formatNumber(r.purchasedIn)} / ${formatNumber(r.used)}` : `${formatNumber(r.remaining)} ${r.unit}`,
    note: isMaterials.value
      ? r.unrecorded ? `${formatNumber(r.unrecorded)} belum tercatat pemakaiannya` : ''
      : r.missingLotCount ? `${r.missingLotCount} lot pembelian belum ada` : r.needsOpeningLot ? 'stok awal belum punya lot' : ''
  }))
)
const ledgerLabel = computed(() => (isMaterials.value ? 'Beli / pakai' : 'Sisa lot'))

async function applyFix() {
  const ok = await useConfirm().confirm(
    changedCount.value
      ? `Perbaiki ${changedCount.value} barang? Stok yang sudah benar tidak diubah.`
      : 'Tidak ada angka yang perlu diubah. Tetap jalankan perbaikan lot dan status?',
    { title: 'Perbaiki stok', confirmText: 'Perbaiki', variant: 'primary', danger: false }
  )
  if (!ok) return
  applying.value = true
  errorMsg.value = ''
  try {
    const result = await $fetch(endpoint.value, { method: 'POST' })
    const lots = result.lotsCreated ? `, ${result.lotsCreated} lot dibuat` : ''
    useToast().success(
      result.changed.length || result.lotsCreated ? `Perbaikan selesai: ${result.changed.length} stok${lots}.` : 'Data stok sudah sesuai.'
    )
    emit('done')
    emit('close')
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal memperbaiki data'
  } finally {
    applying.value = false
  }
}
</script>

<template>
  <AppModal
    title="Perbaiki stok"
    :subtitle="isMaterials ? 'Status disamakan dengan jumlah stok. Jumlahnya sendiri tidak diubah.' : 'Stok gudang disamakan dengan sisa lot. Lot yang belum ada dibuat dari pembelian.'"
    size="lg"
    @close="emit('close')"
  >
    <div class="space-y-4">
      <p v-if="errorMsg || error" class="text-sm text-red-600">{{ errorMsg || error.data?.statusMessage || 'Gagal memeriksa data stok' }}</p>
      <p v-else-if="pending && !rows.length" class="py-8 text-center text-sm text-ink-500">Memeriksa…</p>
      <p v-else-if="!rows.length" class="py-8 text-center text-sm text-ink-500">Belum ada barang.</p>
      <div v-else class="max-h-[min(56vh,28rem)] overflow-y-auto sm:rounded-panel sm:border sm:border-ink-200">
        <table class="table-std hidden sm:table">
          <thead class="sticky top-0 bg-ink-50">
            <tr><th>Barang</th><th class="text-right">Stok</th><th class="text-right">{{ ledgerLabel }}</th><th>Status</th></tr>
          </thead>
          <tbody>
            <tr v-for="r in rows" :key="r.id">
              <td class="font-medium">{{ r.name }}<span v-if="r.note" class="block text-xs font-normal text-ink-500">{{ r.note }}</span></td>
              <td class="num">{{ r.stock }}</td>
              <td class="num">{{ r.ledger }}</td>
              <td><span class="badge whitespace-nowrap" :class="r.changed ? 'bg-amber-100 text-amber-700' : 'bg-emerald-100 text-emerald-700'">{{ r.changed ? 'Perlu diperbaiki' : 'Sesuai' }}</span></td>
            </tr>
          </tbody>
        </table>
        <ul class="divide-y divide-ink-200 sm:hidden">
          <li v-for="r in rows" :key="r.id" class="flex items-start gap-3 py-3">
            <div class="min-w-0 flex-1">
              <p class="text-sm font-semibold break-words">{{ r.name }}</p>
              <p v-if="r.note" class="text-xs text-ink-500">{{ r.note }}</p>
              <p class="mt-1 text-xs text-ink-600">Stok {{ r.stock }} / {{ ledgerLabel }} {{ r.ledger }}</p>
            </div>
            <span class="badge shrink-0" :class="r.changed ? 'bg-amber-100 text-amber-700' : 'bg-emerald-100 text-emerald-700'">{{ r.changed ? 'Perlu diperbaiki' : 'Sesuai' }}</span>
          </li>
        </ul>
      </div>
      <div class="flex justify-end gap-2">
        <button type="button" class="btn-secondary" @click="emit('close')">Tutup</button>
        <button type="button" class="btn-primary" :disabled="applying || !rows.length" @click="applyFix"><CheckIcon />{{ applying ? 'Memperbaiki…' : 'Perbaiki' }}</button>
      </div>
    </div>
  </AppModal>
</template>
