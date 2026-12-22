import { inArray } from 'drizzle-orm'
import { cableRollInfo } from './cableRoll.js'
import { suggestedSalePrice } from './salePrice.js'

const bad = (message) => createError({ statusCode: 400, statusMessage: message })

// Satuan & harga barang katalog untuk RAB. Kabel roll dihitung per meter, sama
// seperti pemilih katalog di halaman RAB.
export function catalogRabPrice(item) {
  const roll = cableRollInfo(item)
  return roll
    ? { unit: 'meter', cost: roll.pricePerMeter, metersPerRoll: roll.metersPerRoll }
    : { unit: item.unit || 'pcs', cost: Number(item.supplierPrice) || 0 }
}

const salePriceFor = (cost, settings) =>
  suggestedSalePrice(cost, settings?.defaultMarginPercent ?? 40, settings?.salePriceRounding ?? 500)

export function presentCatalogItem(item, settings) {
  const price = catalogRabPrice(item)
  return {
    katalog_id: item.id,
    kode: item.code,
    nama: item.name,
    kategori: item.category,
    satuan_rab: price.unit,
    meter_per_roll: price.metersPerRoll,
    harga_supplier: item.supplierPrice,
    harga_modal: price.cost,
    harga_jual_saran: salePriceFor(price.cost, settings)
  }
}

/** Ubah baris dari Claude menjadi baris RAB. `lookup` = { catalog, services, stock } berupa Map per id. */
export function resolveRabLines(input, lookup, settings) {
  return input.map((line, i) => {
    const no = `Baris ${i + 1}`
    const ids = [line.katalog_id, line.jasa_id, line.produk_id].filter(Boolean)
    if (ids.length > 1) throw bad(`${no}: isi salah satu saja dari katalog_id, jasa_id, atau produk_id`)
    if (line.jasa_id || line.jenis === 'jasa') {
      const service = line.jasa_id ? lookup.services.get(line.jasa_id) : null
      if (line.jasa_id && !service) throw bad(`${no}: jasa id ${line.jasa_id} tidak ditemukan`)
      const salePrice = line.harga_jual ?? service?.salePrice
      if (salePrice == null) throw bad(`${no}: harga_jual wajib untuk jasa di luar daftar`)
      return {
        lineType: 'service',
        serviceId: service?.id || null,
        name: line.nama || service?.name,
        unit: line.satuan || service?.unit || 'titik',
        quantity: line.qty,
        costPrice: 0,
        salePrice
      }
    }
    if (line.produk_id) {
      const item = lookup.stock.get(line.produk_id)
      if (!item) throw bad(`${no}: produk stok id ${line.produk_id} tidak ditemukan`)
      const cost = line.harga_modal ?? (Number(item.pricePerUnit) || 0)
      return {
        lineType: 'product',
        packagingId: item.id,
        name: item.name,
        unit: item.unit || 'pcs',
        quantity: line.qty,
        costPrice: cost,
        salePrice: line.harga_jual ?? salePriceFor(cost, settings)
      }
    }
    const item = line.katalog_id ? lookup.catalog.get(line.katalog_id) : null
    if (line.katalog_id && !item) throw bad(`${no}: barang katalog id ${line.katalog_id} tidak ditemukan`)
    const price = item ? catalogRabPrice(item) : null
    if (price && line.satuan && line.satuan.toLowerCase() !== price.unit.toLowerCase()) {
      throw bad(`${no}: "${item.name}" dihitung per ${price.unit}. Isi qty dalam ${price.unit}`)
    }
    const cost = line.harga_modal ?? price?.cost
    if (cost == null) throw bad(`${no}: harga_modal wajib untuk barang di luar katalog`)
    return {
      lineType: 'catalog',
      catalogItemId: item?.id || null,
      name: line.nama || item?.name,
      code: item?.code || '',
      unit: price?.unit || line.satuan || 'pcs',
      quantity: line.qty,
      costPrice: cost,
      salePrice: line.harga_jual ?? salePriceFor(cost, settings)
    }
  })
}

export async function loadRabLookup(input, { db, schema, api, mapCatalogItem }) {
  const byId = (rows) => new Map(rows.map((r) => [r.id, r]))
  const catalogIds = [...new Set(input.map((l) => l.katalog_id).filter(Boolean))]
  const table = schema.supplierCatalogItems
  const [catalog, services, stock] = await Promise.all([
    catalogIds.length ? db.select().from(table).where(inArray(table.id, catalogIds)) : [],
    input.some((l) => l.jasa_id) ? api('/api/services') : [],
    input.some((l) => l.produk_id) ? api('/api/packaging') : []
  ])
  return { catalog: byId(catalog.map(mapCatalogItem)), services: byId(services), stock: byId(stock) }
}
