import { and, eq, gte, lte, desc, or, exists, sql, inArray } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { purchaseItemLabelsByExpenseIds } from '../../utils/expenseProducts.js'

// Filter query: category, productId, systemProjectId, dateFrom, dateTo
export default defineEventHandler(async (event) => {
  const q = getQuery(event)
  const db = useDb()
  const conds = []
  if (q.category) conds.push(eq(schema.expenses.category, q.category))
  if (q.productId) {
    const pid = Number(q.productId)
    conds.push(
      or(
        eq(schema.expenses.relatedProductId, pid),
        exists(
          db
            .select({ one: sql`1` })
            .from(schema.expenseProducts)
            .where(
              and(eq(schema.expenseProducts.expenseId, schema.expenses.id), eq(schema.expenseProducts.productId, pid))
            )
        )
      )
    )
  }
  if (q.systemProjectId) conds.push(eq(schema.expenses.systemProjectId, Number(q.systemProjectId)))
  if (q.dateFrom) conds.push(gte(schema.expenses.date, q.dateFrom))
  if (q.dateTo) conds.push(lte(schema.expenses.date, q.dateTo))

  const list = await db
    .select({
      id: schema.expenses.id,
      date: schema.expenses.date,
      category: schema.expenses.category,
      categoryName: schema.expenseCategories.name,
      categoryColor: schema.expenseCategories.color,
      description: schema.expenses.description,
      amount: schema.expenses.amount,
      relatedProductId: schema.expenses.relatedProductId,
      technicianId: schema.expenses.technicianId,
      systemProjectId: schema.expenses.systemProjectId,
      systemProjectName: schema.systemProjects.name,
      technicianName: schema.technicians.name,
      productName: schema.products.name,
      fromMachine: schema.machines.id
    })
    .from(schema.expenses)
    .leftJoin(schema.products, eq(schema.expenses.relatedProductId, schema.products.id))
    .leftJoin(schema.technicians, eq(schema.expenses.technicianId, schema.technicians.id))
    .leftJoin(schema.expenseCategories, eq(schema.expenses.category, schema.expenseCategories.key))
    .leftJoin(schema.machines, eq(schema.machines.expenseId, schema.expenses.id))
    .leftJoin(schema.systemProjects, eq(schema.expenses.systemProjectId, schema.systemProjects.id))
    .where(conds.length ? and(...conds) : undefined)
    .orderBy(desc(schema.expenses.date), desc(schema.expenses.id))

  if (!list.length) return list

  const extra = await db
    .select({
      expenseId: schema.expenseProducts.expenseId,
      productId: schema.expenseProducts.productId,
      productName: schema.products.name
    })
    .from(schema.expenseProducts)
    .innerJoin(schema.products, eq(schema.expenseProducts.productId, schema.products.id))
    .where(
      inArray(
        schema.expenseProducts.expenseId,
        list.map((r) => r.id)
      )
    )

  const namesByExp = {}
  for (const r of extra) {
    ;(namesByExp[r.expenseId] ||= []).push(r.productName)
  }

  const purchaseLabels = await purchaseItemLabelsByExpenseIds(
    db,
    schema,
    list.map((r) => r.id)
  )

  return list.map((e) => {
    const fromMachine = Boolean(e.fromMachine)
    const names = namesByExp[e.id]
    const projectName = names?.length ? names.join(', ') : e.productName
    const bought = purchaseLabels.get(e.id)
    if (bought?.length) return { ...e, projectName, productName: bought.join(', '), fromPurchase: true, fromMachine }
    return { ...e, projectName, productName: projectName, fromPurchase: false, fromMachine }
  })
})
