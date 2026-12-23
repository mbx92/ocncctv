import { and, asc, desc, eq, gte, inArray, lte } from 'drizzle-orm'
import { useDb, schema } from '../db/index.js'
import { requireTechnician } from './rbac.js'
import { sanitizeText } from './sanitizeText.js'
import { addDaysYmd, localDateStr, monthStartStr, toDateStr } from './dates.js'
import { calendarEventKindLabel } from './calendarEvent.js'
import { normalizeProductStatus } from './projectStatus.js'
import { loadProjectFinanceMap } from './projectRevenue.js'
import { paidPeriod, scopeOf } from '../../utils/technicianPortal.js'

function money(value) {
  return Math.max(Math.round(Number(value) || 0), 0)
}

function mapProject(row, paidByProduct, lastPaid) {
  const wageAmount = money(row.wageAmount)
  const paidAmount = money(paidByProduct.get(row.id) || 0)
  return {
    id: row.id,
    name: sanitizeText(row.name) || row.name,
    status: row.status,
    customerName: row.customerName ? sanitizeText(row.customerName) : row.customerName,
    jobType: row.jobType,
    description: row.description ? sanitizeText(row.description) : row.description,
    plannedStartDate: row.plannedStartDate,
    startedAt: row.startedAt,
    completedAt: row.completedAt,
    wageAmount,
    paidAmount,
    unpaidAmount: Math.max(wageAmount - paidAmount, 0),
    lastPaidAt: lastPaid.get(row.id) || null
  }
}

async function paidByProductMap(db, technicianId) {
  const rows = await db
    .select({
      relatedProductId: schema.expenses.relatedProductId,
      amount: schema.expenses.amount,
      date: schema.expenses.date
    })
    .from(schema.expenses)
    .where(and(eq(schema.expenses.technicianId, technicianId), eq(schema.expenses.category, 'technician')))
  const paid = new Map()
  const lastPaid = new Map()
  let unassignedPaid = 0
  for (const row of rows) {
    const amount = money(row.amount)
    if (!row.relatedProductId) {
      unassignedPaid += amount
      continue
    }
    paid.set(row.relatedProductId, (paid.get(row.relatedProductId) || 0) + amount)
    const date = toDateStr(row.date)
    if (date > (lastPaid.get(row.relatedProductId) || '')) lastPaid.set(row.relatedProductId, date)
  }
  const month = paidPeriod(rows, monthStartStr())
  const year = paidPeriod(rows, `${localDateStr().slice(0, 4)}-01-01`)
  return { paid, lastPaid, unassignedPaid, month, year }
}

/** Upah yang sudah dibayar lewat Pengeluaran untuk satu proyek: { [technicianId]: jumlah }. */
export async function loadPaidWagesForProject(db, productId) {
  const rows = await db
    .select({ technicianId: schema.expenses.technicianId, amount: schema.expenses.amount })
    .from(schema.expenses)
    .where(and(eq(schema.expenses.relatedProductId, productId), eq(schema.expenses.category, 'technician')))
  const paid = {}
  for (const row of rows) {
    if (!row.technicianId) continue
    paid[row.technicianId] = (paid[row.technicianId] || 0) + money(row.amount)
  }
  return paid
}

export async function requireLinkedTechnicianId(event) {
  requireTechnician(event)
  const db = useDb()
  const [user] = await db
    .select({ technicianId: schema.users.technicianId })
    .from(schema.users)
    .where(eq(schema.users.id, event.context.auth.id))
  if (!user?.technicianId) {
    throw createError({ statusCode: 403, statusMessage: 'Akun teknisi belum terhubung. Hubungi admin.' })
  }
  return user.technicianId
}

export async function loadTechnicianWork(technicianId) {
  const db = useDb()
  const [technician] = await db.select().from(schema.technicians).where(eq(schema.technicians.id, technicianId))
  if (!technician) {
    throw createError({ statusCode: 404, statusMessage: 'Teknisi tidak ditemukan' })
  }

  const wageRows = await db
    .select({
      id: schema.products.id,
      name: schema.products.name,
      status: schema.products.status,
      customerName: schema.products.customerName,
      jobType: schema.products.jobType,
      description: schema.products.description,
      plannedStartDate: schema.products.plannedStartDate,
      startedAt: schema.products.startedAt,
      completedAt: schema.products.completedAt,
      wageAmount: schema.projectTechnicianWages.amount
    })
    .from(schema.projectTechnicianWages)
    .innerJoin(schema.products, eq(schema.projectTechnicianWages.productId, schema.products.id))
    .where(eq(schema.projectTechnicianWages.technicianId, technicianId))

  const merged = new Map()
  for (const row of wageRows) {
    const existing = merged.get(row.id)
    if (existing) existing.wageAmount += money(row.wageAmount)
    else merged.set(row.id, { ...row, wageAmount: money(row.wageAmount) })
  }

  const { paid, lastPaid, unassignedPaid, month, year } = await paidByProductMap(db, technicianId)
  const projects = [...merged.values()]
    .map((row) => mapProject(row, paid, lastPaid))
    .sort((a, b) => String(b.plannedStartDate || b.startedAt || '').localeCompare(String(a.plannedStartDate || a.startedAt || '')) || a.name.localeCompare(b.name, 'id'))

  const wageTotal = projects.reduce((sum, p) => sum + p.wageAmount, 0)
  const paidOnProjects = projects.reduce((sum, p) => sum + p.paidAmount, 0)
  const paidTotal = paidOnProjects + unassignedPaid
  const unpaidTotal = Math.max(wageTotal - paidOnProjects, 0)

  return {
    technician: { id: technician.id, name: sanitizeText(technician.name) || technician.name },
    summary: {
      projectCount: projects.length,
      wageTotal,
      paidTotal,
      unpaidTotal,
      unpaidCount: projects.filter((p) => p.unpaidAmount > 0).length,
      monthPaid: month.amount,
      monthCount: month.count,
      yearPaid: year.amount,
      yearCount: year.count
    },
    projects
  }
}

