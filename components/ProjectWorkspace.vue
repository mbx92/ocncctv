<script setup>
import {
  ArrowDownTrayIcon,
  ArrowPathIcon,
  ArrowUturnLeftIcon,
  CalendarDaysIcon,
  CheckIcon,
  CheckCircleIcon,
  ClipboardDocumentListIcon,
  CubeIcon,
  DocumentTextIcon,
  ExclamationTriangleIcon,
  PencilSquareIcon,
  PlayIcon,
  PlusIcon,
  PrinterIcon,
  ShoppingCartIcon,
  TrashIcon,
  TruckIcon,
  XMarkIcon
} from '@heroicons/vue/24/outline'
import { productStatusLabel, productStatusClass, normalizeProductStatus } from '~/utils/productStatus.js'
import { jobTypeLabel, jobTypeClass } from '~/utils/jobType.js'
import {
  catalogLines,
  serviceLines,
  lineAmount,
  rabLineTypeBadge,
  rabLineTypeLabel,
  rabStatusLabel,
  rabStatusBadge,
  summarizeProjectRevenue
} from '~/utils/rab.js'
import { projectSteps } from '~/utils/projectView.js'
import { shortDate } from '~/utils/dateText.js'
import { distributeWagesFromServiceSale, wageAllocationLeft } from '~/utils/projectWages.js'
import { buildProjectInvoicePreview } from '~/utils/invoiceItems.js'
import { parseQuoteStyle } from '~/utils/quoteStyle.js'
import { consumableLotItem, CONSUMABLE_LOT_NAME } from '~/utils/consumableLot.js'

const route = useRoute()
const id = route.params.id
const isAdmin = computed(() => useState('authUser').value?.role === 'admin')

const { data: product, refresh } = await useFetch(`/api/products/${id}`)
const { data: materials, refresh: refreshMaterials } = await useFetch('/api/materials')
const { data: settings } = await useFetch('/api/settings')
const { data: suppliers, refresh: refreshSuppliers } = await useFetch('/api/suppliers')
const { data: rabPurchaseStatus, refresh: refreshRabPurchaseStatus } = await useFetch(
  `/api/products/${id}/rab-purchase-status`
)
const { data: projectSales, refresh: refreshSales } = await useFetch(`/api/sales?productId=${id}`)

const info = ref({
  name: product.value?.name,
  customerName: product.value?.rab?.customerName || product.value?.customerName || '',
  description: product.value?.description,
  jobType: product.value?.jobType || 'install'
})
const savingInfo = ref(false)
const showInfo = ref(false)
const plannedStartDate = ref(product.value?.plannedStartDate || '')
const actingStatus = ref('')
const projectPhase = computed(() => normalizeProductStatus(product.value?.status))
const clientName = computed(() =>
  String(product.value?.rab?.customerName || product.value?.customerName || '').trim()
)

watch(
  () => product.value && `${product.value.name}|${product.value.customerName}|${product.value.rab?.customerName}|${product.value.description}|${product.value.jobType}|${product.value.plannedStartDate}|${product.value.status}`,
  () => {
    if (!product.value || savingInfo.value) return
    info.value = {
      name: product.value.name,
      customerName: product.value.rab?.customerName || product.value.customerName || '',
      description: product.value.description,
      jobType: product.value.jobType || 'install'
    }
    if (!actingStatus.value) plannedStartDate.value = product.value.plannedStartDate || ''
  }
)

function openInfo() {
  info.value = {
    name: product.value.name,
    customerName: clientName.value,
    description: product.value.description,
    jobType: product.value.jobType || 'install'
  }
  showInfo.value = true
}

async function saveInfo() {
  if (product.value?.rab && !String(info.value.customerName || '').trim()) {
    useToast().error('Nama pelanggan wajib karena proyek sudah punya RAB')
    return
  }
  savingInfo.value = true
  try {
    await $fetch(`/api/products/${id}`, {
      method: 'PUT',
      body: {
        name: info.value.name,
        customerName: info.value.customerName,
        description: info.value.description,
        jobType: info.value.jobType
      }
    })
    await refresh()
    showInfo.value = false
    useToast().success('Info proyek tersimpan.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyimpan')
  } finally {
    savingInfo.value = false
  }
}

async function saveSchedule() {
  actingStatus.value = 'schedule'
  try {
    await $fetch(`/api/products/${id}/schedule`, {
      method: 'PUT',
      body: { plannedStartDate: plannedStartDate.value || null }
    })
    await refresh()
    useToast().success(plannedStartDate.value ? 'Tanggal rencana tersimpan.' : 'Tanggal rencana dihapus.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyimpan tanggal')
  } finally {
    actingStatus.value = ''
  }
}

async function startProject() {
  actingStatus.value = 'start'
  try {
    await $fetch(`/api/products/${id}/start`, {
      method: 'POST',
      body: { date: todayStr(), plannedStartDate: plannedStartDate.value || null }
    })
    await refresh()
    useToast().success('Proyek dimulai.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal memulai proyek')
  } finally {
    actingStatus.value = ''
  }
}

// Barang proyek yang sudah dibeli lalu dikurangi masuk stok gudang (atau diambil lagi saat qty naik).
function notifyStockChanges(changes) {
  const parts = []
  for (const row of changes || []) {
    const unit = row.unit ? ` ${row.unit}` : ''
    if (row.returned) parts.push(`${row.name}: ${formatNumber(row.returned)}${unit} masuk stok`)
    if (row.taken) parts.push(`${row.name}: ${formatNumber(row.taken)}${unit} diambil dari stok`)
  }
  if (!parts.length) return
  useToast().info(parts.join(' · '), { title: 'Stok gudang diperbarui', duration: 8000 })
}

// Selesai: tanggal bisa dipilih (default hari ini) bila pekerjaan selesai di hari sebelumnya.
const completeDate = ref('')
function completeProject() {
  completeDate.value = todayStr()
}
async function confirmComplete() {
  const date = completeDate.value || todayStr()
  completeDate.value = ''
  actingStatus.value = 'complete'
  try {
    const done = await $fetch(`/api/products/${id}/complete`, {
      method: 'POST',
      body: { date }
    })
    await refresh()
    useToast().success('Proyek selesai.')
    notifyStockChanges(done?.stockChanges)
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyelesaikan proyek')
  } finally {
    actingStatus.value = ''
  }
}

// Buka lagi proyek selesai → Berjalan (mis. ada item susulan).
async function reopenProject() {
  const invoiced = !!projectSale.value
  const msg = invoiced
    ? `Proyek kembali ke status Berjalan agar item bisa ditambah. Invoice ${projectSale.value.invoiceNumber || ''} sudah tercatat — setelah item berubah, akan muncul pilihan hitung ulang atau tetapkan nilai invoice.`
    : 'Proyek kembali ke status Berjalan agar item bisa ditambah. Tanggal selesai dikosongkan dan diisi lagi saat ditandai selesai.'
  if (!(await useConfirm().confirm(msg, { title: 'Buka lagi proyek', confirmText: 'Buka lagi', variant: 'warning' }))) return
  actingStatus.value = 'reopen'
  try {
    await $fetch(`/api/products/${id}/reopen`, { method: 'POST' })
    await refresh()
    useToast().success('Proyek dibuka lagi — status Berjalan.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal membuka lagi proyek')
  } finally {
    actingStatus.value = ''
  }
}

// Koreksi tanggal mulai / selesai setelah proyek berjalan atau selesai.
const datesForm = ref(null)
const datesSaving = ref(false)
function openDates() {
  datesForm.value = {
    startedAt: product.value?.startedAt || '',
    completedAt: projectPhase.value === 'done' ? product.value?.completedAt || '' : null
  }
}
async function saveDates() {
  datesSaving.value = true
  try {
    const body = { startedAt: datesForm.value.startedAt }
    if (datesForm.value.completedAt !== null) body.completedAt = datesForm.value.completedAt
    await $fetch(`/api/products/${id}/dates`, { method: 'PUT', body })
    datesForm.value = null
    await refresh()
    useToast().success('Tanggal proyek diperbarui.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyimpan tanggal')
  } finally {
    datesSaving.value = false
  }
}

const rabLines = computed(() => (product.value?.rab?.lines || []).map((l) => ({ ...l, source: l.source || 'rab' })))
const extraLines = computed(() => product.value?.extraLines || [])
const extraDraft = ref((product.value?.extraLines || []).map((l) => ({ ...l })))
const rabQty = ref(Object.fromEntries((product.value?.rab?.lines || []).map((l) => [l.id, l.quantity])))
const savingExtras = ref(false)
const extraError = ref('')
const extrasLocked = computed(() => projectPhase.value === 'done')
const canEditExtras = computed(() => isAdmin.value && !extrasLocked.value)
const marginPercent = computed(() => settings.value?.defaultMarginPercent ?? 40)
const priceRounding = computed(() => settings.value?.salePriceRounding ?? 500)

// Menyimpan bagian lain (perlengkapan, DP, file) ikut memuat ulang proyek;
// item yang sudah diketik tetapi belum disimpan tidak boleh ikut hilang.
const copyLines = (rows) => (rows || []).map((l) => ({ ...l }))
const rabQtyOf = (rows) => Object.fromEntries((rows || []).map((l) => [l.id, l.quantity]))
watch(
  () => product.value?.extraLines,
  (rows, old) => {
    if (savingExtras.value || JSON.stringify(extraDraft.value) !== JSON.stringify(copyLines(old))) return
    extraDraft.value = copyLines(rows)
  }
)
watch(
  () => product.value?.rab?.lines,
  (rows, old) => {
    if (savingExtras.value || JSON.stringify(rabQty.value) !== JSON.stringify(rabQtyOf(old))) return
    rabQty.value = rabQtyOf(rows)
  }
)

const rabLive = computed(() =>
  rabLines.value.map((line) => {
    const originalQuantity = Number(line.originalQuantity ?? line.quantity) || 0
    const raw = rabQty.value[line.id]
    const quantity = Math.min(Math.max(Math.round(Number(raw ?? line.quantity) || 0), 0), originalQuantity)
    return {
      ...line,
      originalQuantity,
      quantity,
      reduced: quantity < originalQuantity,
      omitted: quantity <= 0
    }
  })
)
const scopeLines = computed(() => [...rabLive.value, ...extraDraft.value])
const goods = computed(() => catalogLines(scopeLines.value))
const canRabPurchase = computed(() => !!rabPurchaseStatus.value?.canPurchase)
const jasa = computed(() => serviceLines(scopeLines.value))
const rabGoods = computed(() => catalogLines(rabLive.value))
const rabJasa = computed(() => serviceLines(rabLive.value))

const showRabPurchase = ref(false)
const showRabSuppliers = ref(false)
const rabPurchaseDraft = ref(null)
const rabPurchaseLoading = ref(false)
const rabPurchaseSaving = ref(false)
const rabPurchaseError = ref('')
const rabPurchaseForm = ref({
  date: todayStr(),
  supplier: '',
  notes: '',
  shippingFee: 0,
  platformFee: 0
})
const rabPurchaseSelected = ref({})
const rabSupplierForm = ref({ name: '', notes: '' })
const rabSupplierError = ref('')
const rabSupplierSaving = ref(false)

function pickRabSupplier(preferred) {
  const list = suppliers.value || []
  if (preferred && list.some((s) => s.name === preferred)) return preferred
  return list[0]?.name || preferred || ''
}

function openRabSuppliers() {
  rabSupplierForm.value = { name: '', notes: '' }
  rabSupplierError.value = ''
  showRabSuppliers.value = true
}

async function saveRabSupplier() {
  rabSupplierError.value = ''
  rabSupplierSaving.value = true
  try {
    const created = await $fetch('/api/suppliers', { method: 'POST', body: rabSupplierForm.value })
    await refreshSuppliers()
    rabPurchaseForm.value.supplier = created.name
    rabSupplierForm.value = { name: '', notes: '' }
    useToast().success(`Supplier "${created.name}" ditambahkan.`)
  } catch (e) {
    rabSupplierError.value = e.data?.statusMessage || 'Gagal menambah supplier'
  } finally {
    rabSupplierSaving.value = false
  }
}

async function removeRabSupplier(s) {
  if (!(await useConfirm().confirm(`Hapus supplier "${s.name}"? Pembelian lama tetap tersimpan.`))) return
  try {
    await $fetch(`/api/suppliers/${s.id}`, { method: 'DELETE' })
    await refreshSuppliers()
    if (rabPurchaseForm.value.supplier === s.name) {
      rabPurchaseForm.value.supplier = pickRabSupplier(rabPurchaseDraft.value?.suggestedSupplier)
    }
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus')
  }
}

