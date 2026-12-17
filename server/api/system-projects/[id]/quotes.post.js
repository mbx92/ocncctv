import { and, eq, inArray, max } from 'drizzle-orm'
import { useDb, schema } from '../../../db/index.js'
import { logAudit } from '../../../utils/audit.js'
import {
  DEFAULT_TERMS, childrenForCopy, getProjectOr404, getQuoteOr404, idParam,
  loadQuoteChildren, nextQuoteNumber, replaceQuoteChildren
} from '../../../utils/systemProjects.js'

function addDays(days) {
  const d = new Date()
  d.setDate(d.getDate() + days)
  return d.toISOString().slice(0, 10)
}

// Buat penawaran baru (v1, nomor baru) atau versi baru dari penawaran yang ada
// (nomor sama, versi +1, isi disalin, status draf).
export default defineEventHandler(async (event) => {
  const projectId = idParam(event)
  const body = (await readBody(event)) || {}
  const db = useDb()
  const project = await getProjectOr404(db, projectId)
  const fromId = Number(body.fromQuoteId) || 0

  const quote = await db.transaction(async (tx) => {
    if (fromId) {
      const source = await getQuoteOr404(tx, fromId)
      if (source.projectId !== projectId) throw createError({ statusCode: 400, statusMessage: 'Penawaran bukan milik proyek ini' })
      const [{ v }] = await tx.select({ v: max(schema.systemQuotes.version) }).from(schema.systemQuotes).where(eq(schema.systemQuotes.number, source.number))
      const [created] = await tx.insert(schema.systemQuotes).values({
        projectId,
        number: source.number,
        version: (v || source.version) + 1,
        status: 'draft',
        validUntil: addDays(30),
        recurringCycle: source.recurringCycle,
        discount: source.discount,
        terms: source.terms,
        changeNote: String(body.changeNote || '').trim() || null
      }).returning()
      const children = (await loadQuoteChildren(tx, [source.id])).get(source.id)
      await replaceQuoteChildren(tx, created.id, childrenForCopy(children))
      return created
    }
    const number = await nextQuoteNumber(tx)
    const [created] = await tx.insert(schema.systemQuotes).values({
      projectId,
      number,
      version: 1,
      status: 'draft',
      validUntil: addDays(30)
    }).returning()
    await replaceQuoteChildren(tx, created.id, { modules: [], fixedItems: [], recurringItems: [], terms: DEFAULT_TERMS })
    return created
  })

  if (project.stage === 'prospect') {
    await db.update(schema.systemProjects).set({ stage: 'quote', updatedAt: new Date() })
      .where(and(eq(schema.systemProjects.id, projectId), inArray(schema.systemProjects.stage, ['prospect'])))
  }
  await logAudit(event, {
    action: 'create',
    entity: 'system_quote',
    entityId: quote.id,
    summary: `Penawaran ${quote.number} v${quote.version} untuk "${project.name}"`
  })
  return quote
})
