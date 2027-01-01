import { and, desc, eq, gt, sql } from 'drizzle-orm'
import { assertExpenseCategory } from './expenseCategory.js'
import { setExpenseProducts } from './expenseProducts.js'
import { applyMaterialStockDelta } from './materialStock.js'
import { assertLotCanBeRebuilt, createPurchaseLot, deletePurchaseLot } from './packagingLots.js'
import { sanitizeText } from './sanitizeText.js'
import {
  isMeterUnit,
  parseMetersPerRoll,
  purchaseStockMultiplier,
  purchaseUnitOf,
  stockQtyFromPurchase,
  stockUnitPriceFromPurchase
} from './cableRoll.js'

function lineAmount(qty, unitPrice) {
  return Math.round((Number(qty) || 0) * (Number(unitPrice) || 0))
}

function extraFees(body) {
  return {
    shippingFee: Math.max(Math.round(Number(body.shippingFee) || 0), 0),
    platformFee: Math.max(Math.round(Number(body.platformFee) || 0), 0)
  }
}

function landedUnitPrices(lines, extras) {
  const amounts = lines.map((l) => lineAmount(l.quantity, l.unitPrice))
  const goods = amounts.reduce((a, b) => a + b, 0)
  if (!goods || extras <= 0) {
    return lines.map((l, i) => ({ ...l, landedUnit: l.unitPrice, extraShare: 0, goodsAmount: amounts[i] }))
  }
  let allocated = 0
  return lines.map((l, i) => {
    const share = i === lines.length - 1 ? extras - allocated : Math.round((extras * amounts[i]) / goods)
    allocated += share
    const landedAmount = amounts[i] + share
    const qty = Number(l.quantity) || 0
    return {
      ...l,
      extraShare: share,
      goodsAmount: amounts[i],
      landedUnit: qty > 0 ? Math.round(landedAmount / qty) : l.unitPrice
    }
  })
}

export function parsePurchaseQty(value) {
  return Math.max(Math.round(Number(value) || 0), 0)
}

function parseStockQuantity(line, quantity) {
  if (line.stockQuantity === undefined || line.stockQuantity === null || line.stockQuantity === '') {
    return quantity
  }
  const stock = Number(line.stockQuantity) || 0
  if (stock < 0) {
    throw createError({ statusCode: 400, statusMessage: 'Qty masuk stok tidak boleh negatif' })
  }
  if (stock > quantity) {
    throw createError({ statusCode: 400, statusMessage: 'Qty masuk stok tidak boleh lebih dari qty beli' })
  }
  return Math.max(Math.round(stock), 0)
}

export function parsePurchaseBody(body) {
  const supplier = sanitizeText(body.supplier || '')
  const notes = body.notes ? sanitizeText(body.notes) || null : null
  if (!body.date || !supplier) {
    throw createError({ statusCode: 400, statusMessage: 'Tanggal dan supplier wajib diisi' })
  }
  const rawLines = Array.isArray(body.lines) ? body.lines : []
  const lines = rawLines
    .map((l) => {
      const quantity = parsePurchaseQty(l.quantity)
      return {
        itemType: l.itemType === 'packaging' ? 'packaging' : 'material',
        materialId: l.itemType === 'packaging' ? null : Number(l.materialId) || null,
        packagingId: l.itemType === 'packaging' ? Number(l.packagingId) || null : null,
        quantity,
        stockQuantity: Math.min(parseStockQuantity(l, quantity), quantity),
        unitPrice: Math.round(Number(l.unitPrice) || 0)
      }
    })
    .filter(
      (l) =>
        l.quantity > 0 &&
        ((l.itemType === 'material' && l.materialId) || (l.itemType === 'packaging' && l.packagingId))
    )

  if (!lines.length) throw createError({ statusCode: 400, statusMessage: 'Minimal satu baris barang dengan qty > 0' })

  const projectIdRaw = Number(body.projectId)
  const projectId = Number.isInteger(projectIdRaw) && projectIdRaw > 0 ? projectIdRaw : null

  const { shippingFee, platformFee } = extraFees(body)
  const extras = shippingFee + platformFee
  const goodsTotal = lines.reduce((a, l) => a + lineAmount(l.quantity, l.unitPrice), 0)
  const totalAmount = goodsTotal + extras
  const priced = landedUnitPrices(lines, extras)

  return {
    date: body.date,
    supplier,
    notes,
    projectId,
    shippingFee,
    platformFee,
    extras,
    totalAmount,
    lines,
    priced,
    category: String(body.category || '').trim()
  }
}

