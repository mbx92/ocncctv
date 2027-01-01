import { eq, inArray } from 'drizzle-orm'
import { getSupplierCatalogSettings } from './supplierCatalogConfig.js'
import { findPackagingForLine, loadPackagingBase, matchKeyOf, normalizeKey, savePackagingLink } from './packagingMatch.js'
import { loadProjectScopeLines } from './projectLines.js'
import { freeForProject, lineStockQty, loadStockReservations } from './stockReserve.js'
import { createSupplierPurchase } from './supplierPurchase.js'
import {
  cableRollInfo,
  formatRollHint,
  isRollUnit,
  packagingRollInfo,
  requiredMeters,
  rollsForMeters,
  stockAsMeters
} from './cableRoll.js'

const purchasable = (lines) => (lines || []).filter((line) => (Number(line.quantity) || 0) > 0 && !line.omitted)

async function loadProjectPurchasedQty(db, schema, productId) {
  const rows = await db
    .select({
      packagingId: schema.supplierPurchaseLines.packagingId,
      quantity: schema.supplierPurchaseLines.quantity,
      stockQuantity: schema.supplierPurchaseLines.stockQuantity,
      itemType: schema.supplierPurchaseLines.itemType
    })
    .from(schema.supplierPurchaseLines)
    .innerJoin(
      schema.supplierPurchases,
      eq(schema.supplierPurchaseLines.purchaseId, schema.supplierPurchases.id)
    )
    .where(eq(schema.supplierPurchases.projectId, productId))

  const map = new Map()
  for (const row of rows) {
    if (row.itemType !== 'packaging' || !row.packagingId) continue
    const id = Number(row.packagingId)
    const prev = map.get(id) || { quantity: 0, stocked: 0 }
    prev.quantity += Math.max(Math.round(Number(row.quantity) || 0), 0)
    prev.stocked += Math.max(Math.round(Number(row.stockQuantity) || 0), 0)
    map.set(id, prev)
  }
  return map
}

/** Barang gudang yang sudah diambil proyek, dan sisa roll miliknya yang masih di gudang (satuan stok). */
async function loadProjectLotQty(db, schema, productId) {
  const taken = new Map()
  const ownTaken = new Map()
  const own = new Map()
  const add = (map, id, qty) => map.set(id, (map.get(id) || 0) + qty)
  const moves = await db
    .select({ packagingId: schema.packagingLots.packagingId, quantity: schema.packagingLotMoves.quantity, affectsStock: schema.packagingLotMoves.affectsStock, origin: schema.packagingLots.originProjectId, projectId: schema.packagingLotMoves.projectId })
    .from(schema.packagingLotMoves)
    .innerJoin(schema.packagingLots, eq(schema.packagingLotMoves.lotId, schema.packagingLots.id))
  const lots = await db.select().from(schema.packagingLots).where(eq(schema.packagingLots.originProjectId, productId))
  for (const lot of lots) add(own, lot.packagingId, Number(lot.quantityIn) || 0)
  for (const move of moves) {
    const qty = Number(move.quantity) || 0
    const mine = move.projectId === productId && move.affectsStock
    if (move.origin === productId) add(own, move.packagingId, -qty)
    if (mine) add(move.origin === productId ? ownTaken : taken, move.packagingId, qty)
  }
  return { taken, ownTaken, own }
}

async function loadRabPurchaseContext(db, schema, productId) {
  const scope = await loadProjectScopeLines(db, schema, [productId])
  const scopeLines = purchasable(scope.get(productId))
  const base = await loadPackagingBase(db, schema)
  const reservations = await loadStockReservations(db, schema, base)
  const catalogMap = await loadCatalogMap(
    db,
    schema,
    scopeLines.filter((line) => line.lineType === 'catalog').map((line) => line.catalogItemId)
  )
  const purchasedByPackaging = await loadProjectPurchasedQty(db, schema, productId)
  const { taken, ownTaken, own } = await loadProjectLotQty(db, schema, productId)
  const stockFor = new Map(
    base.packagingList.map((item) => {
      const info = reservations.get(item.id)
      return [item.id, {
        free: freeForProject(info, productId),
        own: Math.max(own.get(item.id) || 0, 0),
        taken: taken.get(item.id) || 0,
        ownTaken: ownTaken.get(item.id) || 0,
        reservedBy: (info?.projects || []).filter((row) => row.projectId !== productId).map((row) => row.name)
      }]
    })
  )
  return { scopeLines, ...base, catalogMap, purchasedByPackaging, stockFor, supplierName: defaultSupplierName() }
}

