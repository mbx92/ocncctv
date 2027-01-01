<script setup>
import { ArchiveBoxIcon, ChevronDownIcon, MagnifyingGlassIcon, MinusIcon, PlusIcon, TrashIcon } from '@heroicons/vue/24/outline'
import { lineAmount, lineCost, suggestedSalePrice } from '~/utils/rab.js'
import { catalogDisplayName } from '~/utils/catalogName.js'
import { cableRollInfo, formatRollHint } from '~/utils/cableRoll.js'
import { stockLabel } from '~/utils/rabStock.js'

const props = defineProps({
  modelValue: { type: Array, default: () => [] },
  disabled: Boolean,
  marginPercent: { type: Number, default: 40 },
  priceRounding: { type: Number, default: 500 },
  // Total di bawah baris; dimatikan bila halaman punya panel harga sendiri
  showTotals: { type: Boolean, default: true },
  // Hasil cek stok per baris (useRabStock); kosong = kolom stok tidak ditampilkan
  stock: { type: Array, default: null }
})
const emit = defineEmits(['update:modelValue', 'open-stock'])

const lines = computed({
  get: () => props.modelValue || [],
  set: (v) => emit('update:modelValue', v)
})

const showCatalog = ref(false)
const showServicePicker = ref(false)
const showStock = ref(false)
const serviceBtn = ref(null)
const serviceMenu = ref(null)
const serviceMenuStyle = ref({})

function placeServiceMenu() {
  const el = serviceBtn.value
  if (!el || !import.meta.client) return
  const r = el.getBoundingClientRect()
  const width = Math.min(288, window.innerWidth - 16)
  const left = Math.min(Math.max(8, r.left), window.innerWidth - width - 8)
  const gap = 4
  const spaceBelow = window.innerHeight - r.bottom - 8
  const spaceAbove = r.top - 8
  const openUp = spaceBelow < 180 && spaceAbove > spaceBelow
  const available = openUp ? spaceAbove : spaceBelow
  const maxH = Math.min(256, Math.max(96, available))
  serviceMenuStyle.value = {
    position: 'fixed',
    zIndex: 80,
    left: `${left}px`,
    width: `${width}px`,
    maxHeight: `${maxH}px`,
    ...(openUp
      ? { bottom: `${window.innerHeight - r.top + gap}px`, top: 'auto' }
      : { top: `${r.bottom + gap}px`, bottom: 'auto' })
  }
}

function onServicePickerPointerDown(e) {
  if (!showServicePicker.value) return
  const t = e.target
  if (serviceBtn.value?.contains(t) || serviceMenu.value?.contains(t)) return
  showServicePicker.value = false
}

function onServicePickerKey(e) {
  if (e.key === 'Escape') showServicePicker.value = false
}

function onServicePickerReposition() {
  if (showServicePicker.value) placeServiceMenu()
}

function bindServicePickerListeners(open) {
  if (!import.meta.client) return
  if (open) {
    window.addEventListener('pointerdown', onServicePickerPointerDown, true)
    window.addEventListener('keydown', onServicePickerKey)
    window.addEventListener('resize', onServicePickerReposition)
    window.addEventListener('scroll', onServicePickerReposition, true)
  } else {
    window.removeEventListener('pointerdown', onServicePickerPointerDown, true)
    window.removeEventListener('keydown', onServicePickerKey)
    window.removeEventListener('resize', onServicePickerReposition)
    window.removeEventListener('scroll', onServicePickerReposition, true)
  }
}

watch(showServicePicker, (open) => {
  bindServicePickerListeners(open)
})

onUnmounted(() => bindServicePickerListeners(false))

function patch(index, fields) {
  const next = lines.value.map((line, i) => (i === index ? { ...line, ...fields } : line))
  lines.value = next
}

function qtyInt(value) {
  return Math.max(Math.round(Number(value) || 0), 1)
}

function patchQty(index, value) {
  patch(index, { quantity: qtyInt(value) })
}

function bumpQty(index, delta) {
  const line = lines.value[index]
  if (!line) return
  patchQty(index, qtyInt(line.quantity) + delta)
}

function removeLine(index) {
  lines.value = lines.value.filter((_, i) => i !== index)
}