async function assertProject(tx, schema, projectId) {
  if (!projectId) return
  const [project] = await tx
    .select({ id: schema.products.id })
    .from(schema.products)
    .where(eq(schema.products.id, projectId))
  if (!project) throw createError({ statusCode: 400, statusMessage: 'Proyek tidak ditemukan' })
}

function packagingMeterMultiplier(packaging) {
  const stored = purchaseStockMultiplier(packaging)
  if (stored > 1) return stored
  if (isMeterUnit(packaging?.unit)) return 1
  const parsed = parseMetersPerRoll(packaging)
  return parsed > 1 ? parsed : 1
}

function packagingStockDelta(packaging, stockQuantity) {
  const qty = Math.max(Math.round(Number(stockQuantity) || 0), 0)
  return qty * packagingMeterMultiplier(packaging)
}

async function loadPackagingRow(tx, schema, packagingId) {
  const [row] = await tx.select().from(schema.packaging).where(eq(schema.packaging.id, packagingId))
  return row || null
}

async function loadMaterialRow(tx, schema, materialId) {
  const [row] = await tx.select().from(schema.materials).where(eq(schema.materials.id, materialId))
  return row || null
}

/** Selisih stok per barang antara baris lama dan baris baru: [{ itemType, itemId, delta }]. */
export function netStockChanges(oldLines, newLines, itemOf) {
  const net = new Map()
  const add = (line, sign) => {
    const itemId = line.itemType === 'material' ? line.materialId : line.packagingId
    const item = itemId && itemOf(line.itemType, itemId)
    if (!item) return
    const qty = line.stockQuantity ?? line.quantity
    const delta = line.itemType === 'material' ? stockQtyFromPurchase(item, qty) : packagingStockDelta(item, qty)
    const key = `${line.itemType}:${itemId}`
    const row = net.get(key) || { itemType: line.itemType, itemId, delta: 0 }
    row.delta += sign * delta
    net.set(key, row)
  }
  for (const line of oldLines) add(line, -1)
  for (const line of newLines) add(line, 1)
  return [...net.values()].filter((row) => row.delta)
}

// Stok diubah sebesar selisihnya saja. Dulu stok lama ditarik dulu (berhenti di 0) lalu baris baru
// ditambahkan penuh, sehingga barang yang sudah terpakai muncul lagi saat pembelian disimpan ulang.
export async function applyPurchaseStock(tx, schema, oldLines, newLines) {
  const items = new Map()
  for (const { itemType, materialId, packagingId } of [...oldLines, ...newLines]) {
    const id = itemType === 'material' ? materialId : packagingId
    if (!id || items.has(`${itemType}:${id}`)) continue
    const load = itemType === 'material' ? loadMaterialRow : loadPackagingRow
    items.set(`${itemType}:${id}`, await load(tx, schema, id))
  }
  for (const { itemType, itemId, delta } of netStockChanges(oldLines, newLines, (type, id) => items.get(`${type}:${id}`))) {
    if (itemType === 'material') {
      await applyMaterialStockDelta(tx, schema, { id: itemId, delta })
      continue
    }
    const stock = schema.packaging.stockQuantity
    await tx
      .update(schema.packaging)
      // Pengurangan berhenti di 0, tetapi stok yang sudah minus tidak ikut dinaikkan ke 0.
      .set({ stockQuantity: delta > 0 ? sql`${stock} + ${delta}` : sql`GREATEST(${stock} + ${delta}, LEAST(${stock}, 0))` })
      .where(eq(schema.packaging.id, itemId))
  }
}