const rabPurchaseSelectedLines = computed(() =>
  (rabPurchaseDraft.value?.lines || []).filter(
    (line, index) => rabPurchaseSelected.value[line.key || `row:${index}`]
  )
)
const rabPurchaseSelectedCount = computed(() => rabPurchaseSelectedLines.value.length)
const rabPurchaseAllSelected = computed(() => {
  const lines = rabPurchaseDraft.value?.lines || []
  return lines.length > 0 && lines.every((line, index) => rabPurchaseSelected.value[line.key || `row:${index}`])
})
const rabPurchaseGoodsTotal = computed(() =>
  rabPurchaseSelectedLines.value.reduce(
    (sum, line) => sum + Math.round((Number(line.quantity) || 0) * (Number(line.unitPrice) || 0)),
    0
  )
)
const rabPurchaseGrandTotal = computed(() => {
  const shipping = Math.max(Math.round(Number(rabPurchaseForm.value.shippingFee) || 0), 0)
  const platform = Math.max(Math.round(Number(rabPurchaseForm.value.platformFee) || 0), 0)
  return rabPurchaseGoodsTotal.value + shipping + platform
})
const rabPurchaseNewCount = computed(
  () => rabPurchaseSelectedLines.value.filter((line) => line.matchStatus === 'missing').length
)
const rabPurchaseSkippedCount = computed(() => (rabPurchaseDraft.value?.skippedLines || []).length)

function rabLineKey(line, index) {
  return line.key || `row:${index}`
}

function initRabPurchaseSelection(draft) {
  const next = {}
  for (const [index, line] of (draft?.lines || []).entries()) {
    next[rabLineKey(line, index)] = !line.stockCovered
  }
  rabPurchaseSelected.value = next
}

function toggleRabPurchaseLine(line, index, checked) {
  rabPurchaseSelected.value = {
    ...rabPurchaseSelected.value,
    [rabLineKey(line, index)]: checked
  }
}

function selectAllRabPurchaseLines(on) {
  const next = {}
  for (const [index, line] of (rabPurchaseDraft.value?.lines || []).entries()) {
    next[rabLineKey(line, index)] = on
  }
  rabPurchaseSelected.value = next
}

async function openRabPurchase() {
  rabPurchaseError.value = ''
  rabPurchaseLoading.value = true
  showRabPurchase.value = true
  try {
    const draft = await $fetch(`/api/products/${id}/rab-purchase-draft`)
    rabPurchaseDraft.value = draft
    initRabPurchaseSelection(draft)
    rabPurchaseForm.value = {
      date: todayStr(),
      supplier: pickRabSupplier(draft.suggestedSupplier),
      notes: `Kebutuhan proyek · ${draft.projectName || product.value?.name || ''}`,
      shippingFee: 0,
      platformFee: 0
    }
  } catch (e) {
    rabPurchaseError.value = e.data?.statusMessage || 'Gagal memuat kebutuhan RAB'
    rabPurchaseDraft.value = null
  } finally {
    rabPurchaseLoading.value = false
  }
}

function closeRabPurchase() {
  showRabPurchase.value = false
  rabPurchaseDraft.value = null
  rabPurchaseSelected.value = {}
  rabPurchaseError.value = ''
}

async function submitRabPurchase() {
  rabPurchaseError.value = ''
  const selectedKeys = (rabPurchaseDraft.value?.lines || [])
    .map((line, index) => (rabPurchaseSelected.value[rabLineKey(line, index)] ? rabLineKey(line, index) : null))
    .filter(Boolean)
  if (!selectedKeys.length) {
    rabPurchaseError.value = 'Centang minimal satu barang untuk pesanan ini.'
    return
  }
  rabPurchaseSaving.value = true
  try {
    const res = await $fetch(`/api/products/${id}/purchases/from-rab`, {
      method: 'POST',
      body: {
        ...rabPurchaseForm.value,
        selectedKeys,
        createMissingPackaging: true,
        category: 'packaging'
      }
    })
    await refreshRabPurchaseStatus()
    try {
      const draft = await $fetch(`/api/products/${id}/rab-purchase-draft`)
      rabPurchaseDraft.value = draft
      initRabPurchaseSelection(draft)
      rabPurchaseForm.value = {
        ...rabPurchaseForm.value,
        shippingFee: 0,
        platformFee: 0,
        notes: `Kebutuhan proyek · ${draft.projectName || product.value?.name || ''}`
      }
      const left = draft.lines?.length || 0
      useToast().success(
        left
          ? `Pembelian tercatat · ${formatIDR(res.purchase?.totalAmount || 0)}. ${left} barang tersisa untuk pesanan berikutnya.`
          : `Pembelian tercatat · ${formatIDR(res.purchase?.totalAmount || 0)}`
      )
    } catch {
      useToast().success(`Pembelian tercatat · ${formatIDR(res.purchase?.totalAmount || 0)}`)
      closeRabPurchase()
    }
  } catch (e) {
    rabPurchaseError.value = e.data?.statusMessage || 'Gagal mencatat pembelian'
  } finally {
    rabPurchaseSaving.value = false
  }
}

function setRabQty(line, value) {
  const original = Number(line.originalQuantity ?? line.quantity) || 0
  rabQty.value = {
    ...rabQty.value,
    [line.id]: Math.min(Math.max(Math.round(Number(value) || 0), 0), original)
  }
}
function omitRabLine(line) {
  setRabQty(line, 0)
}
function restoreRabLine(line) {
  setRabQty(line, line.originalQuantity ?? line.quantity)
}

function mapWageRow(w) {
  return {
    ...w,
    technicianId: w?.technicianId != null && w.technicianId !== '' ? String(w.technicianId) : ''
  }
}
const { data: technicians, refresh: refreshTechnicians } = await useFetch('/api/technicians')
const wageRows = ref((product.value?.wages || []).map(mapWageRow))
watch(
  () => product.value?.wages,
  (rows) => {
    wageRows.value = (rows || []).map(mapWageRow)
  }
)
const savingWages = ref(false)
const wageMsg = ref('')
const showWages = ref(false)
const showTechnicians = ref(false)
const wageAssignIndex = ref(null)

function openWages() {
  wageRows.value = (product.value?.wages || []).map(mapWageRow)
  if (!wageRows.value.length) addWageRow()
  wageMsg.value = ''
  showWages.value = true
}
function closeWages() {
  showWages.value = false
  wageRows.value = (product.value?.wages || []).map(mapWageRow)
}
// Upah tersimpan beserta status bayarnya dari Pengeluaran kategori teknisi.
const wageList = computed(() =>
  (product.value?.wages || []).map((w) => {
    const amount = Math.max(Math.round(Number(w.amount) || 0), 0)
    const paid = Number(product.value?.paidWages?.[w.technicianId]) || 0
    const left = Math.max(amount - paid, 0)
    return {
      ...w,
      amount,
      left,
      status: !amount ? 'Belum diisi' : !left ? 'Sudah dibayar' : paid ? `Kurang ${formatIDR(left)}` : 'Belum dibayar',
      badge: !amount ? 'bg-ink-100 text-ink-600' : left ? 'bg-amber-100 text-amber-800' : 'bg-green-100 text-green-700',
      payTo: isAdmin.value && left && w.technicianId ? `/expenses?baru=1&teknisi=${w.technicianId}&proyek=${id}` : ''
    }
  })
)

function addWageRow() {
  wageRows.value.push({ technicianId: '', name: '', amount: 0 })
}

function techniciansFor(index) {
  const used = new Set(
    wageRows.value.map((r, i) => (i === index ? '' : String(r.technicianId || ''))).filter(Boolean)
  )
  return (technicians.value || []).filter((t) => !used.has(String(t.id)))
}

function onWageTechnician(row) {
  const t = (technicians.value || []).find((x) => String(x.id) === String(row.technicianId))
  row.name = t?.name || ''
}

function openTechnicians(rowIndex) {
  wageAssignIndex.value = rowIndex
  showTechnicians.value = true
}

function closeTechnicians() {
  showTechnicians.value = false
  refreshTechnicians()
}

async function onTechnicianCreated(created) {
  await refreshTechnicians()
  const idx = wageAssignIndex.value
  const row = idx != null ? wageRows.value[idx] : null
  if (row && created?.id != null) {
    row.technicianId = String(created.id)
    row.name = created.name
  }
}

const materialUsages = computed(() => product.value?.materialUsages || [])
const materialUsageSummary = computed(() => {
  const grouped = new Map()
  for (const row of materialUsages.value) {
    const key = Number(row.materialId) || row.materialName
    const current = grouped.get(key) || {
      materialId: key,
      name: row.materialName,
      unit: row.unit,
      quantity: 0,
      amount: 0
    }
    current.quantity += Math.max(Math.round(Number(row.quantity) || 0), 0)
    current.amount += Math.max(Math.round(Number(row.amount) || 0), 0)
    grouped.set(key, current)
  }
  return [...grouped.values()]
})
const materialCost = computed(() =>
  materialUsages.value.reduce((sum, row) => {
    const stored = Math.max(Math.round(Number(row.amount) || 0), 0)
    if (stored > 0) return sum + stored
    const qty = Math.max(Math.round(Number(row.quantity) || 0), 0)
    const material = (materials.value || []).find((item) => Number(item.id) === Number(row.materialId))
    const price = Math.max(Math.round(Number(material?.pricePerUnit || row.unitPrice) || 0), 0)
    return sum + qty * price
  }, 0)
)
const consumableLot = computed(() =>
  consumableLotItem(materialCost.value, settings.value, product.value?.consumableLotSale)
)

async function onChecklistSaved(saved) {
  await Promise.all([refresh(), refreshMaterials(), refreshSales()])
  await promptSaleResync(saved?.saleSync || product.value?.saleSync)
}

const saleSync = computed(() => product.value?.saleSync || null)
const saleOutOfSync = computed(() => !!saleSync.value?.outOfSync)
const recallingSale = ref(false)

async function recallSale() {
  const saleId = projectSale.value?.id || saleSync.value?.saleId
  if (!saleId || recallingSale.value) return
  recallingSale.value = true
  try {
    await $fetch(`/api/sales/${saleId}/resync`, { method: 'POST' })
    await Promise.all([refresh(), refreshSales()])
    useToast().success('Perhitungan penjualan diperbarui dari lingkup terbaru.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghitung ulang penjualan')
  } finally {
    recallingSale.value = false
  }
}

async function keepSaleInvoice() {
  const saleId = projectSale.value?.id || saleSync.value?.saleId
  if (!saleId || recallingSale.value) return
  recallingSale.value = true
  try {
    await $fetch(`/api/sales/${saleId}/keep-invoice`, { method: 'POST' })
    await Promise.all([refresh(), refreshSales()])
    useToast().success('Nilai invoice dikunci sesuai yang sudah diterbitkan.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal mengunci nilai invoice')
  } finally {
    recallingSale.value = false
  }
}

async function promptSaleResync(sync) {
  if (!sync?.outOfSync || !isAdmin.value) return
  const invoice = sync.invoiceNumber ? `Invoice ${sync.invoiceNumber}` : 'Invoice penjualan'
  const ok = await useConfirm().confirm(
    `${invoice} sudah tercatat ${formatIDR(sync.recorded)}.\n\nItem yang dipakai sekarang mengubah tagihan menjadi ${formatIDR(sync.current)}.\n\nHitung ulang hanya jika invoice ini belum dibayar.`,
    {
      title: 'Hitung ulang penjualan',
      variant: 'warning',
      confirmText: 'Hitung ulang',
      cancelText: 'Nanti'
    }
  )
  if (ok) await recallSale()
}
const projectExpenses = computed(() => product.value?.projectExpenses || [])