function defaultSupplierName() {
  return getSupplierCatalogSettings(useRuntimeConfig().supplierCatalog || {}).supplierName
}

function packagingValuesFromLine(line, catalogRow, supplierName) {
  const roll = cableRollInfo({
    name: line.name || catalogRow?.name,
    code: line.code || catalogRow?.code,
    unit: catalogRow?.unit || line.unit,
    supplierPrice: catalogRow?.supplierPrice,
    costPrice: line.costPrice,
    pricePerUnit: catalogRow?.supplierPrice,
    contentQty: catalogRow?.contentQty || catalogRow?.metersPerRoll
  })
  if (roll) {
    return {
      name: String(line.name || catalogRow?.name || 'Produk').trim() || 'Produk',
      unit: 'meter',
      purchaseUnit: 'roll',
      unitsPerPurchase: roll.metersPerRoll,
      pricePerUnit: roll.pricePerMeter,
      stockQuantity: 0,
      supplier: catalogRow?.supplierName || supplierName || null
    }
  }
  return {
    name: String(line.name || catalogRow?.name || 'Produk').trim() || 'Produk',
    unit: String(line.unit || catalogRow?.unit || 'pcs').trim() || 'pcs',
    purchaseUnit: null,
    unitsPerPurchase: 1,
    pricePerUnit: Math.max(Math.round(Number(line.costPrice ?? catalogRow?.supplierPrice) || 0), 0),
    stockQuantity: 0,
    supplier: catalogRow?.supplierName || supplierName || null
  }
}

function alreadyPurchasedQty(entry, roll) {
  if (!entry) return 0
  const bought = Math.max(Math.round(Number(entry.quantity) || 0), 0)
  if (roll) return bought * roll.metersPerRoll
  const stocked = Math.max(Math.round(Number(entry.stocked) || 0), 0)
  return Math.max(bought - stocked, 0)
}

async function loadCatalogMap(db, schema, catalogItemIds) {
  const ids = [...new Set((catalogItemIds || []).filter(Boolean))]
  const map = new Map()
  if (!ids.length) return map
  const rows = await db
    .select()
    .from(schema.supplierCatalogItems)
    .where(inArray(schema.supplierCatalogItems.id, ids))
  for (const row of rows) map.set(row.id, row)
  return map
}

function groupKeyForLine(line, packaging) {
  if (packaging?.id) return `p:${packaging.id}`
  return `new:${normalizeKey(line.name)}:${normalizeKey(line.code)}`
}