/** Rekan satu proyek: { [productId]: ['Agus', 'Rizky'] }. */
async function crewByProduct(db, productIds) {
  const crew = {}
  if (!productIds.length) return crew
  const rows = await db
    .select({ productId: schema.projectTechnicianWages.productId, name: schema.projectTechnicianWages.name })
    .from(schema.projectTechnicianWages)
    .where(inArray(schema.projectTechnicianWages.productId, productIds))
    .orderBy(asc(schema.projectTechnicianWages.sortOrder), asc(schema.projectTechnicianWages.id))
  for (const row of rows) {
    const name = sanitizeText(row.name) || row.name
    const list = (crew[row.productId] ||= [])
    if (!list.includes(name)) list.push(name)
  }
  return crew
}

/** Lingkup kerja tanpa harga: teknisi hanya perlu nama dan jumlahnya. */
async function loadScope(db, productId) {
  const finance = (await loadProjectFinanceMap(db, schema, [productId])).get(productId)
  return scopeOf([...(finance?.rab?.lines || []), ...(finance?.extraLines || [])])
}

/** Beranda teknisi: jadwal hari ini & besok di proyeknya, serta barang untuk pekerjaan terdekat. */
export async function loadTechnicianHome(technicianId) {
  const db = useDb()
  const work = await loadTechnicianWork(technicianId)
  const today = localDateStr()
  const tomorrow = addDaysYmd(today, 1)
  const ids = work.projects.map((p) => p.id)
  const byId = new Map(work.projects.map((p) => [p.id, p]))
  const [crew, events] = await Promise.all([
    crewByProduct(db, ids),
    ids.length
      ? db
          .select()
          .from(schema.calendarEvents)
          .where(and(inArray(schema.calendarEvents.productId, ids), gte(schema.calendarEvents.date, today), lte(schema.calendarEvents.date, tomorrow)))
      : []
  ])
  const me = [work.technician.name]
  const schedule = events.map((e) => ({
    key: `ev:${e.id}`,
    date: toDateStr(e.date),
    time: e.time || null,
    kind: calendarEventKindLabel[e.kind] || 'Jadwal',
    title: sanitizeText(e.title) || e.title,
    customer: byId.get(e.productId)?.customerName || null,
    productId: e.productId,
    technicians: me,
    to: `/projects/${e.productId}`
  }))
  for (const p of work.projects) {
    const date = toDateStr(p.plannedStartDate)
    if (normalizeProductStatus(p.status) !== 'waiting' || (date !== today && date !== tomorrow)) continue
    if (schedule.some((s) => s.productId === p.id && s.date === date)) continue
    schedule.push({ key: `pj:${p.id}`, date, time: null, kind: 'Mulai proyek', title: p.name, customer: p.customerName, productId: p.id, technicians: me, to: `/projects/${p.id}` })
  }
  schedule.sort((a, b) => a.date.localeCompare(b.date) || String(a.time || '99').localeCompare(String(b.time || '99')))

  const nextId = schedule[0]?.productId || work.projects.find((p) => normalizeProductStatus(p.status) === 'in_progress')?.id
  const next = nextId ? byId.get(nextId) : null
  const carry = next
    ? { id: next.id, label: next.customerName || next.name, items: (await loadScope(db, next.id)).filter((line) => !line.service) }
    : null
  return { ...work, today, tomorrow, schedule, crew, carry }
}

const VIEWABLE = /^(image\/(png|jpeg|webp|gif)|application\/pdf)$/

/** Hanya foto dan PDF di proyek teknisi ini; berkas lain tetap khusus admin. */
export async function loadTechnicianFiles(productId) {
  const rows = await useDb()
    .select()
    .from(schema.productFiles)
    .where(eq(schema.productFiles.productId, productId))
    .orderBy(desc(schema.productFiles.createdAt))
  return rows.filter((row) => VIEWABLE.test(row.contentType || ''))
}

/** Melempar 404 bila proyek bukan milik teknisi. */
export async function requireTechnicianProject(technicianId, productId) {
  const work = await loadTechnicianWork(technicianId)
  const project = work.projects.find((p) => p.id === productId)
  if (!project) throw createError({ statusCode: 404, statusMessage: 'Proyek tidak ditemukan' })
  return { technician: work.technician, project }
}

export async function loadTechnicianProject(technicianId, productId) {
  const { technician, project } = await requireTechnicianProject(technicianId, productId)
  const db = useDb()
  const [crew, scope, files] = await Promise.all([crewByProduct(db, [productId]), loadScope(db, productId), loadTechnicianFiles(productId)])
  return {
    technician,
    project: {
      ...project,
      crew: crew[productId] || [],
      scope,
      files: files.map(({ id, filename, sizeBytes, contentType, createdAt }) => ({ id, filename, sizeBytes, contentType, createdAt }))
    }
  }
}