// ---------- Komisi: dicatat sebagai pengeluaran kategori Komisi yang ditautkan ke proyek ----------
const COMMISSION_PREFIX = 'Komisi '
const commissionCategory = ref('commission')
const isCommission = (row) => row.category === commissionCategory.value || String(row.categoryName || '').toLowerCase() === 'komisi'
const commissionRows = computed(() => projectExpenses.value.filter(isCommission))
const otherExpenses = computed(() => projectExpenses.value.filter((row) => !isCommission(row)))
const commissionTotal = computed(() => commissionRows.value.reduce((sum, row) => sum + (Number(row.allocatedAmount ?? row.amount) || 0), 0))
const otherExpenseTotal = computed(() => Math.max(liveFinance.value.expenseTotal - commissionTotal.value, 0))
// "Komisi untuk Andi — Proyek X" → "Andi"
function commissionPayee(row) {
  const m = String(row.description || '').match(/^Komisi untuk (.+?)(?: — .*)?$/)
  return m ? m[1] : row.description
}
const commissionForm = ref(null)
const savingCommission = ref(false)
async function openCommission() {
  try {
    const cats = await $fetch('/api/expense-categories')
    const found = (cats || []).find((c) => c.key === 'commission') || (cats || []).find((c) => String(c.name).toLowerCase() === 'komisi')
    if (found) commissionCategory.value = found.key
  } catch {}
  commissionForm.value = { payee: '', mode: 'amount', percent: 5, amount: 0, date: todayStr(), notes: '' }
}
const commissionBase = computed(() => liveFinance.value.revenue)
watch(
  () => commissionForm.value && [commissionForm.value.mode, commissionForm.value.percent, commissionBase.value],
  () => {
    const f = commissionForm.value
    if (f?.mode === 'percent') f.amount = Math.round((commissionBase.value * (Number(f.percent) || 0)) / 100)
  }
)
async function saveCommission() {
  const f = commissionForm.value
  savingCommission.value = true
  try {
    const pct = f.mode === 'percent' ? ` (${f.percent}% dari pendapatan)` : ''
    const notes = f.notes.trim() ? ` · ${f.notes.trim()}` : ''
    await $fetch('/api/expenses', {
      method: 'POST',
      body: {
        date: f.date,
        category: commissionCategory.value,
        description: `${COMMISSION_PREFIX}untuk ${f.payee.trim()} — ${product.value.name}${pct}${notes}`,
        amount: f.amount,
        relatedProductId: id
      }
    })
    commissionForm.value = null
    await refresh()
    useToast().success('Komisi dicatat di Pengeluaran (kategori Komisi).')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyimpan komisi')
  } finally {
    savingCommission.value = false
  }
}
async function removeCommission(row) {
  if (!(await useConfirm().confirm(`Hapus komisi ${commissionPayee(row)} ${formatIDR(row.amount)}? Catatan di Pengeluaran ikut terhapus.`, { title: 'Hapus komisi' }))) return
  try {
    await $fetch(`/api/expenses/${row.id}`, { method: 'DELETE' })
    await refresh()
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menghapus komisi')
  }
}
const projectSale = computed(() => (projectSales.value || [])[0] || null)
const saleDiscount = computed(() => Math.max(Math.round(Number(projectSale.value?.discountAmount) || 0), 0))
const liveFinance = computed(() =>
  summarizeProjectRevenue(
    scopeLines.value,
    wageRows.value,
    materialCost.value,
    consumableLot.value.amount,
    projectExpenses.value,
    saleDiscount.value
  )
)
const jasaLines = computed(() => serviceLines(scopeLines.value).filter((line) => (Number(line.quantity) || 0) > 0))
const wageUnallocated = computed(() => wageAllocationLeft(liveFinance.value.netService, wageRows.value))
const financeMargin = computed(() => {
  const revenue = liveFinance.value.revenue
  if (!revenue) return null
  return Math.round((liveFinance.value.profit / revenue) * 100)
})
const previewLines = computed(() => scopeLines.value.slice(0, 12))
const extraLineCount = computed(() => Math.max(scopeLines.value.length - previewLines.value.length, 0))

async function saveWages() {
  savingWages.value = true
  wageMsg.value = ''
  try {
    await $fetch(`/api/products/${id}/wages`, {
      method: 'PUT',
      body: { wages: wageRows.value }
    })
    await refresh()
    showWages.value = false
    useToast().success('Upah teknisi tersimpan.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyimpan upah')
  } finally {
    savingWages.value = false
  }
}

function autoDivideWages() {
  const eligible = wageRows.value.filter((row) => row.technicianId)
  if (!eligible.length) {
    useToast().error('Tambah teknisi dulu sebelum bagi otomatis.')
    return
  }
  if (!liveFinance.value.serviceSale) {
    useToast().error('Belum ada pendapatan jasa di RAB proyek ini.')
    return
  }
  const pool = liveFinance.value.netService
  if (pool <= 0) {
    useToast().error('Perlengkapan terpakai sudah menutup pendapatan jasa.')
    return
  }
  wageRows.value = distributeWagesFromServiceSale(pool, wageRows.value)
  wageMsg.value = liveFinance.value.materialCost
    ? `Upah dibagi rata dari jasa ${formatIDR(liveFinance.value.serviceSale)} setelah perlengkapan ${formatIDR(liveFinance.value.materialCost)}.`
    : `Upah dibagi rata dari jasa ${formatIDR(liveFinance.value.serviceSale)}.`
  setTimeout(() => (wageMsg.value = ''), 4000)
}


const DP_METHODS = [
  { id: 'transfer', label: 'Transfer' },
  { id: 'cash', label: 'Tunai' },
  { id: 'other', label: 'Lainnya' }
]

function mapDpRow(row) {
  return {
    id: row?.id || null,
    receipt: row?.receipt || null,
    date: String(row?.date || '').slice(0, 10) || todayStr(),
    amount: Math.max(Math.round(Number(row?.amount) || 0), 0),
    method: DP_METHODS.some((m) => m.id === row?.method) ? row.method : 'transfer',
    notes: row?.notes || ''
  }
}

const dpRows = ref((product.value?.downPayments || []).map(mapDpRow))
watch(
  () => product.value?.downPayments,
  (rows) => {
    dpRows.value = (rows || []).map(mapDpRow)
  }
)
const savingDp = ref(false)
const showDp = ref(false)
function openDp(add = false) {
  dpRows.value = (product.value?.downPayments || []).map(mapDpRow)
  if (add || !dpRows.value.length) addDpRow()
  showDp.value = true
}
function closeDp() {
  showDp.value = false
  dpRows.value = (product.value?.downPayments || []).map(mapDpRow)
}
const dpList = computed(() => (product.value?.downPayments || []).map(mapDpRow))
const dpMethodLabel = (method) => (DP_METHODS.find((m) => m.id === method)?.label || '').toLowerCase()

function addDpRow() {
  dpRows.value.push({ id: null, receipt: null, date: todayStr(), amount: 0, method: 'transfer', notes: '' })
}

const liveDpTotal = computed(() =>
  dpRows.value.reduce((sum, row) => sum + Math.max(Math.round(Number(row.amount) || 0), 0), 0)
)
const liveDue = computed(() => Math.max(liveFinance.value.revenue - liveDpTotal.value, 0))
// Invoice penjualan proyek sudah lunas → tidak ada sisa tagihan lagi.
const salePaid = computed(() => projectSale.value?.paymentStatus === 'paid')
const outstanding = computed(() => (salePaid.value ? 0 : liveDue.value))
// Nominal pelunasan = tagihan invoice setelah dipotong DP.
const settlement = computed(() => {
  if (!salePaid.value) return null
  const s = projectSale.value
  const method = { cash: 'Tunai', transfer: 'Transfer', other: 'Lainnya' }[s.paymentMethod] || ''
  return { amount: Math.max(Number(s.dueAmount) || 0, 0), paidAt: s.paidAt, method }
})

async function saveDownPayments() {
  savingDp.value = true
  try {
    await $fetch(`/api/products/${id}/down-payments`, {
      method: 'PUT',
      body: {
        matchById: true,
        downPayments: dpRows.value.map(({ receipt: _receipt, ...row }) => row)
      }
    })
    await refresh()
    showDp.value = false
    useToast().success('DP proyek tersimpan. Invoice akan memotong tagihan.')
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menyimpan DP')
  } finally {
    savingDp.value = false
  }
}

// DP lama (sebelum fitur kwitansi) belum punya kwitansi — terbitkan manual.
const issuingDpId = ref(null)
async function issueDpReceipt(row) {
  issuingDpId.value = row.id
  try {
    const r = await $fetch(`/api/products/${id}/down-payments/${row.id}/receipt`, { method: 'POST' })
    useToast().success(`Kwitansi ${r.number} diterbitkan.`)
    await refresh()
  } catch (e) {
    useToast().error(e.data?.statusMessage || 'Gagal menerbitkan kwitansi')
  } finally {
    issuingDpId.value = null
  }
}

async function saveExtras() {
  extraError.value = ''
  savingExtras.value = true
  try {
    const saved = await $fetch(`/api/products/${id}/extra-lines`, {
      method: 'PUT',
      body: {
        lines: extraDraft.value,
        adjustments: rabLive.value.map((line) => ({
          customOrderLineId: line.id,
          quantity: line.quantity
        }))
      }
    })
    await Promise.all([refresh(), refreshRabPurchaseStatus(), refreshSales()])
    extraDraft.value = copyLines(product.value?.extraLines)
    rabQty.value = rabQtyOf(product.value?.rab?.lines)
    useToast().success('Lingkup proyek tersimpan')
    notifyStockChanges(saved?.stockChanges)
    await promptSaleResync(saved?.saleSync)
  } catch (e) {
    extraError.value = e.data?.statusMessage || 'Gagal menyimpan item tambahan'
  } finally {
    savingExtras.value = false
  }
}

const { data: files, refresh: refreshFiles } = await useFetch(`/api/products/${id}/files`)
const fileCount = computed(() => files.value?.length || 0)
const fileInput = ref(null)
const uploading = ref(false)
const uploadProgress = ref('')
const uploadPercent = ref(0)
const uploadError = ref('')
const previewFile = ref(null)

function fileExt(name) {
  return (String(name || '').split('.').pop() || '').toUpperCase()
}
function isModel(name) {
  return /\.(stl|obj|3mf|glb|gltf)$/i.test(name || '')
}
function isImage(name) {
  return /\.(png|jpe?g|webp|gif)$/i.test(name || '')
}
function isPdf(name) {
  return /\.pdf$/i.test(name || '')
}

function uploadOneFile(file, onProgress) {
  return new Promise((resolve, reject) => {
    const xhr = new XMLHttpRequest()
    const form = new FormData()
    form.append('file', file)
    xhr.open('POST', `/api/products/${id}/files`)
    xhr.withCredentials = true
    xhr.upload.onprogress = (e) => {
      if (e.lengthComputable && e.total > 0) onProgress(e.loaded / e.total)
      else onProgress(0)
    }
    xhr.onload = () => {
      let body = null
      try {
        body = xhr.responseText ? JSON.parse(xhr.responseText) : null
      } catch {
        body = null
      }
      if (xhr.status >= 200 && xhr.status < 300) {
        onProgress(1)
        resolve(body)
        return
      }
      reject(new Error(body?.statusMessage || body?.message || `Upload gagal (${xhr.status})`))
    }
    xhr.onerror = () => reject(new Error('Koneksi upload gagal'))
    xhr.onabort = () => reject(new Error('Upload dibatalkan'))
    xhr.send(form)
  })
}

const dragging = ref(false)
function dropFiles(event) {
  dragging.value = false
  if (!uploading.value) uploadFile(Array.from(event.dataTransfer?.files || []))
}

async function uploadFile(source) {
  const selected = Array.isArray(source) ? source : Array.from(source?.target?.files || [])
  if (!selected.length) return

  uploading.value = true
  uploadError.value = ''
  uploadProgress.value = ''
  uploadPercent.value = 0
  const errors = []
  let lastUploaded = null
  const total = selected.length

  try {
    for (let i = 0; i < total; i++) {
      const file = selected[i]
      uploadProgress.value =
        total === 1 ? `Mengunggah ${file.name}` : `Mengunggah ${i + 1}/${total}: ${file.name}`
      try {
        lastUploaded = await uploadOneFile(file, (ratio) => {
          uploadPercent.value = Math.min(100, Math.round(((i + ratio) / total) * 100))
        })
        uploadPercent.value = Math.min(100, Math.round(((i + 1) / total) * 100))
      } catch (e) {
        errors.push(`${file.name}: ${e.message || 'gagal'}`)
        uploadPercent.value = Math.min(100, Math.round(((i + 1) / total) * 100))
      }
    }
    await refreshFiles()
    if (errors.length) {
      uploadError.value =
        errors.length === total
          ? `Semua upload gagal.\n${errors.join('\n')}`
          : `${errors.length} dari ${total} file gagal.\n${errors.join('\n')}`
    } else if (total > 1) {
      useToast().success(`${total} file berhasil diunggah.`)
    } else if (total === 1 && lastUploaded) {
      useToast().success(`File "${lastUploaded.filename}" berhasil diunggah.`)
    }
  } finally {
    uploading.value = false
    uploadProgress.value = ''
    uploadPercent.value = 0
    if (fileInput.value) fileInput.value.value = ''
  }
}

function downloadFile(f) {
  window.location.assign(`/api/files/${f.id}?download=1`)
}

async function deleteFile(f) {
  if (!(await useConfirm().confirm(`Hapus file "${f.filename}"?`))) return
  await $fetch(`/api/files/${f.id}`, { method: 'DELETE' })
  if (previewFile.value?.id === f.id) previewFile.value = null
  await refreshFiles()
}

const renameTarget = ref(null)
const renameName = ref('')
const renameSaving = ref(false)
const renameError = ref('')

function fileStem(name) {
  const raw = String(name || '')
  const i = raw.lastIndexOf('.')
  return i > 0 ? raw.slice(0, i) : raw
}

function openRename(f) {
  renameTarget.value = f
  renameName.value = fileStem(f.filename)
  renameError.value = ''
}

function closeRename() {
  renameTarget.value = null
  renameName.value = ''
  renameError.value = ''
}

async function saveRename() {
  const f = renameTarget.value
  if (!f) return
  renameSaving.value = true
  renameError.value = ''
  try {
    const updated = await $fetch(`/api/files/${f.id}`, {
      method: 'PUT',
      body: { filename: renameName.value }
    })
    await refreshFiles()
    if (previewFile.value?.id === f.id) previewFile.value = { ...previewFile.value, filename: updated.filename }
    closeRename()
    useToast().success('Nama file diubah.')
  } catch (e) {
    renameError.value = e.data?.statusMessage || 'Gagal mengubah nama'
  } finally {
    renameSaving.value = false
  }
}

