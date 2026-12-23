import { PURCHASE_TABS, STOCK_TABS } from '~/utils/navigation.js'

// Jumlah di tab Stok/Pembelian dan angka ringkasnya. Satu key, dipakai bersama antarhalaman.
export function useStockSummary() {
  const { data, refresh } = useFetch('/api/stock/summary', { key: 'stock-summary', default: () => null })
  const withCount = (tabs) => tabs.map((t) => ({ ...t, count: t.countKey ? data.value?.counts?.[t.countKey] : undefined }))
  return {
    summary: data,
    refreshSummary: refresh,
    stockTabs: computed(() => withCount(STOCK_TABS)),
    purchaseTabs: computed(() => withCount(PURCHASE_TABS))
  }
}