async function insertPricedLines(tx, schema, purchase, priced) {
  const names = []
  for (const line of priced) {
    const amount = lineAmount(line.quantity, line.unitPrice)
    const [savedLine] = await tx
      .insert(schema.supplierPurchaseLines)
      .values({
        purchaseId: purchase.id,
        itemType: line.itemType,
        materialId: line.materialId,
        packagingId: line.packagingId,
        quantity: line.quantity,
        stockQuantity: line.stockQuantity,
        unitPrice: line.unitPrice,
        amount
      })
      .returning()

    if (line.itemType === 'material') {
      const material = await loadMaterialRow(tx, schema, line.materialId)
      if (!material) throw createError({ statusCode: 400, statusMessage: 'Perlengkapan tidak ditemukan' })
      if (line.stockQuantity > 0) {
        await applyMaterialStockDelta(tx, schema, {
          id: line.materialId,
          delta: 0,
          pricePerUnit: stockUnitPriceFromPurchase(material, line.landedUnit)
        })
      }
      names.push(`${material.name} ${line.quantity} ${purchaseUnitOf(material)}`)
    } else {
      const packaging = await loadPackagingRow(tx, schema, line.packagingId)
      if (!packaging) throw createError({ statusCode: 400, statusMessage: 'Produk tidak ditemukan' })
      const multiplier = packagingMeterMultiplier(packaging)
      const purchaseUnit = packaging.purchaseUnit || (multiplier > 1 ? 'roll' : packaging.unit)
      if (line.stockQuantity > 0) {
        const meterPrice =
          multiplier > 1 ? Math.max(Math.round(Number(line.landedUnit || 0) / multiplier), 0) : line.landedUnit
        const [updated] = await tx
          .update(schema.packaging)
          .set({ pricePerUnit: meterPrice })
          .where(eq(schema.packaging.id, line.packagingId))
          .returning({ name: schema.packaging.name, unit: schema.packaging.unit })
        if (!updated) throw createError({ statusCode: 400, statusMessage: 'Produk tidak ditemukan' })
      }
      const quantityIn = packagingStockDelta(packaging, line.quantity)
      const stockIn = packagingStockDelta(packaging, line.stockQuantity)
      await createPurchaseLot(tx, schema, {
        line: savedLine,
        purchase,
        quantityIn,
        usedNow: Math.max(quantityIn - stockIn, 0)
      })
      names.push(`${packaging.name} ${line.quantity} ${purchaseUnit}`)
    }
  }
  return names
}

function extrasNote({ extras, shippingFee, platformFee }) {
  return extras ? ` · ongkir ${shippingFee.toLocaleString('id-ID')} · fee ${platformFee.toLocaleString('id-ID')}` : ''
}

function purchaseExpenseDescription(supplier, names, parsed) {
  return `Pembelian ke ${supplier}: ${names.join(', ')}${extrasNote(parsed)}`
}

async function syncPurchaseExpense(tx, schema, { purchase, parsed, names, expenseId }) {
  const hasMaterial = parsed.lines.some((l) => l.itemType === 'material')
  const hasPackaging = parsed.lines.some((l) => l.itemType === 'packaging')
  const fallback = hasMaterial ? 'material' : hasPackaging ? 'packaging' : 'other'
  const cat = await assertExpenseCategory(tx, schema, parsed.category || fallback)
  const payload = {
    date: parsed.date,
    category: cat.key,
    description: purchaseExpenseDescription(purchase.supplier, names, parsed),
    amount: parsed.totalAmount,
    relatedProductId: parsed.projectId
  }

  let expense = null
  if (expenseId) {
    const [updated] = await tx
      .update(schema.expenses)
      .set(payload)
      .where(eq(schema.expenses.id, expenseId))
      .returning()
    expense = updated || null
  }
  if (!expense) {
    ;[expense] = await tx.insert(schema.expenses).values(payload).returning()
  }
  await setExpenseProducts(tx, schema, expense.id, parsed.projectId ? [parsed.projectId] : [])
  return expense
}