function formatSize(bytes) {
  if (bytes >= 1024 * 1024) return (bytes / 1024 / 1024).toFixed(1) + ' MB'
  if (bytes >= 1024) return (bytes / 1024).toFixed(0) + ' KB'
  return bytes + ' B'
}

const router = useRouter()
const invoicePreview = computed(() =>
  buildProjectInvoicePreview({
    product: product.value,
    settings: settings.value,
    rabLines: rabLive.value,
    extraLines: extraDraft.value,
    sale: projectSale.value,
    downPayment: liveDpTotal.value,
    date: todayStr(),
    consumableLot: consumableLot.value
  })
)
const invoiceStyle = computed({
  get: () => parseQuoteStyle(route.query.tampilan),
  set(value) {
    const query = { ...route.query }
    if (value === 'resmi') query.tampilan = 'resmi'
    else delete query.tampilan
    router.replace({ query })
  }
})

const tabs = computed(() => [
  { id: 'info', label: 'Ringkasan' },
  { id: 'items', label: 'Item', count: goods.value.length + jasa.value.length || null },
  { id: 'invoice', label: 'Invoice' },
  { id: 'revenue', label: 'Revenue & upah' },
  { id: 'files', label: 'File', count: fileCount.value || null }
])

// Tab Item: satu tabel item RAB + filter; tambahan & consumable ikut filter yang sama.
const itemFilter = ref('all')
const rabItemRows = computed(() => [
  ...rabGoods.value.map((line) => ({ line, kind: 'goods' })),
  ...rabJasa.value.map((line) => ({ line, kind: 'service' }))
].filter((r) => itemFilter.value === 'all' || r.kind === itemFilter.value))
const itemFilters = computed(() => [
  { id: 'all', label: 'Semua', count: rabGoods.value.length + rabJasa.value.length + extraDraft.value.length },
  ...(product.value?.rab ? [
    { id: 'goods', label: 'Barang', count: rabGoods.value.length },
    { id: 'service', label: 'Jasa', count: rabJasa.value.length }
  ] : []),
  { id: 'extra', label: 'Tambahan', count: extraDraft.value.length },
  { id: 'consumable', label: 'Perlengkapan' }
])
const today = todayStr()
const steps = computed(() => projectSteps({ project: product.value, sale: projectSale.value, today }))
const paidTotal = computed(() => Math.max(liveFinance.value.revenue - outstanding.value, 0))
const headerMenu = computed(() => [
  isAdmin.value && { label: 'Ubah info', icon: PencilSquareIcon, onClick: openInfo },
  isAdmin.value && ['in_progress', 'done'].includes(projectPhase.value) && { label: 'Ubah tanggal', icon: CalendarDaysIcon, onClick: openDates },
  product.value?.rab && { label: 'Buka RAB', icon: ClipboardDocumentListIcon, to: `/rab/${product.value.rab.id}` },
  canRabPurchase.value && { label: 'Beli kebutuhan', icon: TruckIcon, onClick: openRabPurchase },
  isAdmin.value && projectPhase.value === 'done' && { label: 'Buka lagi proyek', icon: ArrowUturnLeftIcon, disabled: !!actingStatus.value, onClick: reopenProject }
])
// Rincian dari pendapatan sampai laba, untuk tab Revenue & upah.
const profitRows = computed(() => {
  const f = liveFinance.value
  return [
    { label: 'Barang', note: `${CONSUMABLE_LOT_NAME} ${formatIDR(f.lotSale)} sudah termasuk`, value: f.goodsSale },
    { label: 'Jasa', value: f.serviceSale },
    f.discountAmount && { label: projectSale.value?.discountKind === 'percent' && projectSale.value?.discountPercent ? `Diskon ${projectSale.value.discountPercent}%` : 'Diskon', value: -f.discountAmount },
    { label: 'Total pendapatan', value: f.revenue, strong: true },
    { label: 'Modal barang', note: f.materialCost ? `termasuk perlengkapan terpakai ${formatIDR(f.materialCost)}` : '', value: -f.goodsCost },
    { label: 'Upah teknisi', value: -f.wageTotal },
    commissionTotal.value && { label: 'Komisi', value: -commissionTotal.value },
    otherExpenseTotal.value && { label: 'Pengeluaran terkait', value: -otherExpenseTotal.value },
    { label: 'Laba proyek', value: f.profit, strong: true, bad: f.profit < 0 }
  ].filter(Boolean)
})
const rabRowActions = (line) => [
  line.omitted
    ? { label: 'Pulihkan item', icon: ArrowUturnLeftIcon, onClick: () => restoreRabLine(line) }
    : { label: 'Batalkan item', icon: XMarkIcon, danger: true, onClick: () => omitRabLine(line) }
]
function openConsumables() {
  itemFilter.value = 'consumable'
  tab.value = 'items'
}
const serviceLeft = computed(() => liveFinance.value.netService - liveFinance.value.wageTotal)
const qtyDelta = (line) => (Number(line.quantity) || 0) - (Number(line.originalQuantity) || 0)
const tab = computed({
  get() {
    const raw = String(route.query.tab || 'info')
    const mapped = raw === 'recipe' ? 'items' : raw === 'hpp' ? 'revenue' : raw
    return tabs.value.some((t) => t.id === mapped) ? mapped : 'info'
  },
  set(id) {
    router.replace({ query: { ...route.query, tab: id } })
  }
})

watch(
  tab,
  (id) => {
    if (id === 'items' || id === 'invoice' || id === 'revenue') refreshMaterials()
  },
  { immediate: true }
)

// HP: tab yang aktif bisa berada di luar layar.
const tabBar = ref(null)
function showActiveTab() {
  const bar = tabBar.value
  const active = bar?.querySelector('.tab--active')
  if (active) bar.scrollLeft = active.offsetLeft - (bar.clientWidth - active.offsetWidth) / 2
}
onMounted(showActiveTab)
watch(tab, showActiveTab, { flush: 'post' })
</script>

