<script setup>
import { CheckIcon } from '@heroicons/vue/24/outline'
import { CONSUMABLE_LOT_SALE_DEFAULT } from '~/utils/consumableLot.js'
import { formatPurchaseConversion, purchasePriceOf, purchaseStockMultiplier, purchaseUnitOf } from '~/utils/cableRoll.js'

const props = defineProps({
  projectId: { type: [Number, String], required: true },
  materials: { type: Array, default: () => [] },
  usages: { type: Array, default: () => [] },
  settings: { type: Object, default: null },
  lotSale: { type: Number, default: CONSUMABLE_LOT_SALE_DEFAULT },
  canEdit: { type: Boolean, default: false }
})

const emit = defineEmits(['saved'])

function usedQty(materialId) {
  return (props.usages || [])
    .filter((row) => Number(row.materialId) === Number(materialId))
    .reduce((sum, row) => sum + Math.max(Math.round(Number(row.quantity) || 0), 0), 0)
}

function emptyDraft() {
  return (props.materials || []).map((row) => {
    const used = usedQty(row.id)
    return {
      materialId: row.id,
      name: row.name,
      unit: row.unit,
      type: row.type,
      pricePerUnit: Math.max(Math.round(Number(row.pricePerUnit) || 0), 0),
      purchaseUnit: row.purchaseUnit,
      unitsPerPurchase: row.unitsPerPurchase,
      stockQuantity: Math.max(Math.round(Number(row.stockQuantity) || 0), 0),
      quantity: used,
      checked: used > 0
    }
  })
}

const draft = ref(emptyDraft())
const { lotKind, customLotSale, lotSale, setLotKind } = useRabConsumableLot(() => props.lotSale)
const saving = ref(false)
const errorMsg = ref('')

watch(
  () => [props.materials, props.usages],
  () => {
    if (!saving.value) draft.value = emptyDraft()
  },
  { deep: true }
)

function available(row) {
  return row.stockQuantity + usedQty(row.materialId)
}

function toggle(row, checked) {
  row.checked = checked
  if (checked && row.quantity <= 0) row.quantity = 1
  if (!checked) row.quantity = 0
}

function setQty(row, value) {
  const qty = Math.max(Math.round(Number(value) || 0), 0)
  row.quantity = Math.min(qty, available(row))
  row.checked = row.quantity > 0
}

const usedRows = computed(() => draft.value.filter((row) => row.quantity > 0))
const lotCost = computed(() =>
  usedRows.value.reduce((sum, row) => sum + row.quantity * row.pricePerUnit, 0)
)
async function save() {
  errorMsg.value = ''
  saving.value = true
  try {
    const saved = await $fetch(`/api/products/${props.projectId}/material-checklist`, {
      method: 'PUT',
      body: {
        items: draft.value.map((row) => ({
          materialId: row.materialId,
          quantity: row.checked ? row.quantity : 0,
          pricePerUnit: row.pricePerUnit
        })),
        lotSale: lotSale.value
      }
    })
    useToast().success('Pemakaian perlengkapan tersimpan.')
    emit('saved', saved)
  } catch (e) {
    errorMsg.value = e.data?.statusMessage || 'Gagal menyimpan pemakaian'
  } finally {
    saving.value = false
  }
}
</script>

<template>
  <div class="space-y-3">
    <p class="text-xs text-ink-500">
      Centang perlengkapan yang dipakai, lalu isi jumlah dan harga modal bila masih Rp 0.
    </p>
    <ul v-if="draft.length" class="divide-y divide-ink-200">
      <li v-for="row in draft" :key="row.materialId" class="flex flex-wrap items-center gap-x-4 gap-y-2 py-2.5 sm:min-h-[3.75rem]">
        <label class="flex min-w-[10rem] flex-1 items-center gap-3 cursor-pointer">
          <input
            type="checkbox"
            class="h-4 w-4 shrink-0 rounded border-ink-300 accent-accent-500"
            :checked="row.checked"
            :disabled="!canEdit"
            @change="toggle(row, $event.target.checked)"
          />
          <span class="min-w-0">
            <span class="block text-sm font-semibold break-words">{{ row.name }}</span>
            <span class="block text-xs text-ink-500">
              stok {{ formatNumber(available(row)) }} {{ row.unit }}, {{ formatIDR(row.pricePerUnit) }} per {{ row.unit }}<template v-if="purchaseStockMultiplier(row) > 1">, {{ formatIDR(purchasePriceOf(row)) }} per {{ purchaseUnitOf(row) }}</template>
            </span>
            <span v-if="formatPurchaseConversion(row)" class="block text-xs text-ink-500">{{ formatPurchaseConversion(row) }}</span>
          </span>
        </label>
        <div v-if="row.checked" class="flex w-full items-center gap-2 pl-7 sm:w-auto sm:pl-0">
          <template v-if="canEdit">
            <label class="unit-input w-24 shrink-0">
              <input :value="row.quantity" type="number" min="0" :max="available(row)" step="1" inputmode="numeric" :aria-label="`Jumlah ${row.name}`" @input="setQty(row, $event.target.value)" />
              <span>{{ row.unit }}</span>
            </label>
            <IdrInput v-model="row.pricePerUnit" class="min-w-0 flex-1 sm:w-32 sm:flex-none" :aria-label="`Harga modal ${row.name}`" />
          </template>
          <span v-else class="text-sm text-ink-600">{{ formatNumber(row.quantity) }} {{ row.unit }}</span>
          <span class="ml-auto shrink-0 text-right text-sm font-medium sm:min-w-[5.5rem]">{{ formatIDR(row.quantity * row.pricePerUnit) }}</span>
        </div>
      </li>
    </ul>
    <p v-else class="text-sm text-ink-500">Belum ada master perlengkapan. Tambah di menu Perlengkapan.</p>
    <p v-if="usedRows.length" class="text-sm text-ink-600">Modal pemakaian <span class="font-semibold text-ink-900">{{ formatIDR(lotCost) }}</span></p>
    <RabConsumableLot
      :lot-kind="lotKind"
      :custom-lot-sale="customLotSale"
      :lot-sale="lotSale"
      :can-edit="canEdit"
      @set-lot-kind="setLotKind"
      @update:custom-lot-sale="customLotSale = $event"
    />
    <p v-if="errorMsg" class="text-sm text-red-600">{{ errorMsg }}</p>
    <div v-if="canEdit" class="flex justify-end">
      <button type="button" class="btn-primary" :disabled="saving" @click="save">
        <CheckIcon class="w-4 h-4" />{{ saving ? 'Menyimpan…' : 'Simpan pemakaian' }}
      </button>
    </div>
  </div>
</template>