function findCatalogLineIndex(lines, item) {
  return lines.findIndex((line) => {
    if (line.lineType !== 'catalog') return false
    if (item.id && line.catalogItemId === item.id) return true
    if (!item.id && item.code && line.code === item.code && !line.catalogItemId) return true
    return false
  })
}

function addCatalogItems(items) {
  const next = [...lines.value]
  let added = 0
  for (const item of items) {
    const existing = findCatalogLineIndex(next, item)
    if (existing >= 0) {
      const roll = cableRollInfo(item)
      const bump =
        roll && String(next[existing].unit || '').toLowerCase() === 'meter' ? roll.metersPerRoll : 1
      next[existing] = {
        ...next[existing],
        quantity: qtyInt(next[existing].quantity) + bump
      }
    } else {
      const roll = cableRollInfo(item)
      if (roll) {
        next.push({
          lineType: 'catalog',
          catalogItemId: item.id || null,
          serviceId: null,
          packagingId: null,
          name: catalogDisplayName(item) || item.name,
          code: item.code || '',
          unit: 'meter',
          quantity: roll.metersPerRoll,
          costPrice: roll.pricePerMeter,
          salePrice: suggestedSalePrice(roll.pricePerMeter, props.marginPercent, props.priceRounding)
        })
      } else {
        const cost = Number(item.supplierPrice) || 0
        next.push({
          lineType: 'catalog',
          catalogItemId: item.id || null,
          serviceId: null,
          packagingId: null,
          name: catalogDisplayName(item) || item.name,
          code: item.code || '',
          unit: item.unit || 'pcs',
          quantity: 1,
          costPrice: cost,
          salePrice: suggestedSalePrice(cost, props.marginPercent, props.priceRounding)
        })
      }
    }
    added += 1
  }
  lines.value = next
  showCatalog.value = false
  if (added) useToast().success(added === 1 ? '1 item ditambahkan.' : `${added} item ditambahkan.`)
}

const { serviceList, addFromMaster, addCustom } = useRabTarif(lines)

function addServiceFromMaster(item) {
  addFromMaster(item)
  showServicePicker.value = false
}

function addCustomService() {
  addCustom()
  showServicePicker.value = false
}

function addStockProducts(items) {
  const next = [...lines.value]
  let added = 0
  for (const item of items || []) {
    const existing = next.findIndex((l) => l.lineType === 'product' && l.packagingId === item.id)
    if (existing >= 0) {
      next[existing] = {
        ...next[existing],
        quantity: qtyInt(next[existing].quantity) + 1,
        stockQuantity: item.stockQuantity
      }
    } else {
      const cost = Number(item.pricePerUnit) || 0
      next.push({
        lineType: 'product',
        catalogItemId: null,
        serviceId: null,
        packagingId: item.id,
        name: item.name,
        code: '',
        unit: item.unit || 'pcs',
        quantity: 1,
        costPrice: cost,
        salePrice: suggestedSalePrice(cost, props.marginPercent, props.priceRounding),
        stockQuantity: item.stockQuantity
      })
    }
    added += 1
  }
  lines.value = next
  showStock.value = false
  if (added) useToast().success(added === 1 ? '1 produk ditambahkan.' : `${added} produk ditambahkan.`)
}

function lineRollHint(line) {
  if (line?.lineType === 'service') return ''
  const roll = cableRollInfo(line)
  if (!roll) return ''
  if (String(line.unit || '').toLowerCase() === 'meter' || String(line.unit || '').toLowerCase() === 'm') {
    return formatRollHint(roll.metersPerRoll)
  }
  return ''
}

function toggleServicePicker(e) {
  serviceBtn.value = e.currentTarget
  if (!serviceList.value.length) {
    addCustomService()
    return
  }
  // Hitung sebelum menu tampil; menu yang belum berposisi mendorong halaman.
  placeServiceMenu()
  showServicePicker.value = !showServicePicker.value
}

const totals = computed(() => {
  let totalSale = 0
  let totalCost = 0
  for (const line of lines.value) {
    totalSale += lineAmount(line)
    totalCost += lineCost(line)
  }
  return { totalSale, totalCost, margin: totalSale - totalCost }
})

