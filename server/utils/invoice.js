import { randomBytes } from 'node:crypto'
import { and, eq, isNull, sql } from 'drizzle-orm'
import { clampDownPayment } from './salePayment.js'
import { loadRabLines, presentRabLines } from './customOrders.js'
import { applyRabAdjustments, loadProjectExtraLines, loadProjectRabAdjustments } from './projectLines.js'
import { resolveOfficialInvoiceCopy } from './invoiceOfficial.js'
import { loadMaterialUsagesByProduct, materialUsageTotal } from './materialUsage.js'
import { consumableLotItem } from './consumableLot.js'

const CHANNEL_LABEL = {
  tokopedia: 'Tokopedia',
  shopee: 'Shopee',
  tiktok_shop: 'TikTok Shop',
  instagram: 'Instagram',
  whatsapp: 'WhatsApp',
  direct: 'Langsung',
  other: 'Lainnya'
}

const PAYMENT_METHOD_LABEL = {
  cash: 'Tunai',
  transfer: 'Transfer',
  marketplace: 'Lainnya',
  other: 'Lainnya'
}

const PAYMENT_STATUS_LABEL = {
  unpaid: 'Belum dibayar',
  paid: 'Lunas'
}

const MONTHS_ID = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des']

function yyyymmFromDate(dateStr) {
  const raw = String(dateStr || '').slice(0, 10).replace(/-/g, '')
  if (raw.length >= 6) return raw.slice(0, 6)
  const d = new Date()
  return `${d.getFullYear()}${String(d.getMonth() + 1).padStart(2, '0')}`
}

export function formatInvoiceIDR(value) {
  const n = Math.round(Number(value) || 0)
  const sign = n < 0 ? '-' : ''
  const grouped = String(Math.abs(n)).replace(/\B(?=(\d{3})+(?!\d))/g, '.')
  return 'Rp ' + sign + grouped
}

export function formatInvoiceDate(value) {
  if (!value) return '-'
  const raw = String(value)
  const m = raw.match(/^(\d{4})-(\d{2})-(\d{2})/)
  let y
  let mo
  let d
  if (m) {
    y = Number(m[1])
    mo = Number(m[2])
    d = Number(m[3])
  } else {
    const dt = new Date(value)
    if (Number.isNaN(dt.getTime())) return '-'
    y = dt.getFullYear()
    mo = dt.getMonth() + 1
    d = dt.getDate()
  }
  return `${String(d).padStart(2, '0')} ${MONTHS_ID[mo - 1] || mo} ${y}`
}

export async function allocateInvoiceNumber(tx, schema, dateStr) {
  const prefix = `INV-${yyyymmFromDate(dateStr)}-`
  const rows = await tx
    .select({ invoiceNumber: schema.sales.invoiceNumber })
    .from(schema.sales)
    .where(sql`${schema.sales.invoiceNumber} like ${prefix + '%'}`)
  let max = 0
  for (const r of rows) {
    const n = Number(String(r.invoiceNumber || '').slice(prefix.length))
    if (Number.isFinite(n) && n > max) max = n
  }
  return `${prefix}${String(max + 1).padStart(4, '0')}`
}

export async function ensureSaleInvoiceNumber(tx, schema, sale) {
  if (sale?.invoiceNumber) return sale
  const invoiceNumber = await allocateInvoiceNumber(tx, schema, sale.date)
  const [updated] = await tx
    .update(schema.sales)
    .set({ invoiceNumber })
    .where(eq(schema.sales.id, sale.id))
    .returning()
  return updated || { ...sale, invoiceNumber }
}