async function linkPurchaseExpense(tx, schema, purchase, expense) {
  if (purchase.expenseId === expense.id) return purchase
  const [updated] = await tx
    .update(schema.supplierPurchases)
    .set({ expenseId: expense.id })
    .where(eq(schema.supplierPurchases.id, purchase.id))
    .returning()
  return updated
}

export async function createSupplierPurchase(tx, schema, body) {
  const parsed = parsePurchaseBody(body)
  await assertProject(tx, schema, parsed.projectId)

  const [purchase] = await tx
    .insert(schema.supplierPurchases)
    .values({
      date: parsed.date,
      supplier: parsed.supplier,
      notes: parsed.notes,
      totalAmount: parsed.totalAmount,
      shippingFee: parsed.shippingFee,
      platformFee: parsed.platformFee,
      projectId: parsed.projectId
    })
    .returning()

  const names = await insertPricedLines(tx, schema, purchase, parsed.priced)
  await applyPurchaseStock(tx, schema, [], parsed.priced)
  const expense = await syncPurchaseExpense(tx, schema, {
    purchase,
    parsed,
    names,
    expenseId: null
  })
  const updated = await linkPurchaseExpense(tx, schema, purchase, expense)
  return { purchase: updated, expense }
}

export async function updateSupplierPurchase(tx, schema, id, body) {
  const parsed = parsePurchaseBody(body)
  await assertProject(tx, schema, parsed.projectId)

  const [existing] = await tx.select().from(schema.supplierPurchases).where(eq(schema.supplierPurchases.id, id))
  if (!existing) throw createError({ statusCode: 404, statusMessage: 'Pembelian tidak ditemukan' })

  const oldLines = await tx
    .select()
    .from(schema.supplierPurchaseLines)
    .where(eq(schema.supplierPurchaseLines.purchaseId, id))
  for (const line of oldLines) {
    await assertLotCanBeRebuilt(tx, schema, line.id)
  }
  for (const line of oldLines) {
    await deletePurchaseLot(tx, schema, line.id)
  }
  await tx.delete(schema.supplierPurchaseLines).where(eq(schema.supplierPurchaseLines.purchaseId, id))

  const [purchase] = await tx
    .update(schema.supplierPurchases)
    .set({
      date: parsed.date,
      supplier: parsed.supplier,
      notes: parsed.notes,
      totalAmount: parsed.totalAmount,
      shippingFee: parsed.shippingFee,
      platformFee: parsed.platformFee,
      projectId: parsed.projectId
    })
    .where(eq(schema.supplierPurchases.id, id))
    .returning()

  const names = await insertPricedLines(tx, schema, purchase, parsed.priced)
  await applyPurchaseStock(tx, schema, oldLines, parsed.priced)
  const expense = await syncPurchaseExpense(tx, schema, {
    purchase,
    parsed,
    names,
    expenseId: existing.expenseId
  })
  const updated = await linkPurchaseExpense(tx, schema, purchase, expense)
  return { purchase: updated, expense }
}

/** Hitung ulang baris dan total dari harga baru. `changes`: [{ lineId, unitPrice }]. */
export function repricePurchase(purchase, lines, body = {}) {
  const changes = new Map((Array.isArray(body.lines) ? body.lines : []).map((l) => [Number(l.lineId), Math.round(Number(l.unitPrice))]))
  for (const [lineId, unitPrice] of changes) {
    if (!lines.some((l) => l.id === lineId)) {
      throw createError({ statusCode: 400, statusMessage: `Baris ${lineId} bukan bagian dari pembelian ini` })
    }
    if (!(unitPrice >= 0)) throw createError({ statusCode: 400, statusMessage: 'Harga tidak valid' })
  }
  const { shippingFee, platformFee } = extraFees({
    shippingFee: body.shippingFee ?? purchase.shippingFee,
    platformFee: body.platformFee ?? purchase.platformFee
  })
  const extras = shippingFee + platformFee
  const before = landedUnitPrices(lines, (purchase.shippingFee || 0) + (purchase.platformFee || 0))
  const after = landedUnitPrices(lines.map((l) => ({ ...l, unitPrice: changes.get(l.id) ?? l.unitPrice })), extras)
  return {
    shippingFee,
    platformFee,
    extras,
    totalAmount: after.reduce((total, l) => total + l.goodsAmount, 0) + extras,
    lines: after.map((l, i) => ({ ...l, amount: l.goodsAmount, previousLandedUnit: before[i].landedUnit }))
  }
}