// Baris dipisah menjadi barang dan jasa; `index` tetap posisi asli di data.
const sections = computed(() => {
  const all = lines.value.map((line, index) => ({ line, index }))
  const make = (id, label, rows, empty) => ({ id, label, rows, empty, total: rows.reduce((sum, r) => sum + lineAmount(r.line), 0) })
  return [
    make('goods', 'Barang', all.filter((r) => r.line.lineType !== 'service'), 'Belum ada barang.'),
    make('service', 'Jasa', all.filter((r) => r.line.lineType === 'service'), 'Belum ada jasa.')
  ].filter((section) => !props.disabled || section.rows.length)
})
const goodsActions = [
  { label: 'Cari katalog', hint: 'Harga dari supplier', icon: MagnifyingGlassIcon, onClick: () => { showCatalog.value = true } },
  { label: 'Dari stok', hint: 'Barang yang ada di gudang', icon: ArchiveBoxIcon, onClick: () => { showStock.value = true } }
]
const lineActions = (index) => [{ label: 'Hapus baris', icon: TrashIcon, danger: true, onClick: () => removeLine(index) }]
const stockOf = (index) => stockLabel(props.stock?.[index])
const lineUnit = (line) => line.unit || (line.lineType === 'service' ? 'titik' : 'pcs')
function lineNote(line, index) {
  const parts = []
  if (line.code) parts.push(line.code)
  if (line.lineType === 'product' && !props.stock) parts.push(line.stockQuantity == null ? 'dari stok' : `stok ${formatNumber(line.stockQuantity)} ${lineUnit(line)}`)
  const perRoll = props.stock?.[index]?.perRoll
  const roll = perRoll ? formatRollHint(perRoll) : lineRollHint(line)
  if (roll) parts.push(`${roll}, jumlah dalam meter`)
  return parts.join(', ')
}
// HP: satu baris dibuka untuk diubah, sisanya ringkas.
const openIndex = ref(-1)
const isOpen = (row) => !props.disabled && (openIndex.value === row.index || !row.line.name)
watch(() => lines.value.length, () => { openIndex.value = -1 })
</script>

