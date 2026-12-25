import { and, eq, gt } from 'drizzle-orm'
import { useDb, schema } from '../db/index.js'
import { getSettings } from './settings.js'
import { loadProjectFinanceMap } from './projectRevenue.js'
import { saleSettled } from './salePayment.js'
import { terbilangRupiah } from './terbilang.js'
import { receiptSummary } from './receiptRules.js'

const METHOD_LABEL = { cash: 'Tunai', transfer: 'Transfer', other: 'Lainnya', marketplace: 'Lainnya' }
const STAMP = {
  dp: { text: 'DP', color: '#B45309' },
  settlement: { text: 'LUNAS', color: '#B42318' },
  void: { text: 'BATAL', color: '#7A8592' }
}

export function receiptPdfFilename(receipt) {
  return `Kwitansi-${String(receipt.number).replace(/[^0-9A-Za-z]+/g, '-')}.pdf`
}

// Satu payload dipakai halaman web, halaman publik, PDF, dan tablet. Isinya selalu dari data terkini.
export async function buildReceiptPayload(db, receiptId) {
  const [receipt] = await db.select().from(schema.paymentReceipts).where(eq(schema.paymentReceipts.id, receiptId))
  if (!receipt) throw createError({ statusCode: 404, statusMessage: 'Kwitansi tidak ditemukan' })
  const [product] = await db
    .select({ id: schema.products.id, name: schema.products.name, customerName: schema.products.customerName })
    .from(schema.products)
    .where(eq(schema.products.id, receipt.productId))
  const settings = await getSettings()
  const finance = (await loadProjectFinanceMap(db, schema, [receipt.productId])).get(receipt.productId)
  const dps = (finance?.downPayments || []).map((dp) => ({ ...dp, receiptNumber: dp.receipt?.number || null }))

  const saleQuery = db.select().from(schema.sales)
  const [sale] = receipt.saleId
    ? await saleQuery.where(eq(schema.sales.id, receipt.saleId))
    : await saleQuery.where(eq(schema.sales.productId, receipt.productId)).limit(1)
  const settled = sale ? saleSettled(sale) : null
  const projectValue = settled ? settled.net : finance?.summary?.revenue || 0
  const projectName = String(product?.name || '').trim() || 'proyek'
  const voided = !!receipt.voidedAt

  let amount = 0
  let purpose = ''
  let method = ''
  let summary
  if (receipt.kind === 'settlement') {
    amount = settled ? settled.due : 0
    purpose = `Pelunasan invoice ${sale?.invoiceNumber || '-'} · ${projectName}`
    method = METHOD_LABEL[sale?.paymentMethod] || '-'
    summary = receiptSummary({ kind: 'settlement', projectValue, downPayments: dps, settlementAmount: amount })
  } else {
    const dp = dps.find((row) => row.id === receipt.downPaymentId)
    amount = dp ? dp.amount : 0
    purpose = dp ? `Uang muka ${projectName}${dp.notes ? ` · ${dp.notes}` : ''}` : `Uang muka ${projectName} (DP sudah dihapus)`
    method = dp ? METHOD_LABEL[dp.method] || '-' : '-'
    summary = receiptSummary({ kind: 'dp', projectValue, downPayments: dps, downPaymentId: receipt.downPaymentId })
  }

  const businessName = settings.invoiceBusinessName || 'OCN'
  return {
    id: receipt.id,
    number: receipt.number,
    kind: receipt.kind,
    kindLabel: receipt.kind === 'settlement' ? 'PELUNASAN' : 'UANG MUKA',
    issuedAt: receipt.issuedAt,
    voided,
    stamp: voided ? STAMP.void : STAMP[receipt.kind] || STAMP.dp,
    productId: receipt.productId,
    projectName,
    business: { name: businessName, address: settings.invoiceAddress || null, phone: settings.invoicePhone || null, design: settings.docDesign },
    from: String(product?.customerName || sale?.customerName || '').trim() || 'Pelanggan',
    amount,
    amountWords: terbilangRupiah(amount),
    purpose,
    method,
    summaryTitle: 'RINGKASAN PROYEK',
    summary,
    city: String(settings.receiptCity || '').trim() || 'Denpasar',
    signer: String(settings.invoiceOfficialSigner || settings.quoteOfficialSigner || '').trim() || businessName,
    footer: voided
      ? 'Kwitansi ini telah DIBATALKAN dan tidak berlaku sebagai bukti pembayaran.'
      : 'Kwitansi ini sah sebagai bukti pembayaran dan diterbitkan oleh sistem OCN.'
  }
}

export async function loadPublicReceipt(token) {
  const raw = String(token || '').trim()
  if (!raw) throw createError({ statusCode: 404, statusMessage: 'Tautan tidak valid' })
  const db = useDb()
  const [link] = await db
    .select()
    .from(schema.receiptShareLinks)
    .where(and(eq(schema.receiptShareLinks.token, raw), gt(schema.receiptShareLinks.expiresAt, new Date())))
    .limit(1)
  if (!link) throw createError({ statusCode: 404, statusMessage: 'Tautan tidak valid atau sudah kedaluwarsa' })
  return { receipt: await buildReceiptPayload(db, link.receiptId), expiresAt: link.expiresAt }
}
