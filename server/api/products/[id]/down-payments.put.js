import { asc, eq, inArray } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { requireAdmin } from '../../../utils/rbac.js'
import { logAudit } from '../../../utils/audit.js'
import { sanitizeText } from '../../../utils/sanitizeText.js'
import { downPaymentTotal } from '../../../utils/projectRevenue.js'
import { planDownPaymentSync } from '../../../utils/receiptRules.js'
import {
  activeReceiptsForDownPayments,
  auditReceipt,
  issueDownPaymentReceipt,
  voidReceiptsWhere
} from '../../../utils/receipts.js'

const METHODS = ['cash', 'transfer', 'other']

function parseDownPayments(body) {
  const incoming = Array.isArray(body?.downPayments) ? body.downPayments : []
  const rows = []
  for (const row of incoming) {
    const amount = Math.max(Math.round(Number(row?.amount) || 0), 0)
    const date = String(row?.date || '').slice(0, 10)
    if (!amount || !/^\d{4}-\d{2}-\d{2}$/.test(date)) continue
    const methodRaw = String(row?.method || 'transfer')
    const method = METHODS.includes(methodRaw) ? methodRaw : 'transfer'
    const id = Number(row?.id)
    rows.push({
      ...(Number.isInteger(id) && id > 0 ? { id } : {}),
      date,
      amount,
      method,
      notes: row?.notes ? sanitizeText(String(row.notes)) || null : null
    })
  }
  return rows
}

// Simpan daftar DP proyek. Baris dicocokkan per id (atau per urutan untuk tablet lama) supaya
// nomor kwitansi tetap; DP baru langsung mendapat kwitansi, DP yang dihapus kwitansinya dibatalkan.
export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const id = Number(getRouterParam(event, 'id'))
  const body = await readBody(event)
  const db = useDb()

  const [product] = await db.select({ id: schema.products.id }).from(schema.products).where(eq(schema.products.id, id))
  if (!product) throw createError({ statusCode: 404, statusMessage: 'Proyek tidak ditemukan' })

  const rows = parseDownPayments(body)

  const { saved, issued, voided } = await db.transaction(async (tx) => {
    const existing = await tx
      .select()
      .from(schema.projectDownPayments)
      .where(eq(schema.projectDownPayments.productId, id))
    const plan = planDownPaymentSync(existing, rows, { matchById: body?.matchById === true })
    const voided = await voidReceiptsWhere(tx, { downPaymentIds: plan.deletes })
    if (plan.deletes.length) {
      await tx.delete(schema.projectDownPayments).where(inArray(schema.projectDownPayments.id, plan.deletes))
    }
    for (const u of plan.updates) {
      await tx.update(schema.projectDownPayments).set(u.values).where(eq(schema.projectDownPayments.id, u.id))
    }
    const issued = []
    if (plan.inserts.length) {
      const created = await tx
        .insert(schema.projectDownPayments)
        .values(plan.inserts.map((values) => ({ productId: id, ...values })))
        .returning()
      for (const dp of created) issued.push(await issueDownPaymentReceipt(tx, dp))
    }
    const saved = await tx
      .select()
      .from(schema.projectDownPayments)
      .where(eq(schema.projectDownPayments.productId, id))
      .orderBy(asc(schema.projectDownPayments.date), asc(schema.projectDownPayments.id))
    return { saved, issued, voided }
  })

  const receipts = await activeReceiptsForDownPayments(
    db,
    saved.map((r) => r.id)
  )
  const downPayments = saved.map((r) => ({
    id: r.id,
    date: r.date,
    amount: r.amount,
    method: r.method,
    notes: r.notes,
    receipt: receipts.get(r.id) || null
  }))

  await logAudit(event, {
    action: 'update',
    entity: 'product',
    entityId: id,
    summary: `Ubah DP proyek id ${id} (${downPayments.length} catatan, ${downPaymentTotal(downPayments)})`
  })
  for (const r of issued) await auditReceipt(event, 'issue', r)
  for (const r of voided) await auditReceipt(event, 'void', r)
  return { ok: true, downPayments, downPaymentTotal: downPaymentTotal(downPayments) }
})