<template>
  <div>
    <!-- Desktop -->
    <div class="hidden md:block overflow-x-auto">
    <table class="table-std table-roomy">
      <thead v-if="lines.length">
        <tr>
          <th class="w-full">Nama</th>
          <th>{{ stock ? 'Butuh' : 'Jumlah' }}</th>
          <th v-if="stock">Stok</th>
          <th v-if="!stock" class="text-right">Modal</th>
          <th class="text-right">Harga satuan</th>
          <th class="text-right">Subtotal</th>
          <th v-if="!disabled"><span class="sr-only">Aksi</span></th>
        </tr>
      </thead>
      <tbody v-for="s in sections" :key="s.id">
        <tr class="bg-ink-50">
          <td :colspan="4" class="w-full !py-2.5 text-xs font-semibold text-ink-600">{{ s.label }}</td>
          <td class="num !py-2.5 text-xs font-semibold text-ink-600">{{ formatIDR(s.total) }}</td>
          <td v-if="!disabled" class="!py-0" />
        </tr>
        <tr v-for="{ line, index } in s.rows" :key="index">
          <td :class="stock ? 'min-w-[8rem]' : 'min-w-[9rem]'">
            <input v-if="!disabled && line.lineType === 'service'" :value="line.name" class="input" placeholder="Pasang kamera luar ruangan" aria-label="Nama jasa" @input="patch(index, { name: $event.target.value })" />
            <span v-else class="font-semibold break-words">{{ line.name }}</span>
            <div v-if="lineNote(line, index)" class="text-xs text-ink-500">{{ lineNote(line, index) }}</div>
          </td>
          <td class="whitespace-nowrap">
            <label v-if="!disabled" :class="stock ? 'w-[5.25rem]' : 'w-24'" class="unit-input">
              <input :value="qtyInt(line.quantity)" type="number" min="1" step="1" inputmode="numeric" :aria-label="`Jumlah ${line.name}`" @change="patchQty(index, $event.target.value)" />
              <span>{{ lineUnit(line) }}</span>
            </label>
            <template v-else>{{ formatNumber(line.quantity) }} {{ lineUnit(line) }}</template>
          </td>
          <td v-if="stock" class="min-w-[6.5rem]">
            <button v-if="stockOf(index)" type="button" class="group block text-left" :aria-label="`Stok ${line.name}: ${stockOf(index).text}, ${stockOf(index).note}`" @click="emit('open-stock', index)">
              <span class="badge whitespace-nowrap" :class="stockOf(index).badge">{{ stockOf(index).text }}</span>
              <span class="mt-1 block text-xs leading-4 text-ink-500 group-hover:text-ink-900">{{ stockOf(index).note }}</span>
            </button>
            <span v-else class="text-ink-400">–</span>
          </td>
          <td v-if="!stock" class="num text-ink-600">{{ line.lineType === 'service' ? '–' : formatIDR(line.costPrice) }}</td>
          <td class="num">
            <IdrInput v-if="!disabled" :class="stock ? 'w-32' : 'w-36'" class="ml-auto" :model-value="line.salePrice" @update:model-value="patch(index, { salePrice: $event })" />
            <template v-else>{{ formatIDR(line.salePrice) }}</template>
            <!-- Kolom stok memakai tempat kolom modal. -->
            <span v-if="stock && line.lineType !== 'service'" class="mt-1 block text-xs text-ink-500">modal {{ formatIDR(line.costPrice) }}</span>
          </td>
          <td class="num font-medium">{{ formatIDR(lineAmount(line)) }}</td>
          <td v-if="!disabled" class="!pl-0 w-10 text-right"><RowMenu :items="lineActions(index)" :label="`Aksi untuk ${line.name || 'baris jasa'}`" /></td>
        </tr>
        <tr v-if="!s.rows.length || !disabled">
          <td :colspan="disabled ? 5 : 6" class="!py-2">
            <div class="flex items-center gap-3">
            <span v-if="!s.rows.length" class="text-sm text-ink-500">{{ s.empty }}</span>
            <template v-if="!disabled">
              <RowMenu v-if="s.id === 'goods'" :items="goodsActions" label="Tambah barang">
                <template #trigger="{ toggle, open }"><button type="button" class="link-add" aria-haspopup="menu" :aria-expanded="open" @click="toggle"><PlusIcon />Tambah dari stok atau katalog</button></template>
              </RowMenu>
              <button v-else type="button" class="link-add" :aria-expanded="showServicePicker" @click="toggleServicePicker"><PlusIcon />Tambah jasa</button>
            </template>
            </div>
          </td>
        </tr>
      </tbody>
    </table>
    </div>

    <!-- HP -->
    <div class="md:hidden px-4 pb-2">
      <section v-for="s in sections" :key="s.id" class="pt-2">
        <h3 class="flex justify-between gap-3 text-xs font-semibold text-ink-500"><span>{{ s.label }}</span><span>{{ formatIDR(s.total) }}</span></h3>
        <p v-if="!s.rows.length" class="py-3 text-sm text-ink-500">{{ s.empty }}</p>
        <ul class="divide-y divide-ink-200">
          <li v-for="row in s.rows" :key="row.index" class="py-2.5">
            <component :is="disabled ? 'div' : 'button'" :type="disabled ? undefined : 'button'" class="flex w-full items-start gap-2 text-left touch-manipulation" :aria-expanded="disabled ? undefined : isOpen(row)" @click="!disabled && (openIndex = openIndex === row.index ? -1 : row.index)">
              <span class="min-w-0 flex-1">
                <span class="block text-sm font-semibold break-words">{{ row.line.name || 'Jasa baru' }}</span>
                <span class="block text-xs text-ink-500">{{ formatIDR(row.line.salePrice) }}</span>
              </span>
              <span class="shrink-0 text-right">
                <span class="block text-sm font-semibold">{{ formatIDR(lineAmount(row.line)) }}</span>
                <span class="block text-xs text-ink-500">{{ formatNumber(row.line.quantity) }} {{ lineUnit(row.line) }}</span>
              </span>
              <ChevronDownIcon v-if="!disabled" class="mt-0.5 w-4 h-4 shrink-0 text-ink-400 transition-transform" :class="isOpen(row) ? 'rotate-180' : ''" />
            </component>
            <button v-if="stockOf(row.index)" type="button" class="mt-1.5 flex items-center gap-2 text-left touch-manipulation" @click="emit('open-stock', row.index)">
              <span class="badge whitespace-nowrap" :class="stockOf(row.index).badge">{{ stockOf(row.index).text }}</span>
              <span class="text-xs text-ink-500">{{ stockOf(row.index).note }}</span>
            </button>
            <div v-if="isOpen(row)" class="mt-3 space-y-3 rounded-panel bg-ink-50 p-3">
              <div v-if="row.line.lineType === 'service'">
                <label class="label">Nama jasa</label>
                <input :value="row.line.name" class="input" placeholder="Pasang kamera luar ruangan" @focus="openIndex = row.index" @input="patch(row.index, { name: $event.target.value })" />
              </div>
              <p v-if="lineNote(row.line, row.index)" class="text-xs text-ink-500">{{ lineNote(row.line, row.index) }}</p>
              <div class="grid grid-cols-2 gap-3">
                <div>
                  <span class="label">Jumlah ({{ lineUnit(row.line) }})</span>
                  <div class="flex gap-1">
                    <button type="button" class="btn-secondary !px-2.5" aria-label="Kurangi" :disabled="qtyInt(row.line.quantity) <= 1" @click="bumpQty(row.index, -1)"><MinusIcon /></button>
                    <input :value="qtyInt(row.line.quantity)" type="number" min="1" step="1" inputmode="numeric" class="input !px-1 text-center" :aria-label="`Jumlah ${row.line.name}`" @change="patchQty(row.index, $event.target.value)" />
                    <button type="button" class="btn-secondary !px-2.5" aria-label="Tambah" @click="bumpQty(row.index, 1)"><PlusIcon /></button>
                  </div>
                </div>
                <div>
                  <span class="label">Harga satuan</span>
                  <IdrInput :model-value="row.line.salePrice" @update:model-value="patch(row.index, { salePrice: $event })" />
                </div>
              </div>
              <div class="flex items-center justify-between gap-3">
                <span class="text-xs text-ink-500">{{ row.line.lineType === 'service' ? 'Jasa tanpa modal' : `Modal ${formatIDR(row.line.costPrice)}` }}</span>
                <button type="button" class="btn-action-danger" @click="removeLine(row.index)"><TrashIcon />Hapus</button>
              </div>
            </div>
          </li>
        </ul>
        <template v-if="!disabled">
          <RowMenu v-if="s.id === 'goods'" class="!block my-1.5" :items="goodsActions" label="Tambah barang">
            <template #trigger="{ toggle, open }"><button type="button" class="btn-secondary w-full" aria-haspopup="menu" :aria-expanded="open" @click="toggle"><PlusIcon />Tambah barang</button></template>
          </RowMenu>
          <button v-else type="button" class="btn-secondary w-full my-1.5" :aria-expanded="showServicePicker" @click="toggleServicePicker"><PlusIcon />Tambah jasa</button>
        </template>
      </section>
    </div>

    <Teleport to="body">
      <div v-if="showServicePicker" ref="serviceMenu" class="overflow-y-auto rounded-panel border border-ink-200 bg-white p-1.5 shadow-lg" :style="serviceMenuStyle">
        <button v-for="item in serviceList" :key="item.id" type="button" class="w-full rounded-lg px-3 py-2 text-left text-sm hover:bg-ink-100" @click="addServiceFromMaster(item)">
          <span class="block font-medium break-words">{{ item.name }}</span>
          <span class="block text-xs text-ink-500">{{ formatIDR(item.salePrice) }} per {{ item.unit }}</span>
        </button>
        <button type="button" class="w-full rounded-lg px-3 py-2 text-left text-sm font-medium text-accent-500 hover:bg-ink-100" @click="addCustomService">Ketik jasa lain…</button>
        <NuxtLink to="/jasa" class="block rounded-lg px-3 py-2 text-xs text-ink-500 hover:bg-ink-100">Kelola daftar jasa</NuxtLink>
      </div>
    </Teleport>

    <div v-if="showTotals && lines.length" class="flex flex-wrap justify-end gap-x-5 gap-y-1 px-4 pb-4 pt-2 text-sm sm:px-6">
      <span class="text-ink-500">Modal {{ formatIDR(totals.totalCost) }}</span>
      <span class="font-semibold">Jual {{ formatIDR(totals.totalSale) }}</span>
      <span :class="totals.margin >= 0 ? 'text-green-600' : 'text-red-600'">Laba {{ formatIDR(totals.margin) }}</span>
    </div>

    <CatalogPickerModal v-if="showCatalog" @close="showCatalog = false" @add="addCatalogItems" />
    <ProductStockPickerModal v-if="showStock" @close="showStock = false" @add="addStockProducts" />
  </div>
</template>