/** Kebutuhan proyek per barang: dipenuhi stok dulu, yang dibeli hanya kekurangannya. */
export function planRabPurchase({ scopeLines, packagingList, links, catalogMap, supplierName, purchasedByPackaging = new Map(), stockFor = new Map() }) {
  const groups = new Map()

  for (const line of scopeLines) {
    const requiredQty = Math.max(Math.round(Number(line.quantity) || 0), 0)
    if (requiredQty <= 0) continue

    const catalogRow = line.catalogItemId ? catalogMap.get(line.catalogItemId) : null
    const packaging = findPackagingForLine(packagingList, line, links)
    const key = groupKeyForLine(line, packaging)

    if (!groups.has(key)) {
      groups.set(key, {
        key,
        packaging,
        requiredQty: 0,
        sourceLineIds: [],
        name: line.name,
        code: line.code || '',
        unit: line.unit || '',
        source: line.source || 'rab',
        lineType: line.lineType,
        catalogItemId: line.catalogItemId || null,
        catalogRow,
        unitPrice: Math.max(Math.round(Number(line.costPrice ?? catalogRow?.supplierPrice) || 0), 0)
      })
    }

    const group = groups.get(key)
    group.requiredQty += requiredQty
    if (line.id) group.sourceLineIds.push(line.id)
  }

  const lines = []
  const skippedLines = []

  for (const group of groups.values()) {
    const roll = packagingRollInfo(group.packaging, group.catalogRow) || cableRollInfo({
      name: group.name,
      code: group.code,
      unit: group.catalogRow?.unit || group.unit,
      supplierPrice: group.catalogRow?.supplierPrice,
      costPrice: group.unitPrice,
      contentQty: group.catalogRow?.contentQty || group.catalogRow?.metersPerRoll
    })
    const needMeters = roll ? requiredMeters(group.requiredQty, group.unit, roll) : group.requiredQty
    const info = stockFor.get(group.packaging?.id)
    const inUnits = (stockQuantity) => stockAsMeters({ ...group.packaging, stockQuantity }, roll)
    // Roll yang dibeli untuk proyek ini sudah dihitung sebagai "sudah dibeli", jadi bukan stok lagi.
    const stockAvailable = info ? inUnits(Math.max(info.free - (roll ? info.own : 0), 0)) : 0
    const alreadyPurchased = group.packaging?.id
      ? alreadyPurchasedQty(purchasedByPackaging.get(Number(group.packaging.id)), roll) + (info ? inUnits(info.taken + (roll ? 0 : info.ownTaken)) : 0)
      : 0
    const remaining = Math.max(needMeters - alreadyPurchased, 0)
    const fromStock = Math.min(remaining, stockAvailable)
    const purchaseQty = roll ? rollsForMeters(remaining - fromStock, roll.metersPerRoll) : remaining - fromStock
    // Harga acuan dari RAB; kabel di RAB biasanya per meter, dibelinya per roll.
    const unitPrice = (roll && !isRollUnit(group.unit) ? group.unitPrice * roll.metersPerRoll : group.unitPrice) || roll?.rollPrice || 0
    const purchaseUnit = roll ? roll.purchaseUnit : group.unit

    if (remaining <= 0) {
      skippedLines.push({
        name: group.name,
        code: group.code,
        unit: roll ? roll.stockUnit : group.unit,
        source: group.source,
        requiredQuantity: needMeters,
        stockAvailable,
        alreadyPurchased,
        metersPerRoll: roll?.metersPerRoll || null,
        reason: 'already_purchased'
      })
      continue
    }

    lines.push({
      key: group.key,
      sourceLineIds: group.sourceLineIds,
      source: group.source,
      lineType: group.lineType,
      catalogItemId: group.catalogItemId,
      packagingId: group.packaging?.id || null,
      name: group.name,
      code: group.code,
      unit: purchaseUnit,
      requiredQuantity: needMeters,
      requiredUnit: roll ? roll.stockUnit : group.unit,
      stockAvailable,
      alreadyPurchased,
      remaining,
      fromStock,
      reservedBy: info?.reservedBy || [],
      quantity: purchaseQty,
      unitPrice,
      metersPerRoll: roll?.metersPerRoll || null,
      purchaseUnit: roll?.purchaseUnit || null,
      stockUnit: roll?.stockUnit || group.unit,
      conversionHint: roll ? formatRollHint(roll.metersPerRoll) : '',
      matchStatus: group.packaging ? 'matched' : 'missing',
      suggestedPackaging: group.packaging
        ? null
        : packagingValuesFromLine(
            {
              name: group.name,
              code: group.code,
              unit: group.unit,
              costPrice: group.unitPrice,
              catalogItemId: group.catalogItemId,
              packagingId: group.packaging?.id
            },
            group.catalogRow,
            supplierName
          )
    })
  }

  return { lines, skippedLines }
}

function emptyPurchaseMessage(scopeLines, skippedLines) {
  if (!scopeLines.length) {
    return 'Tidak ada barang yang perlu dibeli untuk proyek ini'
  }
  if (skippedLines.length) {
    return 'Semua barang proyek ini sudah dibeli'
  }
  return 'Tidak ada barang yang perlu dibeli untuk proyek ini'
}

// Kebutuhan proyek (RAB setelah pengurangan + tambahan) per produk gudang, dalam satuan stok.
// Baris yang dibatalkan tetap ikut sebagai kebutuhan 0, supaya produknya dikenali sebagai
// bagian lingkup proyek; produk di luar RAB/tambahan tidak muncul di map.
export async function loadProjectRequiredByPackaging(db, schema, productId) {
  const lines = (await loadProjectScopeLines(db, schema, [productId])).get(productId) || []
  const { packagingList, links } = await loadPackagingBase(db, schema)
  const required = new Map()
  for (const line of lines) {
    const packaging = findPackagingForLine(packagingList, line, links)
    if (!packaging) continue
    required.set(packaging.id, (required.get(packaging.id) || 0) + lineStockQty(line, packaging))
  }
  return { required, packagingList }
}

export async function evaluateRabPurchaseNeed(db, schema, productId) {
  const [project] = await db
    .select({ id: schema.products.id })
    .from(schema.products)
    .where(eq(schema.products.id, productId))
  if (!project) return { canPurchase: false, lineCount: 0, skippedCount: 0 }

  const ctx = await loadRabPurchaseContext(db, schema, productId)
  const { lines, skippedLines } = planRabPurchase(ctx)
  return {
    canPurchase: lines.length > 0,
    // Barang yang masih harus dibeli; 0 berarti sisanya cukup diambil dari stok.
    lineCount: lines.filter((line) => line.quantity > 0).length,
    skippedCount: skippedLines.length,
    scopeCount: ctx.scopeLines.length
  }
}

