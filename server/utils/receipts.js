import { and, eq, inArray, isNull, like, sql } from 'drizzle-orm'
import { schema } from '../db/index.js'
import { logAudit } from './audit.js'
import { decideSettlementAction, nextReceiptNumber, receiptPrefix } from './receiptRules.js'

// Kunci advisory agar dua transaksi tidak mengambil nomor kwitansi yang sama.
const RECEIPT_LOCK = 81_2611

export async function allocateReceiptNumber(tx, dateYmd) {
  await tx.execute(sql`select pg_advisory_xact_lock(${RECEIPT_LOCK})`)
  const prefix = receiptPrefix(dateYmd)
  const rows = await tx
    .select({ number: schema.paymentReceipts.number })
    .from(schema.paymentReceipts)
    .where(like(schema.paymentReceipts.number, `${prefix}%`))
  // Kwitansi termin Proyek Sistem & langganan memakai urutan KWT yang sama.
  const systemRows = await tx
    .select({ number: schema.systemProjectPayments.receiptNumber })
    .from(schema.systemProjectPayments)
    .where(like(schema.systemProjectPayments.receiptNumber, `${prefix}%`))
  // Kwitansi yang pernah keluar untuk termin yang invoicenya lalu dibatalkan.
  const voidedRows = await tx
    .select({ number: schema.systemVoidedInvoices.receiptNumber })
    .from(schema.systemVoidedInvoices)
    .where(like(schema.systemVoidedInvoices.receiptNumber, `${prefix}%`))
  const subscriptionRows = await tx
    .select({ number: schema.subscriptionInvoices.receiptNumber })
    .from(schema.subscriptionInvoices)
    .where(like(schema.subscriptionInvoices.receiptNumber, `${prefix}%`))
  return nextReceiptNumber(
    [...rows, ...systemRows, ...voidedRows, ...subscriptionRows].map((r) => r.number),
    dateYmd
  )
}

export async function issueDownPaymentReceipt(tx, dp) {
  const issuedAt = String(dp.date).slice(0, 10)
  const number = await allocateReceiptNumber(tx, issuedAt)
  const [row] = await tx
    .insert(schema.paymentReceipts)
    .values({ number, kind: 'dp', productId: dp.productId, downPaymentId: dp.id, issuedAt })
    .returning()
  return row
}

export async function voidReceiptsWhere(tx, { downPaymentIds, saleId } = {}) {
  const cond = []
  if (downPaymentIds?.length) cond.push(inArray(schema.paymentReceipts.downPaymentId, downPaymentIds))
  else if (saleId) cond.push(eq(schema.paymentReceipts.saleId, saleId))
  else return []
  return tx
    .update(schema.paymentReceipts)
    .set({ voidedAt: new Date() })
    .where(and(...cond, isNull(schema.paymentReceipts.voidedAt)))
    .returning()
}

export async function activeReceiptsForDownPayments(db, dpIds) {
  if (!dpIds?.length) return new Map()
  const rows = await db
    .select({
      id: schema.paymentReceipts.id,
      number: schema.paymentReceipts.number,
      downPaymentId: schema.paymentReceipts.downPaymentId
    })
    .from(schema.paymentReceipts)
    .where(and(inArray(schema.paymentReceipts.downPaymentId, dpIds), isNull(schema.paymentReceipts.voidedAt)))
  return new Map(rows.map((r) => [r.downPaymentId, { id: r.id, number: r.number }]))
}

export async function activeSettlementReceipt(db, saleId) {
  if (!saleId) return null
  const [row] = await db
    .select({ id: schema.paymentReceipts.id, number: schema.paymentReceipts.number })
    .from(schema.paymentReceipts)
    .where(and(eq(schema.paymentReceipts.saleId, saleId), isNull(schema.paymentReceipts.voidedAt)))
    .limit(1)
  return row || null
}

// Panggil setelah status bayar penjualan berubah. Terbitkan/batalkan kwitansi pelunasan.
export async function syncSettlementReceipt(tx, sale) {
  const active = await activeSettlementReceipt(tx, sale.id)
  const action = decideSettlementAction(sale, active)
  if (action === 'issue') {
    const issuedAt = String(sale.paidAt || sale.date).slice(0, 10)
    const number = await allocateReceiptNumber(tx, issuedAt)
    const [receipt] = await tx
      .insert(schema.paymentReceipts)
      .values({ number, kind: 'settlement', productId: sale.productId, saleId: sale.id, issuedAt })
      .returning()
    return { action, receipt }
  }
  if (action === 'void') {
    const [receipt] = await voidReceiptsWhere(tx, { saleId: sale.id })
    return { action, receipt }
  }
  return { action, receipt: active }
}

export async function auditReceipt(event, kind, receipt) {
  if (!receipt) return
  await logAudit(event, {
    action: kind === 'void' ? 'delete' : 'create',
    entity: 'receipt',
    entityId: receipt.id,
    summary: `${kind === 'void' ? 'Batalkan' : 'Terbitkan'} kwitansi ${receipt.number}`
  })
}