export async function loadSaleInvoiceRow(tx, schema, id) {
  const [row] = await tx
    .select({
      id: schema.sales.id,
      date: schema.sales.date,
      productId: schema.sales.productId,
      customOrderId: schema.sales.customOrderId,
      productName: schema.products.name,
      customTitle: schema.customOrders.title,
      customCustomerName: schema.customOrders.customerName,
      quantity: schema.sales.quantity,
      salePricePerUnit: schema.sales.salePricePerUnit,
      channel: schema.sales.channel,
      notes: schema.sales.notes,
      invoiceNumber: schema.sales.invoiceNumber,
      customerName: schema.sales.customerName,
      paymentStatus: schema.sales.paymentStatus,
      paymentMethod: schema.sales.paymentMethod,
      paidAt: schema.sales.paidAt,
      discountAmount: schema.sales.discountAmount,
      discountKind: schema.sales.discountKind,
      discountPercent: schema.sales.discountPercent,
      downPaymentAmount: schema.sales.downPaymentAmount,
      invoiceLocked: schema.sales.invoiceLocked,
      dueDate: schema.sales.dueDate
    })
    .from(schema.sales)
    .leftJoin(schema.products, eq(schema.sales.productId, schema.products.id))
    .leftJoin(schema.customOrders, eq(schema.sales.customOrderId, schema.customOrders.id))
    .where(eq(schema.sales.id, id))
  return row || null
}

function invoiceLineType(line) {
  return line.lineType === 'service' ? 'service' : line.lineType === 'product' ? 'product' : 'catalog'
}

function invoiceMergeKey(line, unitPrice) {
  const unit = String(line.unit || '').trim()
  if (line.lineType === 'service') {
    if (line.serviceId) return `service:${line.serviceId}:${unit}:${unitPrice}`
    return `service:${String(line.name || '').trim().toLowerCase()}:${unit}:${unitPrice}`
  }
  if (line.lineType === 'product' && line.packagingId) {
    return `product:${line.packagingId}:${unit}:${unitPrice}`
  }
  if (line.catalogItemId) return `catalog:${line.catalogItemId}:${unit}:${unitPrice}`
  return `name:${invoiceLineType(line)}:${String(line.name || '').trim().toLowerCase()}:${line.code || ''}:${unit}:${unitPrice}`
}

function itemsFromRabLines(lines, section) {
  const merged = []
  const index = new Map()
  for (const line of lines || []) {
    const quantity = Math.max(Math.round(Number(line.quantity) || 0), 0)
    if (quantity <= 0) continue
    const originalQuantity = Math.max(Math.round(Number(line.originalQuantity ?? line.quantity) || 0), 0)
    const unitPrice = Math.max(Math.round(Number(line.salePrice) || 0), 0)
    const key = invoiceMergeKey(line, unitPrice)
    const existing = index.get(key)
    if (existing) {
      existing.quantity += quantity
      existing.originalQuantity = Math.max(existing.originalQuantity || 0, originalQuantity)
      existing.amount = existing.quantity * existing.unitPrice
      existing.note = existing.originalQuantity > existing.quantity ? `Qty RAB ${existing.originalQuantity}` : ''
      continue
    }
    const item = {
      name: String(line.name || '').trim() || 'Item',
      code: line.code || '',
      lineType: invoiceLineType(line),
      section,
      quantity,
      originalQuantity,
      note: originalQuantity > quantity ? `Qty RAB ${originalQuantity}` : '',
      unit: String(line.unit || '').trim() || (line.lineType === 'service' ? 'titik' : ''),
      unitPrice,
      amount: quantity * unitPrice
    }
    index.set(key, item)
    merged.push(item)
  }
  return merged
}

function invoiceSectionsFromItems(items) {
  const list = items || []
  const rab = list.filter((item) => item.section === 'rab')
  const extra = list.filter((item) => item.section === 'extra')
  const lot = list.filter((item) => item.section === 'lot')
  const other = list.filter((item) => item.section !== 'rab' && item.section !== 'extra' && item.section !== 'lot')
  return [
    rab.length ? { key: 'rab', title: 'Item RAB', items: rab } : null,
    extra.length ? { key: 'extra', title: 'Tambahan / penggantian', items: extra } : null,
    lot.length ? { key: 'lot', title: null, items: lot } : null,
    other.length ? { key: 'other', title: null, items: other } : null
  ].filter(Boolean)
}