// Harga barang mengikuti pembelian terakhir. Hanya disesuaikan bila harganya memang masih
// berasal dari baris ini: belum diubah manual dan belum ada pembelian yang lebih baru.
async function syncItemPrice(tx, schema, line) {
  if (!(line.stockQuantity > 0) || line.landedUnit === line.previousLandedUnit) return
  const isMaterial = line.itemType === 'material'
  const table = isMaterial ? schema.materials : schema.packaging
  const column = isMaterial ? schema.supplierPurchaseLines.materialId : schema.supplierPurchaseLines.packagingId
  const itemId = isMaterial ? line.materialId : line.packagingId
  const [item] = await tx.select().from(table).where(eq(table.id, itemId))
  if (!item) return
  const perStockUnit = (price) =>
    isMaterial ? stockUnitPriceFromPurchase(item, price) : Math.round(price / packagingMeterMultiplier(item))
  if (item.pricePerUnit !== perStockUnit(line.previousLandedUnit)) return
  const [latest] = await tx
    .select({ id: schema.supplierPurchaseLines.id })
    .from(schema.supplierPurchaseLines)
    .innerJoin(schema.supplierPurchases, eq(schema.supplierPurchaseLines.purchaseId, schema.supplierPurchases.id))
    .where(and(eq(column, itemId), gt(schema.supplierPurchaseLines.stockQuantity, 0)))
    .orderBy(desc(schema.supplierPurchases.date), desc(schema.supplierPurchases.id), desc(schema.supplierPurchaseLines.id))
    .limit(1)
  if (latest?.id !== line.id) return
  await tx.update(table).set({ pricePerUnit: perStockUnit(line.landedUnit) }).where(eq(table.id, itemId))
}

// Koreksi harga saja. Berbeda dari updateSupplierPurchase, qty stok dan lot tidak disentuh,
// jadi aman untuk barang yang sudah terpakai di proyek.
export async function correctPurchasePrices(tx, schema, id, body) {
  const [existing] = await tx.select().from(schema.supplierPurchases).where(eq(schema.supplierPurchases.id, id)).for('update')
  if (!existing) throw createError({ statusCode: 404, statusMessage: 'Pembelian tidak ditemukan' })
  const [expense] = existing.expenseId
    ? await tx.select().from(schema.expenses).where(eq(schema.expenses.id, existing.expenseId))
    : []
  if (!expense) {
    throw createError({ statusCode: 409, statusMessage: 'Pengeluaran pembelian ini sudah dihapus. Simpan ulang pembeliannya di halaman Pembelian dulu.' })
  }
  const oldLines = await tx
    .select()
    .from(schema.supplierPurchaseLines)
    .where(eq(schema.supplierPurchaseLines.purchaseId, id))
    .orderBy(schema.supplierPurchaseLines.id)
  const priced = repricePurchase(existing, oldLines, body)

  for (const line of priced.lines) {
    await tx
      .update(schema.supplierPurchaseLines)
      .set({ unitPrice: line.unitPrice, amount: line.amount })
      .where(eq(schema.supplierPurchaseLines.id, line.id))
    await syncItemPrice(tx, schema, line)
  }
  const [purchase] = await tx
    .update(schema.supplierPurchases)
    .set({ shippingFee: priced.shippingFee, platformFee: priced.platformFee, totalAmount: priced.totalAmount })
    .where(eq(schema.supplierPurchases.id, id))
    .returning()
  await tx
    .update(schema.expenses)
    .set({
      amount: priced.totalAmount,
      description: expense.description.replace(/ · ongkir [\d.]+ · fee [\d.]+$/, '') + extrasNote(priced)
    })
    .where(eq(schema.expenses.id, expense.id))
  return { purchase, previousTotal: existing.totalAmount }
}
