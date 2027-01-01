import { computed, onBeforeUnmount, onMounted, ref, toValue, watch } from 'vue'
import { summarizeStock } from '~/utils/rabStock.js'

// Cek stok untuk baris RAB yang belum deal. Jalan lagi setiap baris berubah, tanpa perlu disimpan.
export function useRabStock(orderId, lines, enabled) {
  const result = ref(null)
  const stockFailed = ref(false)
  let timer = null
  let run = 0

  const active = computed(() => Boolean(toValue(enabled)))
  const payload = () => (toValue(lines) || []).map(({ lineType, catalogItemId, packagingId, name, code, unit, quantity, costPrice }) =>
    ({ lineType, catalogItemId, packagingId, name, code, unit, quantity, costPrice }))

  async function recheckStock() {
    clearTimeout(timer)
    const id = ++run
    if (!active.value) return
    const sent = payload()
    try {
      const res = await $fetch('/api/custom-orders/stock-check', { method: 'POST', body: { orderId: toValue(orderId), lines: sent } })
      if (id !== run) return
      result.value = res.lines.map((row, i) => row && { ...row, name: sent[i].name })
      stockFailed.value = false
    } catch {
      if (id === run) stockFailed.value = true
    }
  }

  // Baris yang baru dihapus menggeser urutan; sampai cek berikutnya, yang tidak cocok dikosongkan.
  const stock = computed(() => {
    if (!active.value || !result.value) return null
    return (toValue(lines) || []).map((line, i) => (result.value[i]?.name === line.name ? result.value[i] : null))
  })

  onMounted(recheckStock)
  watch([() => JSON.stringify(payload()), active], () => {
    clearTimeout(timer)
    timer = setTimeout(recheckStock, 300)
  })
  onBeforeUnmount(() => {
    clearTimeout(timer)
    run++
  })

  return { stock, stockFailed, recheckStock, stockSummary: computed(() => summarizeStock(stock.value)) }
}