function buildInvoiceItems(row, rabLines, extraLines, lotItem = null) {
  const recordedQty = Math.max(Math.round(Number(row.quantity) || 0), 0)
  const recordedUnitPrice = Math.max(Math.round(Number(row.salePricePerUnit) || 0), 0)
  const recorded = recordedQty * recordedUnitPrice
  const rabItems = itemsFromRabLines(rabLines, 'rab')
  const extraItems = itemsFromRabLines(extraLines, 'extra')
  const lotItems = lotItem ? [lotItem] : []
  const lineItems = [...rabItems, ...extraItems, ...lotItems]
  if (!lineItems.length) {
    const items = [
      {
        name: row.productName || row.customTitle || 'Proyek',
        code: '',
        lineType: 'catalog',
        section: 'rab',
        quantity: recordedQty || 1,
        unit: '',
        unitPrice: recordedUnitPrice,
        amount: recorded
      }
    ]
    return {
      items,
      sections: invoiceSectionsFromItems(items),
      subtotal: recorded,
      saleRecorded: recorded,
      saleOutOfSync: false,
      invoiceLocked: !!row.invoiceLocked
    }
  }

  const lineSum = lineItems.reduce((sum, item) => sum + item.amount, 0)
  const locked = !!row.invoiceLocked
  return {
    items: lineItems,
    sections: invoiceSectionsFromItems(lineItems),
    subtotal: lineSum,
    saleRecorded: recorded,
    saleOutOfSync: !locked && recorded !== lineSum,
    invoiceLocked: locked
  }
}

export function toInvoicePayload(row, settings, rabLines = [], extraLines = [], lotItem = null) {
  const { items, sections, subtotal, saleRecorded, saleOutOfSync, invoiceLocked } = buildInvoiceItems(
    row,
    rabLines,
    extraLines,
    lotItem
  )
  const discount = Math.min(Math.max(Math.round(Number(row.discountAmount) || 0), 0), subtotal)
  const discountKind = row.discountKind === 'percent' ? 'percent' : 'amount'
  const discountPercent = Math.min(Math.max(Number(row.discountPercent) || 0, 0), 100)
  const afterDiscount = subtotal - discount
  const downPayment = clampDownPayment(row.downPaymentAmount, afterDiscount)
  const paid = row.paymentStatus === 'paid'
  const methodLabel = PAYMENT_METHOD_LABEL[row.paymentMethod] || row.paymentMethod || null
  const customerName = row.customerName || row.customCustomerName || '—'
  const title = String(row.productName || row.customTitle || '').trim() || null
  const businessName = settings.invoiceBusinessName || 'OCN'
  return {
    id: row.id,
    productId: row.productId || null,
    invoiceNumber: row.invoiceNumber,
    date: row.date,
    title,
    customerName,
    channel: row.channel,
    channelLabel: CHANNEL_LABEL[row.channel] || row.channel,
    paymentStatus: paid ? 'paid' : 'unpaid',
    paymentStatusLabel: paid ? PAYMENT_STATUS_LABEL.paid : PAYMENT_STATUS_LABEL.unpaid,
    paymentMethod: paid ? row.paymentMethod || null : null,
    paymentMethodLabel: paid ? methodLabel : null,
    paidAt: paid ? row.paidAt || null : null,
    notes: row.notes,
    isCustom: !!row.customOrderId,
    item: items[0] || null,
    items,
    sections,
    subtotal,
    discount,
    discountKind,
    discountPercent,
    discountLabel:
      discount > 0
        ? discountKind === 'percent'
          ? `Diskon ${discountPercent}%`
          : 'Diskon'
        : null,
    downPayment,
    downPaymentLabel: downPayment > 0 ? 'Uang muka (DP)' : null,
    dueDate: row.dueDate || null,
    total: afterDiscount - downPayment,
    saleRecorded,
    saleOutOfSync,
    invoiceLocked: !!invoiceLocked,
    official: resolveOfficialInvoiceCopy(settings, {
      title: title || 'pekerjaan ini',
      customerName,
      businessName,
      jobTypeLabel: '',
      quoteNumber: row.invoiceNumber || ''
    }),
    city: String(settings.receiptCity || '').trim() || 'Denpasar',
    receipts: [],
    business: {
      name: businessName,
      address: settings.invoiceAddress || null,
      phone: settings.invoicePhone || null,
      design: settings.docDesign,
      footer: settings.invoiceFooter || 'Terima kasih telah berbelanja.'
    }
  }
}