export async function buildRabPurchaseDraft(db, schema, productId) {
  const [project] = await db
    .select({ id: schema.products.id, name: schema.products.name })
    .from(schema.products)
    .where(eq(schema.products.id, productId))
  if (!project) throw createError({ statusCode: 404, statusMessage: 'Proyek tidak ditemukan' })

  const ctx = await loadRabPurchaseContext(db, schema, productId)
  const { lines, skippedLines } = planRabPurchase(ctx)

  if (!lines.length) {
    throw createError({
      statusCode: 400,
      statusMessage: emptyPurchaseMessage(ctx.scopeLines, skippedLines)
    })
  }

  return {
    projectId: project.id,
    projectName: project.name,
    suggestedSupplier: ctx.supplierName,
    lines,
    skippedLines
  }
}

/**
 * Isian satu barang dari dialog beli → qty beli, qty yang masuk stok, dan harga nota.
 * `item`: { quantity, unitPrice, fromStock }. Mengambil stok lebih sedikit berarti membeli lebih banyak.
 */
export function purchaseLineFromItem(line, item) {
  const quantity = Math.max(Math.round(Number(item.quantity) || 0), 0)
  const unitPrice = Math.round(Number(item.unitPrice) || 0)
  if (!quantity) throw createError({ statusCode: 400, statusMessage: `Jumlah beli "${line.name}" wajib diisi` })
  if (unitPrice <= 0) throw createError({ statusCode: 400, statusMessage: `Isi harga nota untuk "${line.name}"` })
  if (line.metersPerRoll) return { quantity, unitPrice, stockQuantity: quantity }
  const fromStock = Math.min(Math.max(Math.round(Number(item.fromStock ?? line.fromStock) || 0), 0), line.fromStock)
  return { quantity, unitPrice, stockQuantity: Math.max(quantity - (line.remaining - fromStock), 0) }
}

export async function resolveRabPurchaseLines(tx, schema, productId, items) {
  const wanted = new Map((Array.isArray(items) ? items : []).map((item) => [String(item?.key || ''), item]))
  if (!wanted.size) {
    throw createError({ statusCode: 400, statusMessage: 'Pilih minimal satu barang untuk dibeli. Muat ulang halaman bila daftarnya kosong.' })
  }
  const ctx = await loadRabPurchaseContext(tx, schema, productId)
  const { lines, skippedLines } = planRabPurchase(ctx)
  const chosen = lines.filter((line) => wanted.has(String(line.key)))
  if (chosen.length !== wanted.size) {
    throw createError({
      statusCode: 409,
      statusMessage: lines.length ? 'Kebutuhan proyek sudah berubah. Tutup lalu buka lagi daftarnya.' : emptyPurchaseMessage(ctx.scopeLines, skippedLines)
    })
  }

  const resolved = []
  for (const line of chosen) {
    const buy = purchaseLineFromItem(line, wanted.get(String(line.key)))
    let packagingId = line.packagingId
    if (!packagingId) {
      const values = line.suggestedPackaging
      const perPurchase = Math.max(Number(values.unitsPerPurchase) || 1, 1)
      const [created] = await tx
        .insert(schema.packaging)
        .values({ ...values, pricePerUnit: Math.round(buy.unitPrice / perPurchase) })
        .returning()
      packagingId = created.id
      // Pilihan "tidak ada yang sama" selesai begitu barangnya punya catatan stok sendiri.
      if (ctx.links.has(matchKeyOf(line))) await savePackagingLink(tx, schema, line, created.id)
    }
    resolved.push({ itemType: 'packaging', packagingId, ...buy })
  }
  return resolved
}

export async function createPurchaseFromRab(db, schema, productId, body) {
  return db.transaction(async (tx) => {
    // Kunci proyek supaya dua klik bersamaan tidak membeli barang yang sama dua kali.
    await tx.select({ id: schema.products.id }).from(schema.products).where(eq(schema.products.id, productId)).for('update')
    const lines = await resolveRabPurchaseLines(tx, schema, productId, body.items)
    return createSupplierPurchase(tx, schema, { ...body, projectId: productId, category: body.category || 'packaging', lines })
  })
}