<template>
  <div v-if="product" class="space-y-3 md:space-y-4">
    <!-- Kepala halaman (semua tab) -->
    <div>
      <NuxtLink to="/projects" class="link-action">‹ Proyek</NuxtLink>
      <div class="mt-0.5 flex items-start justify-between gap-3">
        <div class="min-w-0">
          <h1 class="page-title break-words">{{ product.name }}</h1>
        </div>
        <div class="flex shrink-0 items-center gap-2">
          <NuxtLink v-if="product.rab" :to="`/rab/${product.rab.id}`" class="btn-secondary hidden lg:inline-flex"><ClipboardDocumentListIcon />Buka RAB</NuxtLink>
          <button v-if="canRabPurchase" type="button" class="btn-secondary hidden lg:inline-flex" @click="openRabPurchase"><TruckIcon />Beli kebutuhan</button>
          <button v-if="projectPhase === 'in_progress'" type="button" class="btn-primary" :disabled="!!actingStatus" @click="completeProject">
            <CheckIcon /><template v-if="actingStatus === 'complete'">Menyimpan…</template><template v-else><span class="hidden sm:inline">Tandai selesai</span><span class="sm:hidden">Selesai</span></template>
          </button>
          <RowMenu :items="headerMenu" label="Aksi proyek" />
        </div>
      </div>
      <div class="mt-1 flex flex-wrap items-center gap-2 text-sm text-ink-500">
        <span v-if="clientName">{{ clientName }}</span>
        <span class="badge" :class="productStatusClass(product.status)">{{ productStatusLabel[product.status] || product.status }}</span>
        <span v-if="product.jobType" class="badge" :class="jobTypeClass(product.jobType)">{{ jobTypeLabel[product.jobType] }}</span>
        <span v-if="product.rab" class="badge" :class="rabStatusBadge[product.rab.status]">RAB {{ rabStatusLabel[product.rab.status].toLowerCase() }}</span>
        <span v-else class="badge bg-ink-200 text-ink-600">{{ product.erpProjectId ? 'Dari ERP' : 'Tanpa RAB' }}</span>
      </div>
    </div>

    <ProjectProgressPanel
      :steps="steps"
      :revenue="liveFinance.revenue"
      :paid="paidTotal"
      :remaining="outstanding"
      :profit="liveFinance.profit"
      :margin="financeMargin"
    />

    <div v-if="projectPhase === 'waiting' || projectPhase === 'pending'" class="panel p-4 sm:px-6 flex flex-col gap-3 sm:flex-row sm:items-end">
      <div class="date-field sm:max-w-[14rem]">
        <label class="label">Rencana mulai</label>
        <DateInput v-model="plannedStartDate" />
      </div>
      <div class="flex flex-wrap gap-2">
        <button type="button" class="btn-secondary" :disabled="!!actingStatus || plannedStartDate === (product.plannedStartDate || '')" @click="saveSchedule">{{ actingStatus === 'schedule' ? 'Menyimpan…' : 'Simpan tanggal' }}</button>
        <button type="button" class="btn-primary" :disabled="!!actingStatus" @click="startProject"><PlayIcon />{{ actingStatus === 'start' ? 'Memulai…' : 'Mulai proyek' }}</button>
      </div>
      <p v-if="projectPhase === 'pending'" class="text-sm text-ink-500 sm:ml-auto sm:self-center sm:max-w-xs">Masuk dari ERP. Periksa item dan upah dulu, lalu mulai.</p>
    </div>

    <div v-if="saleOutOfSync" class="rounded-card bg-amber-50 p-4 sm:px-6 flex flex-col gap-3 lg:flex-row lg:items-center" role="status">
      <ExclamationTriangleIcon class="hidden lg:block w-5 h-5 shrink-0 text-amber-700" />
      <p class="text-sm text-amber-900 flex-1">
        {{ saleSync.invoiceNumber ? `Invoice ${saleSync.invoiceNumber}` : 'Invoice penjualan' }} tercatat {{ formatIDR(saleSync.recorded) }}, item sekarang {{ formatIDR(saleSync.current) }}.
        Hitung ulang jika belum ditagih, atau pertahankan nilainya jika sudah dibayar.
      </p>
      <div v-if="isAdmin" class="flex flex-wrap gap-2 shrink-0">
        <button type="button" class="btn-secondary" :disabled="recallingSale" @click="keepSaleInvoice">Tetap nilai invoice</button>
        <button type="button" class="btn-secondary" :disabled="recallingSale" @click="recallSale"><ArrowPathIcon :class="recallingSale ? 'animate-spin' : ''" />{{ recallingSale ? 'Menyimpan…' : 'Hitung ulang' }}</button>
      </div>
    </div>

    <div ref="tabBar" class="tab-bar" role="group" aria-label="Bagian proyek">
      <button v-for="t in tabs" :key="t.id" type="button" class="tab" :class="tab === t.id ? 'tab--active' : ''" :aria-pressed="tab === t.id" @click="tab = t.id">
        {{ t.label }}<span v-if="t.count" class="text-xs font-medium" :class="tab === t.id ? 'text-accent-500' : 'text-ink-500'">{{ t.count }}</span>
      </button>
    </div>

    <!-- Ringkasan -->
    <div v-if="tab === 'info'" class="grid grid-cols-1 lg:grid-cols-3 gap-3 md:gap-4 items-start">
      <section class="panel p-4 md:p-6 lg:col-span-2 min-w-0">
        <div class="flex items-center justify-between gap-3">
          <h2 class="panel-title">Lingkup pekerjaan</h2>
          <button type="button" class="link-action" @click="tab = 'items'">{{ canEditExtras ? 'Ubah item' : 'Lihat item' }}</button>
        </div>
        <ul v-if="previewLines.length" class="mt-1 divide-y divide-ink-200">
          <li v-for="line in previewLines" :key="line.id || `${line.source}-${line.lineType}-${line.name}`" class="flex items-center gap-3 py-2.5">
            <span class="hidden sm:block w-16 shrink-0"><span class="badge" :class="rabLineTypeBadge(line.lineType)">{{ rabLineTypeLabel(line.lineType) }}</span></span>
            <div class="min-w-0 flex-1">
              <p class="text-sm font-semibold break-words" :class="line.omitted ? 'line-through text-ink-400' : ''">{{ line.name }}</p>
              <p class="text-xs text-ink-500">
                {{ formatNumber(line.quantity) }}{{ line.unit ? ` ${line.unit}` : '' }} × {{ formatIDR(line.salePrice) }}<template v-if="line.source === 'extra'">, di luar RAB</template><span v-else-if="line.omitted" class="text-amber-700">, dibatalkan</span><span v-else-if="line.reduced" class="text-amber-700">, di RAB {{ formatNumber(line.originalQuantity) }}</span>
              </p>
            </div>
            <span class="shrink-0 text-sm font-medium">{{ formatIDR(lineAmount(line)) }}</span>
          </li>
          <li v-if="extraLineCount" class="py-2.5"><button type="button" class="link-action" @click="tab = 'items'">{{ extraLineCount }} item lagi</button></li>
          <li v-if="liveFinance.lotSale" class="flex items-center gap-3 py-2.5">
            <span class="hidden sm:block w-16 shrink-0"><span class="badge bg-ink-100 text-ink-700">Lot</span></span>
            <div class="min-w-0 flex-1"><p class="text-sm font-semibold">{{ CONSUMABLE_LOT_NAME }}</p><p class="text-xs text-ink-500">1 lot</p></div>
            <span class="shrink-0 text-sm font-medium">{{ formatIDR(liveFinance.lotSale) }}</span>
          </li>
        </ul>
        <p v-else class="py-8 text-center text-sm text-ink-500">Belum ada item. Tambah barang dan jasa di tab Item.</p>
        <dl class="mt-2 rounded-panel bg-ink-50 px-4 py-3 space-y-1">
          <div v-if="liveFinance.discountAmount" class="flex justify-between gap-3 text-sm text-ink-600"><dt>Diskon</dt><dd>- {{ formatIDR(liveFinance.discountAmount) }}</dd></div>
          <div class="flex items-center justify-between gap-3"><dt class="text-sm text-ink-600">Total nilai proyek</dt><dd class="text-[1.0625rem] font-semibold">{{ formatIDR(liveFinance.revenue) }}</dd></div>
        </dl>
      </section>

      <div class="space-y-3 md:space-y-4 min-w-0">
        <section class="panel p-4 md:p-6">
          <div class="flex items-center justify-between gap-3">
            <h2 class="panel-title">Uang muka</h2>
            <div v-if="isAdmin" class="flex gap-4">
              <button v-if="dpList.length" type="button" class="link-action" @click="openDp()">Ubah</button>
              <button type="button" class="link-action" @click="openDp(true)">Catat DP</button>
            </div>
          </div>
          <ul v-if="dpList.length" class="mt-3 space-y-2">
            <li v-for="row in dpList" :key="row.id" class="flex items-center gap-3 rounded-panel bg-ink-50 p-3">
              <DocumentTextIcon class="w-5 h-5 shrink-0 text-accent-500" />
              <div class="min-w-0 flex-1">
                <NuxtLink v-if="row.receipt" :to="`/receipts/${row.receipt.id}`" class="block truncate text-sm font-semibold hover:text-accent-600" :title="row.receipt.number">{{ row.receipt.number }}</NuxtLink>
                <button v-else-if="isAdmin" type="button" class="link-action" :disabled="issuingDpId === row.id" @click="issueDpReceipt(row)">{{ issuingDpId === row.id ? 'Menerbitkan…' : 'Terbitkan kwitansi' }}</button>
                <p v-else class="text-sm">Belum ada kwitansi</p>
                <p class="text-xs text-ink-500">{{ shortDate(row.date, today) }}, {{ dpMethodLabel(row.method) }}<template v-if="row.notes">, {{ row.notes }}</template></p>
              </div>
              <span class="shrink-0 text-sm font-semibold">{{ formatIDR(row.amount) }}</span>
            </li>
          </ul>
          <p v-else class="mt-2 text-sm text-ink-500">Belum ada DP dari pelanggan.</p>
        </section>

        <section class="panel p-4 md:p-6">
          <div class="flex items-center justify-between gap-3">
            <h2 class="panel-title">Teknisi dan upah</h2>
            <button v-if="isAdmin" type="button" class="link-action" @click="openWages">Atur upah</button>
          </div>
          <ul v-if="wageList.length" class="mt-2 space-y-3">
            <li v-for="w in wageList" :key="w.id" class="flex items-center gap-3">
              <AppAvatar :name="w.name" />
              <div class="min-w-0 flex-1"><p class="truncate text-sm font-semibold">{{ w.name }}</p><p class="text-xs text-ink-500">{{ w.status }}</p></div>
              <span class="shrink-0 text-sm font-medium">{{ formatIDR(w.amount) }}</span>
            </li>
          </ul>
          <p v-else class="mt-2 text-sm text-ink-500">Belum ada teknisi.</p>
        </section>

        <section class="panel p-4 md:p-6">
          <div class="flex items-center justify-between gap-3">
            <h2 class="panel-title">Catatan</h2>
            <button v-if="isAdmin" type="button" class="link-action" @click="openInfo">Ubah</button>
          </div>
          <p v-if="product.description" class="mt-1 text-sm text-ink-600 whitespace-pre-line break-words">{{ product.description }}</p>
          <p v-if="product.rab?.notes && !(product.description || '').includes(product.rab.notes)" class="mt-1 text-sm text-ink-600 break-words">Dari RAB: {{ product.rab.notes }}</p>
          <p v-if="!product.description && !product.rab?.notes" class="mt-1 text-sm text-ink-500">Belum ada catatan lokasi atau lapangan.</p>
        </section>
      </div>
    </div>

    <!-- File -->
    <div v-else-if="tab === 'files'" class="space-y-3 md:space-y-4">
      <div
        v-if="isAdmin"
        class="rounded-card border p-6 text-center transition-colors"
        :class="dragging ? 'border-accent-500 bg-accent-50' : 'border-ink-200 bg-ink-50'"
        @dragover.prevent="dragging = true"
        @dragleave.prevent="dragging = false"
        @drop.prevent="dropFiles"
      >
        <template v-if="uploading">
          <p class="truncate text-sm font-medium">{{ uploadProgress || 'Mengunggah…' }}</p>
          <div class="mx-auto mt-3 h-2 max-w-sm overflow-hidden rounded-full bg-ink-200" role="progressbar" :aria-valuenow="uploadPercent" aria-valuemin="0" aria-valuemax="100">
            <div class="h-full rounded-full bg-accent-500 transition-[width] duration-150 ease-out" :style="{ width: Math.max(uploadPercent, 2) + '%' }" />
          </div>
          <p class="mt-1.5 text-xs text-ink-500">{{ uploadPercent }}%</p>
        </template>
        <template v-else>
          <label class="btn-secondary cursor-pointer focus-within:ring-2 focus-within:ring-accent-200">
            <PlusIcon />Pilih file
            <input ref="fileInput" type="file" accept=".stl,.obj,.3mf,.glb,.gltf,.png,.jpg,.jpeg,.webp,.gif,.pdf,.zip" multiple class="sr-only" @change="uploadFile" />
          </label>
          <p class="mt-2.5 text-xs text-ink-500"><span class="hidden md:inline">atau seret foto, PDF, ZIP, dan model 3D ke sini. </span><span class="md:hidden">Foto, PDF, ZIP, atau model 3D. </span>Maks 100 MB per file.</p>
        </template>
      </div>
      <p v-if="uploadError" class="text-sm text-red-600 whitespace-pre-line">{{ uploadError }}</p>
      <ul v-if="files?.length" class="grid grid-cols-2 lg:grid-cols-4 gap-2 md:gap-4">
        <li v-for="f in files" :key="f.id" class="panel relative p-3 min-w-0">
          <div class="grid h-28 sm:h-36 place-items-center overflow-hidden rounded-panel bg-ink-50">
            <img v-if="isImage(f.filename)" :src="`/api/files/${f.id}`" alt="" loading="lazy" class="h-full w-full object-cover" />
            <component :is="isModel(f.filename) ? CubeIcon : DocumentTextIcon" v-else class="w-8 h-8 text-ink-400" />
          </div>
          <div class="mt-2.5 flex items-start">
            <div class="min-w-0 flex-1">
              <button type="button" class="block max-w-full truncate text-left text-sm font-semibold after:absolute after:inset-0" :title="f.filename" @click="previewFile = f">{{ f.filename }}</button>
              <p class="text-xs text-ink-500">{{ formatSize(f.sizeBytes) }}, {{ shortDate(f.createdAt, today) }}</p>
            </div>
            <RowMenu
              class="relative -mr-1.5 -mt-1"
              :label="`Aksi untuk ${f.filename}`"
              :items="[
                { label: 'Unduh', icon: ArrowDownTrayIcon, onClick: () => downloadFile(f) },
                isAdmin && { label: 'Ubah nama', icon: PencilSquareIcon, onClick: () => openRename(f) },
                isAdmin && { label: 'Hapus file', icon: TrashIcon, danger: true, onClick: () => deleteFile(f) }
              ]"
            />
          </div>
        </li>
      </ul>
      <p v-else class="panel px-4 py-10 text-center text-sm text-ink-500">Belum ada file.</p>
    </div>

    <div v-else class="grid grid-cols-1 lg:grid-cols-[minmax(0,1fr)_20rem] gap-3 md:gap-4 items-start">
      <!-- Item -->
      <div v-if="tab === 'items'" class="min-w-0 space-y-3 md:space-y-4">
        <div class="tab-bar" role="group" aria-label="Jenis item">
          <button v-for="f in itemFilters" :key="f.id" type="button" class="tab" :class="itemFilter === f.id ? 'tab--active' : ''" :aria-pressed="itemFilter === f.id" @click="itemFilter = f.id">
            {{ f.label }}<span v-if="f.count != null" class="text-xs font-medium" :class="itemFilter === f.id ? 'text-accent-500' : 'text-ink-500'">{{ f.count }}</span>
          </button>
        </div>

        <template v-if="product.rab && ['all', 'goods', 'service'].includes(itemFilter)">
          <!-- HP -->
          <ul class="md:hidden space-y-2">
            <li v-for="{ line, kind } in rabItemRows" :key="`m-${kind}-${line.id || line.name}`" class="panel p-4">
              <div class="flex items-start gap-2">
                <div class="min-w-0 flex-1">
                  <p class="text-sm font-semibold break-words" :class="line.omitted ? 'line-through text-ink-400' : ''">{{ line.name }}</p>
                  <p class="text-xs text-ink-500">{{ formatIDR(line.salePrice) }}<template v-if="kind === 'goods'">, modal {{ formatIDR(line.costPrice) }}</template></p>
                </div>
                <RowMenu v-if="canEditExtras" class="-mr-2 -mt-1.5" :items="rabRowActions(line)" :label="`Aksi untuk ${line.name}`" />
              </div>
              <dl class="mt-2 space-y-2 text-sm">
                <div class="flex justify-between gap-3"><dt class="text-xs leading-5 text-ink-500">RAB</dt><dd>{{ formatNumber(line.originalQuantity) }} {{ line.unit }}</dd></div>
                <div class="flex items-center justify-between gap-3">
                  <dt class="text-xs text-ink-500">Dipakai<span v-if="qtyDelta(line)" class="block text-amber-700">{{ line.omitted ? 'dibatalkan' : `kurang ${formatNumber(-qtyDelta(line))}` }}</span></dt>
                  <dd>
                    <label v-if="canEditExtras" class="unit-input w-36" :class="qtyDelta(line) ? '!border-amber-400 !bg-amber-50' : ''">
                      <input :value="line.quantity" type="number" min="0" :max="line.originalQuantity" inputmode="numeric" :aria-label="`Dipakai ${line.name}`" @input="setRabQty(line, $event.target.value)" /><span>{{ line.unit }}</span>
                    </label>
                    <template v-else>{{ formatNumber(line.quantity) }} {{ line.unit }}</template>
                  </dd>
                </div>
                <div class="flex justify-between gap-3"><dt class="text-xs leading-5 text-ink-500">Jumlah</dt><dd class="font-semibold">{{ formatIDR(lineAmount(line)) }}</dd></div>
              </dl>
            </li>
          </ul>
          <!-- Desktop -->
          <div class="panel hidden md:block overflow-hidden">
            <table class="table-std table-roomy">
              <thead>
                <tr>
                  <th>Item</th>
                  <th>RAB</th>
                  <th>Dipakai</th>
                  <th class="text-right">Jumlah</th>
                  <th v-if="canEditExtras"><span class="sr-only">Aksi</span></th>
                </tr>
              </thead>
              <tbody>
                <tr v-for="{ line, kind } in rabItemRows" :key="`${kind}-${line.id || line.name}`">
                  <td>
                    <span class="font-semibold break-words" :class="line.omitted ? 'line-through text-ink-400' : ''">{{ line.name }}</span>
                    <div class="text-xs text-ink-500">{{ formatIDR(line.salePrice) }}<template v-if="kind === 'goods'">, modal {{ formatIDR(line.costPrice) }}</template></div>
                  </td>
                  <td class="whitespace-nowrap">{{ formatNumber(line.originalQuantity) }} {{ line.unit }}</td>
                  <td class="whitespace-nowrap">
                    <label v-if="canEditExtras" class="unit-input w-28" :class="qtyDelta(line) ? '!border-amber-400 !bg-amber-50' : ''">
                      <input :value="line.quantity" type="number" min="0" :max="line.originalQuantity" step="1" :aria-label="`Dipakai ${line.name}`" @input="setRabQty(line, $event.target.value)" /><span>{{ line.unit }}</span>
                    </label>
                    <template v-else>{{ formatNumber(line.quantity) }} {{ line.unit }}</template>
                    <div v-if="qtyDelta(line)" class="mt-0.5 text-xs text-amber-700">{{ line.omitted ? 'dibatalkan' : `kurang ${formatNumber(-qtyDelta(line))}` }}</div>
                  </td>
                  <td class="num font-medium">{{ formatIDR(lineAmount(line)) }}</td>
                  <td v-if="canEditExtras" class="!pl-0 w-10 text-right"><RowMenu :items="rabRowActions(line)" :label="`Aksi untuk ${line.name}`" /></td>
                </tr>
              </tbody>
            </table>
            <p v-if="!rabItemRows.length" class="px-4 py-8 text-center text-sm text-ink-500">Tidak ada item di RAB ini.</p>
          </div>
        </template>

        <section v-show="itemFilter === 'all' || itemFilter === 'extra'" class="panel overflow-hidden">
          <div class="px-4 pt-4 pb-3 md:px-6">
            <h2 class="panel-title">{{ product.rab ? 'Tambahan di luar RAB' : 'Item proyek' }}</h2>
            <p class="text-xs text-ink-500">{{ product.rab ? 'Barang atau jasa yang muncul di lapangan. Penawaran RAB tidak berubah.' : 'Proyek ini tidak punya RAB, jadi semua item dicatat di sini.' }}</p>
          </div>
          <RabLinesEditor v-model="extraDraft" :disabled="!canEditExtras" :margin-percent="marginPercent" :price-rounding="priceRounding" :show-totals="false" />
          <p v-if="!extraDraft.length && !canEditExtras" class="px-4 pb-6 md:px-6 text-sm text-ink-500">Tidak ada tambahan.</p>
          <p v-if="extrasLocked" class="px-4 pb-4 md:px-6 pt-2 text-xs text-ink-500">
            Proyek selesai, item tidak bisa diubah.
            <button v-if="isAdmin" type="button" class="link-action !text-xs" @click="reopenProject">Buka lagi proyek</button>
          </p>
        </section>

        <div v-if="canEditExtras && itemFilter !== 'consumable'" class="lg:hidden">
          <p v-if="extraError" class="mb-2 text-sm text-red-600">{{ extraError }}</p>
          <button type="button" class="btn-primary w-full" :disabled="savingExtras" @click="saveExtras"><CheckIcon />{{ savingExtras ? 'Menyimpan…' : 'Simpan item' }}</button>
        </div>

        <section v-show="itemFilter === 'all' || itemFilter === 'consumable'" class="panel p-4 md:p-6">
          <h2 class="panel-title mb-1">Perlengkapan terpakai</h2>
          <MaterialChecklist
            :project-id="id"
            :materials="materials"
            :usages="materialUsages"
            :settings="settings"
            :lot-sale="product.consumableLotSale"
            :can-edit="canEditExtras"
            @saved="onChecklistSaved"
          />
        </section>
      </div>

      <!-- Invoice -->
      <div v-else-if="tab === 'invoice'" class="min-w-0 space-y-3 md:space-y-4">
        <div class="tab-bar max-sm:!w-full" role="group" aria-label="Tampilan invoice">
          <button v-for="v in [{ id: 'ringkas', label: 'Ringkas' }, { id: 'resmi', label: 'Resmi' }]" :key="v.id" type="button" class="tab max-sm:flex-1 justify-center" :class="invoiceStyle === v.id ? 'tab--active' : ''" :aria-pressed="invoiceStyle === v.id" @click="invoiceStyle = v.id">{{ v.label }}</button>
        </div>
        <div class="overflow-x-auto rounded-card bg-white">
          <InvoiceOfficialSheet v-if="invoiceStyle === 'resmi'" :invoice="invoicePreview" />
          <InvoiceSheet v-else :invoice="invoicePreview" />
        </div>
      </div>

      <!-- Revenue & upah -->
      <div v-else class="min-w-0 space-y-3 md:space-y-4">
        <dl class="grid grid-cols-2 gap-2 sm:gap-0 sm:grid-cols-3 sm:rounded-card sm:bg-white sm:p-2">
          <div class="rounded-card bg-white p-4"><dt class="text-xs sm:text-sm text-ink-500">Pendapatan barang</dt><dd class="mt-1 text-base sm:text-xl font-semibold tracking-[-0.015em]">{{ formatIDR(liveFinance.goodsSale) }}<span class="block text-xs font-normal tracking-normal text-ink-500">termasuk lot</span></dd></div>
          <div class="rounded-card bg-white p-4"><dt class="text-xs sm:text-sm text-ink-500">Pendapatan jasa</dt><dd class="mt-1 text-base sm:text-xl font-semibold tracking-[-0.015em]">{{ formatIDR(liveFinance.serviceSale) }}<span class="block text-xs font-normal tracking-normal text-ink-500">jadi dasar upah</span></dd></div>
          <div class="rounded-card bg-white p-4 max-sm:col-span-2"><dt class="text-xs sm:text-sm text-ink-500">Sisa jasa untuk usaha</dt><dd class="mt-1 text-base sm:text-xl font-semibold tracking-[-0.015em]" :class="serviceLeft < 0 ? 'text-red-600' : ''">{{ formatIDR(serviceLeft) }}<span class="block text-xs font-normal tracking-normal text-ink-500">setelah {{ liveFinance.materialCost ? 'perlengkapan dan ' : '' }}upah</span></dd></div>
        </dl>

        <section class="panel p-4 md:p-6">
          <div class="flex items-center justify-between gap-3">
            <h2 class="panel-title">Pembagian upah</h2>
            <button v-if="isAdmin" type="button" class="link-action" @click="openWages">{{ wageList.length ? 'Atur upah' : 'Tambah teknisi' }}</button>
          </div>
          <ul v-if="wageList.length" class="mt-1 divide-y divide-ink-200">
            <li v-for="w in wageList" :key="w.id" class="flex items-center gap-3 py-3">
              <AppAvatar :name="w.name" />
              <span class="min-w-0 flex-1 truncate text-sm font-semibold">{{ w.name }}</span>
              <div class="flex flex-col items-end gap-1 sm:flex-row-reverse sm:items-center sm:gap-4">
                <span class="text-sm font-semibold sm:min-w-[6.5rem] text-right">{{ formatIDR(w.amount) }}</span>
                <span class="badge" :class="w.badge">{{ w.status }}</span>
              </div>
              <NuxtLink v-if="w.payTo" :to="w.payTo" class="btn-secondary !h-9 !min-h-9">Bayar</NuxtLink>
            </li>
          </ul>
          <p v-else class="mt-2 text-sm text-ink-500">Belum ada pembagian upah.</p>
          <p v-if="liveFinance.wageTotal > liveFinance.netService" class="mt-2 text-xs text-amber-700">Upah lebih besar dari sisa jasa setelah perlengkapan ({{ formatIDR(liveFinance.netService) }}).</p>
        </section>

        <section class="panel p-4 md:p-6">
          <div class="flex items-center justify-between gap-3">
            <h2 class="panel-title">Pengeluaran terkait</h2>
            <div v-if="isAdmin" class="flex gap-4">
              <button type="button" class="link-action" @click="openCommission">Tambah komisi</button>
              <NuxtLink :to="`/expenses?baru=1&proyek=${id}`" class="link-action">Catat</NuxtLink>
            </div>
          </div>
          <ul v-if="projectExpenses.length" class="mt-1 divide-y divide-ink-200">
            <li v-for="row in commissionRows" :key="row.id" class="flex items-center gap-3 py-2.5">
              <div class="min-w-0 flex-1"><p class="truncate text-sm font-semibold">Komisi {{ commissionPayee(row) }}</p><p class="text-xs text-ink-500">{{ shortDate(row.date, today) }}, komisi</p></div>
              <span class="shrink-0 text-sm font-medium">{{ formatIDR(row.allocatedAmount ?? row.amount) }}</span>
              <RowMenu v-if="isAdmin" class="-mr-2 -my-1" :items="[{ label: 'Hapus komisi', icon: TrashIcon, danger: true, onClick: () => removeCommission(row) }]" />
            </li>
            <li v-for="row in otherExpenses" :key="row.id" class="flex items-center gap-3 py-2.5">
              <div class="min-w-0 flex-1"><p class="truncate text-sm font-semibold">{{ row.description || row.categoryName || row.category }}</p><p class="text-xs text-ink-500">{{ shortDate(row.date, today) }}, {{ String(row.categoryName || row.category).toLowerCase() }}</p></div>
              <span class="shrink-0 text-sm font-medium">{{ formatIDR(row.allocatedAmount ?? row.amount) }}</span>
            </li>
          </ul>
          <p v-else class="mt-2 text-sm text-ink-500">Belum ada bensin, ongkir, atau biaya lain untuk proyek ini.</p>
          <NuxtLink v-if="projectExpenses.length" :to="`/expenses?productId=${id}`" class="link-action mt-2 inline-block">Lihat di Pengeluaran</NuxtLink>
        </section>

        <section class="panel p-4 md:p-6">
          <h2 class="panel-title">Rincian laba</h2>
          <dl class="mt-1 divide-y divide-ink-200 text-sm">
            <div v-for="r in profitRows" :key="r.label" class="flex justify-between gap-3 py-2.5" :class="r.strong ? 'font-semibold' : ''">
              <dt class="min-w-0">{{ r.label }}<span v-if="r.note" class="block text-xs text-ink-500">{{ r.note }}</span></dt>
              <dd class="shrink-0" :class="r.bad ? 'text-red-600' : ''">{{ r.value < 0 ? '- ' : '' }}{{ formatIDR(Math.abs(r.value)) }}</dd>
            </div>
          </dl>
          <template v-if="jasaLines.length">
            <h3 class="mt-3 text-xs font-semibold text-ink-500">Isi jasa</h3>
            <ul class="mt-1 space-y-1 text-xs text-ink-600">
              <li v-for="line in jasaLines" :key="line.id || line.name" class="flex justify-between gap-3"><span class="min-w-0 truncate">{{ line.name }}, {{ formatNumber(line.quantity) }} {{ line.unit }}</span><span class="shrink-0">{{ formatIDR(lineAmount(line)) }}</span></li>
            </ul>
          </template>
        </section>

        <section class="panel p-4 md:p-6">
          <div class="flex items-center justify-between gap-3">
            <h2 class="panel-title">Perlengkapan terpakai</h2>
            <button v-if="canEditExtras" type="button" class="link-action" @click="openConsumables">Ubah jumlah</button>
          </div>
          <ul v-if="materialUsages.length" class="mt-1 divide-y divide-ink-200 text-sm">
            <li v-for="row in materialUsageSummary" :key="row.materialId" class="flex items-center justify-between gap-3 py-2.5">
              <div class="min-w-0"><p class="font-semibold truncate">{{ row.name }}</p><p class="text-xs text-ink-500">{{ formatNumber(row.quantity) }} {{ row.unit }}</p></div>
              <span class="shrink-0">{{ formatIDR(row.amount) }}</span>
            </li>
          </ul>
          <p v-else class="mt-2 text-sm text-ink-500">Belum ada perlengkapan yang dicentang.</p>
        </section>

        <section class="panel p-4 md:p-6">
          <h2 class="panel-title mb-1">Jejak stok</h2>
          <StockLotTrace :project-id="id" />
        </section>
      </div>

      <!-- Kanan: keuangan & tagihan -->
      <aside class="space-y-3 md:space-y-4 lg:sticky lg:top-4">
        <p v-if="tab === 'invoice' && !projectSale" class="rounded-panel bg-accent-100 px-4 py-3 text-sm text-accent-700">Nomor invoice terbit setelah penjualan dicatat.</p>

        <section class="panel p-4 md:p-6" :class="tab === 'revenue' ? 'hidden lg:block' : ''">
          <h2 class="panel-title">Keuangan proyek</h2>
          <dl class="mt-2 space-y-2.5 text-sm">
            <div class="flex justify-between gap-3"><dt class="text-ink-500">Pendapatan</dt><dd class="font-semibold">{{ formatIDR(liveFinance.revenue) }}</dd></div>
            <div v-if="liveFinance.discountAmount" class="flex justify-between gap-3"><dt class="text-ink-500">Diskon</dt><dd>{{ formatIDR(liveFinance.discountAmount) }}</dd></div>
            <div class="flex justify-between gap-3"><dt class="text-ink-500">Modal barang</dt><dd class="font-semibold">{{ formatIDR(liveFinance.goodsCost) }}</dd></div>
            <div v-if="liveFinance.wageTotal" class="flex justify-between gap-3"><dt class="text-ink-500">Upah teknisi</dt><dd class="font-semibold">{{ formatIDR(liveFinance.wageTotal) }}</dd></div>
            <div v-if="commissionTotal" class="flex justify-between gap-3"><dt class="text-ink-500">Komisi</dt><dd class="font-semibold">{{ formatIDR(commissionTotal) }}</dd></div>
            <div v-if="otherExpenseTotal" class="flex justify-between gap-3"><dt class="text-ink-500">Pengeluaran</dt><dd class="font-semibold">{{ formatIDR(otherExpenseTotal) }}</dd></div>
            <div class="flex justify-between gap-3"><dt class="text-ink-500">Laba<template v-if="financeMargin != null">, margin {{ financeMargin }}%</template></dt><dd class="font-semibold" :class="liveFinance.profit < 0 ? 'text-red-600' : 'text-green-600'">{{ formatIDR(liveFinance.profit) }}</dd></div>
          </dl>
        </section>

        <section class="panel p-4 md:p-6">
          <h2 class="panel-title">Tagihan</h2>
          <dl class="mt-2 space-y-2.5 text-sm">
            <div class="flex justify-between gap-3"><dt class="text-ink-500">DP diterima</dt><dd class="font-semibold">{{ formatIDR(liveDpTotal) }}</dd></div>
            <div v-if="projectSale" class="flex justify-between gap-3">
              <dt class="text-ink-500">Invoice</dt>
              <dd class="text-right min-w-0"><NuxtLink :to="`/sales/${projectSale.id}/invoice`" class="link-action">{{ projectSale.invoiceNumber || `Penjualan ${projectSale.id}` }}</NuxtLink> <span class="badge" :class="salePaid ? 'bg-green-100 text-green-700' : 'bg-amber-100 text-amber-800'">{{ salePaid ? 'Lunas' : 'Belum lunas' }}</span></dd>
            </div>
            <div v-if="settlement" class="flex justify-between gap-3">
              <dt class="text-ink-500">Pelunasan<span v-if="settlement.paidAt" class="block text-xs">{{ shortDate(settlement.paidAt, today) }}<template v-if="settlement.method">, {{ settlement.method.toLowerCase() }}</template></span></dt>
              <dd class="font-semibold">{{ formatIDR(settlement.amount) }}</dd>
            </div>
            <div class="flex justify-between gap-3"><dt class="text-ink-500">Sisa tagihan</dt><dd class="font-semibold">{{ formatIDR(outstanding) }}</dd></div>
          </dl>
        </section>

        <div v-if="tab === 'items' && canEditExtras" class="hidden lg:block">
          <p v-if="extraError" class="text-sm text-red-600">{{ extraError }}</p>
          <button type="button" class="btn-primary w-full" :disabled="savingExtras" @click="saveExtras"><CheckIcon />{{ savingExtras ? 'Menyimpan…' : 'Simpan item' }}</button>
        </div>
        <div v-else-if="tab === 'invoice'" class="grid gap-2">
          <NuxtLink v-if="!projectSale && isAdmin" :to="`/sales?baru=1&proyek=${id}`" class="btn-primary"><ShoppingCartIcon />Catat penjualan</NuxtLink>
          <NuxtLink v-if="projectSale" :to="`/sales/${projectSale.id}/invoice`" class="btn-primary"><DocumentTextIcon />Buka invoice</NuxtLink>
          <NuxtLink :to="`/projects/${id}/invoice${invoiceStyle === 'resmi' ? '?tampilan=resmi' : ''}`" class="btn-secondary"><PrinterIcon />Cetak</NuxtLink>
          <NuxtLink v-if="product.settlementReceipt" :to="`/receipts/${product.settlementReceipt.id}`" class="btn-secondary"><DocumentTextIcon />Kwitansi pelunasan</NuxtLink>
        </div>
      </aside>
    </div>

    <TechnicianManageModal
      v-if="showTechnicians"
      nested
      @close="closeTechnicians"
      @created="onTechnicianCreated"
      @changed="refreshTechnicians"
    />

    <AppModal v-if="showRabPurchase" title="Beli kebutuhan proyek" size="lg" @close="closeRabPurchase">
      <div v-if="rabPurchaseLoading" class="py-10 text-center text-sm text-ink-500">Memuat kebutuhan dari RAB…</div>
      <form v-else class="space-y-4" @submit.prevent="submitRabPurchase">
        <div
          v-if="rabPurchaseDraft"
          class="rounded-panel bg-sky-50 px-3 py-2.5 text-xs text-sky-900 space-y-1"
        >
          <div class="flex flex-wrap items-center gap-2">
            <span class="badge bg-white/80 text-sky-800 border border-sky-200">
              {{ rabPurchaseSelectedCount }}/{{ rabPurchaseDraft.lines.length }} dipilih
            </span>
            <span v-if="rabPurchaseSkippedCount" class="badge bg-white/80 text-emerald-800 border border-emerald-200">
              {{ rabPurchaseSkippedCount }} sudah terpenuhi
            </span>
            <span v-if="rabPurchaseNewCount" class="badge bg-white/80 text-sky-800 border border-sky-200">
              {{ rabPurchaseNewCount }} produk baru
            </span>
            <span class="text-sky-800/75">Centang barang untuk pesanan ini. Sisanya bisa dibeli ke supplier lain.</span>
          </div>
          <p class="text-sky-800/70">
            Kabel roll dibeli utuh; sisa meter masuk stok gudang. Item bertanda "Stok cukup" tidak tercentang — centang jika tetap mau belanja baru.
          </p>
        </div>

        <div v-if="rabPurchaseDraft?.lines?.length" class="panel overflow-hidden">
          <div class="panel-header">
            <span class="panel-title">Daftar barang</span>
            <div class="flex items-center gap-2">
              <button
                type="button"
                class="text-xs text-accent-700 hover:underline"
                @click="selectAllRabPurchaseLines(!rabPurchaseAllSelected)"
              >
                {{ rabPurchaseAllSelected ? 'Kosongkan' : 'Pilih semua' }}
              </button>
              <span class="text-xs tabular-nums text-ink-500">{{ formatIDR(rabPurchaseGoodsTotal) }}</span>
            </div>
          </div>
          <div class="overflow-x-auto max-h-[min(52vh,22rem)] overflow-y-auto">
            <table class="table-std text-sm">
              <thead class="sticky top-0 z-10 bg-ink-50">
                <tr>
                  <th class="w-10">
                    <span class="sr-only">Pilih</span>
                    <input
                      type="checkbox"
                      class="h-4 w-4 rounded border-ink-300 accent-accent-500"
                      :checked="rabPurchaseAllSelected"
                      :indeterminate="rabPurchaseSelectedCount > 0 && !rabPurchaseAllSelected"
                      @change="selectAllRabPurchaseLines($event.target.checked)"
                    />
                  </th>
                  <th class="min-w-[11rem]">Item</th>
                  <th class="text-right w-28">Beli</th>
                  <th class="text-right w-28">Harga</th>
                  <th class="text-right w-32">Jumlah</th>
                </tr>
              </thead>
              <tbody>
                <tr
                  v-for="(line, i) in rabPurchaseDraft.lines"
                  :key="rabLineKey(line, i)"
                  class="even:bg-ink-50/50 align-top"
                  :class="rabPurchaseSelected[rabLineKey(line, i)] ? '' : 'opacity-50'"
                >
                  <td class="py-3 w-10">
                    <input
                      type="checkbox"
                      class="h-4 w-4 rounded border-ink-300 accent-accent-500 mt-1"
                      :checked="Boolean(rabPurchaseSelected[rabLineKey(line, i)])"
                      :aria-label="`Pilih ${line.name}`"
                      @change="toggleRabPurchaseLine(line, i, $event.target.checked)"
                    />
                  </td>
                  <td class="py-3">
                    <div class="flex flex-wrap items-center gap-1.5 mb-1">
                      <span
                        v-if="line.matchStatus === 'matched'"
                        class="badge bg-green-100 text-green-700"
                      >
                        Gudang
                      </span>
                      <span v-else class="badge bg-sky-100 text-sky-800">Baru</span>
                      <span v-if="line.stockCovered" class="badge bg-emerald-100 text-emerald-800">Stok cukup</span>
                      <span v-if="line.source === 'extra'" class="badge bg-amber-100 text-amber-800">Tambahan</span>
                    </div>
                    <div class="font-medium text-ink-900 leading-snug break-words">{{ line.name }}</div>
                    <div v-if="line.code" class="text-[11px] font-mono text-ink-400 mt-0.5">{{ line.code }}</div>
                  </td>
                  <td class="num whitespace-nowrap py-3">
                    <div class="tabular-nums text-ink-900">{{ formatNumber(line.quantity) }} {{ line.unit }}</div>
                    <div v-if="line.conversionHint" class="text-[11px] text-sky-800 font-sans normal-case mt-0.5">
                      {{ line.conversionHint }}
                    </div>
                    <div
                      v-if="line.requiredQuantity != null"
                      class="text-[11px] text-ink-400 font-sans normal-case mt-0.5"
                    >
                      perlu {{ formatNumber(line.requiredQuantity) }} {{ line.requiredUnit || line.stockUnit || '' }}
                      <span v-if="line.alreadyPurchased"> · beli {{ formatNumber(line.alreadyPurchased) }}</span>
                      <span v-if="line.stockAvailable"> · stok {{ formatNumber(line.stockAvailable) }}</span>
                    </div>
                  </td>
                  <td class="num whitespace-nowrap py-3 text-ink-600">{{ formatIDR(line.unitPrice) }}</td>
                  <td class="num whitespace-nowrap py-3 font-medium text-ink-900">
                    {{ formatIDR(line.quantity * line.unitPrice) }}
                  </td>
                </tr>
              </tbody>
              <tfoot class="sticky bottom-0 bg-ink-100 border-t border-ink-200">
                <tr>
                  <td colspan="4" class="py-2.5 text-right text-xs font-medium text-ink-500">
                    Subtotal barang
                  </td>
                  <td class="num py-2.5 font-semibold text-ink-900">{{ formatIDR(rabPurchaseGoodsTotal) }}</td>
                </tr>
              </tfoot>
            </table>
          </div>
        </div>

        <div
          v-if="rabPurchaseDraft?.skippedLines?.length"
          class="rounded-panel border border-emerald-200 bg-emerald-50/60 px-3 py-2.5 text-xs text-emerald-900"
        >
          <div class="font-semibold mb-1">{{ rabPurchaseDraft.skippedLines.length }} barang sudah terpenuhi</div>
          <ul class="space-y-0.5 text-emerald-800/90">
            <li v-for="(line, i) in rabPurchaseDraft.skippedLines" :key="i">
              {{ line.name }}
              <span class="text-emerald-700/80">
                · perlu {{ formatNumber(line.requiredQuantity) }}{{ line.unit ? ` ${line.unit}` : '' }}
                <span v-if="line.alreadyPurchased"> · sudah beli {{ formatNumber(line.alreadyPurchased) }}</span>
                <span v-if="line.stockAvailable"> · stok {{ formatNumber(line.stockAvailable) }}</span>
              </span>
            </li>
          </ul>
        </div>

        <div class="grid grid-cols-1 sm:grid-cols-2 gap-3">
          <div class="date-field">
            <label class="label">Tanggal</label>
            <DateInput v-model="rabPurchaseForm.date" required />
          </div>
          <div class="min-w-0">
            <label class="label">Supplier</label>
            <div class="flex gap-2 min-w-0">
              <AppSelect class="flex-1" v-model="rabPurchaseForm.supplier" :options="(suppliers || []).map((s) => ({ value: s.name, label: s.name }))" placeholder="Pilih supplier..." search-placeholder="Cari supplier…" required />
              <button type="button" class="btn-secondary shrink-0" title="Kelola supplier" @click="openRabSuppliers">
                <PlusIcon class="w-4 h-4" />
              </button>
            </div>
          </div>
          <div>
            <label class="label">Ongkir</label>
            <IdrInput v-model="rabPurchaseForm.shippingFee" input-class="w-full" />
          </div>
          <div>
            <label class="label">Fee platform</label>
            <IdrInput v-model="rabPurchaseForm.platformFee" input-class="w-full" />
          </div>
          <div class="sm:col-span-2">
            <label class="label">Catatan</label>
            <textarea v-model="rabPurchaseForm.notes" class="input min-h-[4rem]" rows="2" />
          </div>
        </div>

        <div class="rounded-panel border border-ink-200 bg-ink-50 p-3 text-sm">
          <dl class="space-y-1.5">
            <div class="flex justify-between gap-4">
              <dt class="text-ink-500">Subtotal barang</dt>
              <dd class="tabular-nums">{{ formatIDR(rabPurchaseGoodsTotal) }}</dd>
            </div>
            <div v-if="rabPurchaseForm.shippingFee" class="flex justify-between gap-4">
              <dt class="text-ink-500">Ongkir</dt>
              <dd class="tabular-nums">{{ formatIDR(rabPurchaseForm.shippingFee) }}</dd>
            </div>
            <div v-if="rabPurchaseForm.platformFee" class="flex justify-between gap-4">
              <dt class="text-ink-500">Fee platform</dt>
              <dd class="tabular-nums">{{ formatIDR(rabPurchaseForm.platformFee) }}</dd>
            </div>
            <div class="flex justify-between gap-4 border-t border-ink-200 pt-2 font-semibold">
              <dt>Total pembelian</dt>
              <dd class="tabular-nums text-base">{{ formatIDR(rabPurchaseGrandTotal) }}</dd>
            </div>
          </dl>
        </div>

        <p v-if="rabPurchaseError" class="text-sm text-red-600">{{ rabPurchaseError }}</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="closeRabPurchase"><XMarkIcon class="w-4 h-4" />Batal</button>
          <button
            type="submit"
            class="btn-primary"
            :disabled="rabPurchaseSaving || !rabPurchaseSelectedCount"
          >
            <CheckIcon class="w-4 h-4" />{{
              rabPurchaseSaving
                ? 'Mencatat…'
                : rabPurchaseSelectedCount
                  ? `Catat ${rabPurchaseSelectedCount} barang`
                  : 'Pilih barang'
            }}
          </button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="showRabSuppliers" title="Supplier" nested @close="showRabSuppliers = false">
      <div class="space-y-4">
        <form class="space-y-3" @submit.prevent="saveRabSupplier">
          <div>
            <label class="label">Nama supplier baru</label>
            <input v-model="rabSupplierForm.name" class="input" required placeholder="PL TUNAS JAYA ELEKTRONIK" />
          </div>
          <div>
            <label class="label">Catatan</label>
            <input v-model="rabSupplierForm.notes" class="input" placeholder="opsional" />
          </div>
          <p v-if="rabSupplierError" class="text-sm text-red-600">{{ rabSupplierError }}</p>
          <div class="flex justify-end">
            <button type="submit" class="btn-primary" :disabled="rabSupplierSaving">
              <CheckIcon class="w-4 h-4" />{{ rabSupplierSaving ? 'Menyimpan...' : 'Tambah' }}
            </button>
          </div>
        </form>

        <div>
          <div class="label">Daftar supplier</div>
          <ul v-if="suppliers?.length" class="border border-ink-200 rounded-panel divide-y divide-ink-100 max-h-56 overflow-y-auto">
            <li v-for="s in suppliers" :key="s.id" class="flex items-center gap-2 px-3 py-2">
              <div class="min-w-0 flex-1">
                <div class="font-medium text-sm truncate">{{ s.name }}</div>
                <div v-if="s.notes" class="text-xs text-ink-400 truncate">{{ s.notes }}</div>
              </div>
              <button type="button" class="btn-action-danger" @click="removeRabSupplier(s)">
                <TrashIcon class="w-3.5 h-3.5" />
              </button>
            </li>
          </ul>
          <p v-else class="text-sm text-ink-500 py-3 text-center">Belum ada supplier. Tambahkan lewat form di atas.</p>
        </div>
      </div>
    </AppModal>

    <AppModal v-if="showInfo" title="Ubah info proyek" @close="showInfo = false">
      <form class="space-y-3" @submit.prevent="saveInfo">
        <div><label class="label">Nama</label><input v-model="info.name" class="input" required /></div>
        <div><label class="label">Pelanggan</label><input v-model="info.customerName" class="input" :required="Boolean(product.rab)" placeholder="nama klien / toko" /></div>
        <JobTypePicker v-model="info.jobType" />
        <div><label class="label">Catatan</label><textarea v-model="info.description" class="input" rows="4" placeholder="Lokasi, paket, atau catatan lapangan" /></div>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="showInfo = false"><XMarkIcon />Batal</button>
          <button type="submit" class="btn-primary" :disabled="savingInfo"><CheckIcon />{{ savingInfo ? 'Menyimpan…' : 'Simpan' }}</button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="showDp" title="Uang muka" @close="closeDp">
      <form class="space-y-3" @submit.prevent="saveDownPayments">
        <p class="text-xs text-ink-500">Kwitansi terbit setelah disimpan. DP dipotong dari tagihan saat invoice dibuat.</p>
        <div v-for="(row, i) in dpRows" :key="row.id || `new-${i}`" class="rounded-panel bg-ink-50 p-3 space-y-3">
          <div class="flex items-center justify-between gap-2">
            <span class="text-sm font-semibold">{{ row.receipt?.number || (row.id ? 'Tanpa kwitansi' : 'DP baru') }}</span>
            <button type="button" class="btn-action-danger" @click="dpRows.splice(i, 1)"><TrashIcon />Hapus</button>
          </div>
          <div class="grid grid-cols-1 sm:grid-cols-3 gap-3">
            <div class="date-field"><label class="label">Tanggal</label><DateInput v-model="row.date" required /></div>
            <div><label class="label">Jumlah</label><IdrInput v-model="row.amount" /></div>
            <div><label class="label">Metode</label><AppSelect v-model="row.method" :options="DP_METHODS.map((m) => ({ value: m.id, label: m.label }))" /></div>
          </div>
          <div><label class="label">Catatan</label><input v-model="row.notes" class="input" placeholder="opsional, mis. transfer BCA" /></div>
        </div>
        <button type="button" class="link-add" @click="addDpRow"><PlusIcon />Tambah DP lain</button>
        <p class="text-sm text-ink-500">Total DP <span class="font-semibold text-ink-900">{{ formatIDR(liveDpTotal) }}</span>, sisa {{ formatIDR(outstanding) }}</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="closeDp"><XMarkIcon />Batal</button>
          <button type="submit" class="btn-primary" :disabled="savingDp"><CheckIcon />{{ savingDp ? 'Menyimpan…' : 'Simpan DP' }}</button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="showWages" title="Atur upah teknisi" @close="closeWages">
      <form class="space-y-3" @submit.prevent="saveWages">
        <div class="flex items-center justify-between gap-3 rounded-panel bg-ink-50 p-3 text-sm">
          <span class="text-ink-600">Sisa jasa {{ formatIDR(liveFinance.netService) }}<span class="block text-xs text-ink-500">belum dibagi {{ formatIDR(wageUnallocated) }}</span></span>
          <button v-if="liveFinance.serviceSale" type="button" class="btn-secondary shrink-0" @click="autoDivideWages">Bagi rata</button>
        </div>
        <p v-if="wageMsg" class="text-sm text-green-600" role="status">{{ wageMsg }}</p>
        <div v-for="(row, i) in wageRows" :key="i" class="grid grid-cols-[minmax(0,1fr)_auto] sm:grid-cols-[minmax(0,1.3fr)_minmax(0,1fr)_auto] gap-2">
          <AppSelect
            v-model="row.technicianId"
            aria-label="Teknisi"
            :options="[
              ...(row.name && row.technicianId && !techniciansFor(i).some((t) => String(t.id) === String(row.technicianId)) ? [{ value: row.technicianId, label: row.name }] : []),
              ...techniciansFor(i).map((t) => ({ value: String(t.id), label: t.name }))
            ]"
            placeholder="Pilih teknisi"
            search-placeholder="Cari teknisi…"
            @change="onWageTechnician(row)"
          />
          <button type="button" class="btn-action-danger !h-10 !px-3 sm:order-last" aria-label="Hapus teknisi dari proyek" @click="wageRows.splice(i, 1)"><TrashIcon /></button>
          <IdrInput v-model="row.amount" class="max-sm:col-span-2" />
        </div>
        <div class="flex flex-wrap gap-x-5">
          <button type="button" class="link-add" @click="addWageRow"><PlusIcon />Tambah teknisi</button>
          <button type="button" class="link-add !text-ink-500" @click="openTechnicians(wageRows.findIndex((r) => !r.technicianId))">Kelola daftar teknisi</button>
        </div>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="closeWages"><XMarkIcon />Batal</button>
          <button type="submit" class="btn-primary" :disabled="savingWages"><CheckIcon />{{ savingWages ? 'Menyimpan…' : 'Simpan upah' }}</button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="previewFile" :title="previewFile.filename" size="xl" @close="previewFile = null">
      <div class="h-[60vh] overflow-hidden rounded-panel bg-ink-50">
        <ClientOnly v-if="isModel(previewFile.filename)">
          <ModelViewer :key="previewFile.id" :src="`/api/files/${previewFile.id}`" :filename="previewFile.filename" class="h-full" />
        </ClientOnly>
        <img v-else-if="isImage(previewFile.filename)" :src="`/api/files/${previewFile.id}`" alt="" class="w-full h-full object-contain" />
        <iframe v-else-if="isPdf(previewFile.filename)" :src="`/api/files/${previewFile.id}`" class="w-full h-full bg-white" title="Pratinjau PDF" />
        <div v-else class="h-full grid place-items-center text-sm text-ink-500">File ini tidak punya pratinjau.</div>
      </div>
      <div class="mt-3 flex justify-end"><a :href="`/api/files/${previewFile.id}?download=1`" class="btn-secondary"><ArrowDownTrayIcon />Unduh</a></div>
    </AppModal>

    <AppModal v-if="commissionForm" title="Tambah komisi" @close="commissionForm = null">
      <form class="space-y-3" @submit.prevent="saveCommission">
        <div>
          <label class="label">Untuk siapa</label>
          <input v-model="commissionForm.payee" class="input" required maxlength="80" placeholder="mis. Andi (yang mereferensikan klien)" />
        </div>
        <div class="grid grid-cols-1 sm:grid-cols-2 gap-3">
          <div>
            <label class="label">Hitung dari</label>
            <AppSelect
              v-model="commissionForm.mode"
              :options="[{ value: 'amount', label: 'Nominal tetap' }, { value: 'percent', label: '% dari pendapatan' }]"
            />
          </div>
          <div v-if="commissionForm.mode === 'percent'">
            <label class="label">Persen</label>
            <input v-model.number="commissionForm.percent" type="number" min="0" max="100" step="0.5" class="input text-right" required />
          </div>
          <div>
            <label class="label">Jumlah komisi</label>
            <IdrInput v-model="commissionForm.amount" required :disabled="commissionForm.mode === 'percent'" />
          </div>
          <div><label class="label">Tanggal dibayar</label><DateInput v-model="commissionForm.date" required /></div>
        </div>
        <p v-if="commissionForm.mode === 'percent'" class="text-xs text-ink-500">
          {{ commissionForm.percent }}% × pendapatan {{ formatIDR(commissionBase) }} = {{ formatIDR(commissionForm.amount) }}
        </p>
        <div><label class="label">Catatan (opsional)</label><input v-model="commissionForm.notes" class="input" maxlength="120" placeholder="mis. transfer BCA" /></div>
        <p class="text-xs text-ink-500">Disimpan ke Pengeluaran kategori <strong>Komisi</strong>, terikat ke proyek ini, dan mengurangi laba proyek.</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="commissionForm = null"><XMarkIcon class="w-4 h-4" />Batal</button>
          <button type="submit" class="btn-primary" :disabled="savingCommission || !commissionForm.amount || !commissionForm.payee.trim()">
            <CheckIcon class="w-4 h-4" />{{ savingCommission ? 'Menyimpan…' : 'Simpan komisi' }}
          </button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="completeDate" title="Tandai proyek selesai" @close="completeDate = ''">
      <form class="space-y-3" @submit.prevent="confirmComplete">
        <div>
          <label class="label">Tanggal selesai</label>
          <DateInput v-model="completeDate" required :min="product.startedAt || ''" :max="todayStr()" />
          <p class="text-xs text-ink-500 mt-1">Pilih tanggal lampau bila pekerjaan sebenarnya selesai sebelum hari ini.</p>
        </div>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="completeDate = ''"><XMarkIcon class="w-4 h-4" />Batal</button>
          <button type="submit" class="btn-primary"><CheckCircleIcon class="w-4 h-4" />Ya, selesai</button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="datesForm" title="Ubah tanggal proyek" @close="datesForm = null">
      <form class="space-y-3" @submit.prevent="saveDates">
        <div class="grid grid-cols-1 sm:grid-cols-2 gap-3">
          <div>
            <label class="label">Tanggal mulai</label>
            <DateInput v-model="datesForm.startedAt" required :max="datesForm.completedAt || todayStr()" />
          </div>
          <div v-if="datesForm.completedAt !== null">
            <label class="label">Tanggal selesai</label>
            <DateInput v-model="datesForm.completedAt" required :min="datesForm.startedAt || ''" :max="todayStr()" />
          </div>
        </div>
        <p class="text-xs text-ink-500">Hanya koreksi tanggal — status, stok, dan keuangan proyek tidak berubah.</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="datesForm = null"><XMarkIcon class="w-4 h-4" />Batal</button>
          <button type="submit" class="btn-primary" :disabled="datesSaving"><CheckIcon class="w-4 h-4" />{{ datesSaving ? 'Menyimpan…' : 'Simpan' }}</button>
        </div>
      </form>
    </AppModal>

    <AppModal v-if="renameTarget" title="Ubah nama file" @close="closeRename">
      <form class="space-y-3" @submit.prevent="saveRename">
        <div>
          <label class="label">Nama</label>
          <div class="flex items-center gap-2">
            <input v-model="renameName" class="input flex-1" required maxlength="160" />
            <span class="font-mono text-sm text-ink-500 shrink-0">.{{ fileExt(renameTarget.filename).toLowerCase() }}</span>
          </div>
          <p class="text-xs text-ink-400 mt-1">Ekstensi tidak diubah agar preview tetap jalan.</p>
        </div>
        <p v-if="renameError" class="text-sm text-red-600">{{ renameError }}</p>
        <div class="flex justify-end gap-2">
          <button type="button" class="btn-secondary" @click="closeRename"><XMarkIcon class="w-4 h-4" />Batal</button>
          <button type="submit" class="btn-primary" :disabled="renameSaving">
            <CheckIcon class="w-4 h-4" />{{ renameSaving ? 'Menyimpan…' : 'Simpan' }}
          </button>
        </div>
      </form>
    </AppModal>
  </div>
</template>