// Kwitansi aktif proyek (DP lalu pelunasan) untuk blok "Kwitansi terkait" di invoice.
async function loadInvoiceReceipts(db, schema, row, payload) {
  if (!row.productId || !schema.paymentReceipts) return []
  const rows = await db
    .select({
      number: schema.paymentReceipts.number,
      kind: schema.paymentReceipts.kind,
      issuedAt: schema.paymentReceipts.issuedAt,
      saleId: schema.paymentReceipts.saleId,
      dpAmount: schema.projectDownPayments.amount
    })
    .from(schema.paymentReceipts)
    .leftJoin(schema.projectDownPayments, eq(schema.projectDownPayments.id, schema.paymentReceipts.downPaymentId))
    .where(and(eq(schema.paymentReceipts.productId, row.productId), isNull(schema.paymentReceipts.voidedAt)))
  return rows
    .filter((r) => r.kind === 'dp' || r.saleId === row.id)
    .map((r) => ({
      number: r.number,
      kind: r.kind,
      date: String(r.issuedAt || '').slice(0, 10),
      amount: r.kind === 'dp' ? Math.max(Math.round(Number(r.dpAmount) || 0), 0) : payload.total
    }))
    .sort((a, b) => (a.kind === b.kind ? a.date.localeCompare(b.date) || a.number.localeCompare(b.number) : a.kind === 'dp' ? -1 : 1))
}

export async function buildInvoicePayload(db, schema, row, settings) {
  let orderId = row.customOrderId || null
  if (!orderId && row.productId) {
    const [rab] = await db
      .select({ id: schema.customOrders.id })
      .from(schema.customOrders)
      .where(eq(schema.customOrders.projectId, row.productId))
      .limit(1)
    orderId = rab?.id || null
  }
  let rabLines = []
  if (orderId) {
    const map = await loadRabLines(db, [orderId])
    rabLines = presentRabLines(map.get(orderId) || [])
  }
  let extraLines = []
  if (row.productId) {
    const productId = row.productId
    const [adjMap, extraMap] = await Promise.all([
      loadProjectRabAdjustments(db, schema, [productId]),
      loadProjectExtraLines(db, schema, [productId])
    ])
    rabLines = applyRabAdjustments(rabLines, adjMap.get(productId) || []).filter(
      (line) => !line.omitted && (Number(line.quantity) || 0) > 0
    )
    extraLines = extraMap.get(productId) || []
  }
  let lotItem = null
  if (row.productId) {
    const usageMap = await loadMaterialUsagesByProduct(db, schema, [row.productId])
    const [project] = await db
      .select({ consumableLotSale: schema.products.consumableLotSale })
      .from(schema.products)
      .where(eq(schema.products.id, row.productId))
    lotItem = consumableLotItem(
      materialUsageTotal(usageMap.get(row.productId) || []),
      settings,
      project?.consumableLotSale
    )
  }
  const payload = toInvoicePayload(row, settings, rabLines, extraLines, lotItem)
  payload.receipts = await loadInvoiceReceipts(db, schema, row, payload)
  return payload
}

export function newShareToken() {
  return randomBytes(24).toString('base64url')
}

export function clampShareTtlDays(value) {
  const n = Math.round(Number(value) || 7)
  return Math.min(Math.max(n, 1), 365)
}
