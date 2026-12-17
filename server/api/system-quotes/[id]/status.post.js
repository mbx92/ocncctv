import { and, eq, inArray, ne } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { logAudit } from '../../../utils/audit.js'
import { getProjectOr404, getQuoteOr404, idParam, loadQuoteChildren } from '../../../utils/systemProjects.js'
import { systemQuoteStatusLabel } from '../../../../utils/systemQuote.js'

// Alur status: draf → terkirim → disetujui / ditolak. Saat satu versi dikirim
// atau disetujui, versi lain dengan nomor sama yang masih draf/terkirim
// ditandai "diganti".
const ALLOWED = {
  draft: ['sent'],
  sent: ['approved', 'rejected', 'draft'],
  rejected: ['sent'],
  approved: ['sent'],
  replaced: []
}

export default defineEventHandler(async (event) => {
  const id = idParam(event)
  const { status } = (await readBody(event)) || {}
  const db = useDb()
  const quote = await getQuoteOr404(db, id)
  if (!(ALLOWED[quote.status] || []).includes(status)) {
    throw createError({ statusCode: 400, statusMessage: `Tidak bisa mengubah status ${systemQuoteStatusLabel(quote.status)} → ${systemQuoteStatusLabel(status)}` })
  }
  if (status === 'sent') {
    const children = (await loadQuoteChildren(db, [id])).get(id)
    if (!children.modules.length && !children.fixedItems.length) {
      throw createError({ statusCode: 400, statusMessage: 'Penawaran masih kosong' })
    }
    const pct = children.terms.reduce((s, t) => s + Number(t.percent || 0), 0)
    if (children.terms.length && Math.round(pct * 100) / 100 !== 100) {
      throw createError({ statusCode: 400, statusMessage: 'Total persen termin harus 100%' })
    }
  }
  const project = await getProjectOr404(db, quote.projectId)
  const now = new Date()
  await db.transaction(async (tx) => {
    const patch = { status, updatedAt: now }
    if (status === 'sent') patch.sentAt = now
    if (status === 'approved') patch.approvedAt = now
    if (status === 'draft' || status === 'sent') patch.approvedAt = null
    await tx.update(schema.systemQuotes).set(patch).where(eq(schema.systemQuotes.id, id))
    if (status === 'sent' || status === 'approved') {
      await tx.update(schema.systemQuotes).set({ status: 'replaced', updatedAt: now }).where(and(
        eq(schema.systemQuotes.number, quote.number),
        ne(schema.systemQuotes.id, id),
        inArray(schema.systemQuotes.status, status === 'approved' ? ['draft', 'sent', 'approved'] : ['draft', 'sent'])
      ))
    }
    const projectPatch = { updatedAt: now }
    if (status === 'sent' && project.stage === 'prospect') projectPatch.stage = 'quote'
    if (status === 'approved' && ['prospect', 'quote'].includes(project.stage)) projectPatch.stage = 'deal'
    await tx.update(schema.systemProjects).set(projectPatch).where(eq(schema.systemProjects.id, project.id))
  })
  await logAudit(event, {
    action: 'update',
    entity: 'system_quote',
    entityId: id,
    summary: `Penawaran ${quote.number} v${quote.version} → ${systemQuoteStatusLabel(status)}`
  })
  return { ok: true }
})
