import { asc, desc, eq, inArray, like } from 'drizzle-orm'
import { schema } from '../db/index.js'
import { systemQuoteTotals, formatSystemQuoteNumber, SYSTEM_PROJECT_STAGE_VALUES } from '../../utils/systemQuote.js'
import { normalizeScheme } from '../../utils/systemInvestment.js'
import { normalizeRevenueShare } from '../../utils/revenueShare.js'

export { systemQuoteTotals }

function text(value, max = 2000) {
  const s = String(value ?? '').replace(/\r\n/g, '\n').trim()
  return s ? s.slice(0, max) : null
}

function int(value, { min = 0, max = 2_000_000_000 } = {}) {
  const n = Math.round(Number(value))
  if (!Number.isFinite(n)) return min
  return Math.min(Math.max(n, min), max)
}

function dateOrNull(value) {
  const s = String(value || '').trim()
  return /^\d{4}-\d{2}-\d{2}$/.test(s) ? s : null
}

function positiveDays(value) {
  const n = Number(value)
  if (!Number.isFinite(n) || n < 0) return 0
  return Math.round(n * 100) / 100
}

export function idParam(event, name = 'id') {
  const id = Number(getRouterParam(event, name))
  if (!Number.isInteger(id) || id <= 0) throw createError({ statusCode: 400, statusMessage: 'ID tidak valid' })
  return id
}

// ---------- Peran & tarif ----------

export function parseRoleBody(body = {}) {
  const name = text(body.name, 80)
  if (!name) throw createError({ statusCode: 400, statusMessage: 'Nama peran wajib diisi' })
  const dayCostRaw = body.dayCost
  return {
    name,
    description: text(body.description, 300),
    dayRate: int(body.dayRate),
    dayCost: dayCostRaw === null || dayCostRaw === '' || dayCostRaw === undefined ? null : int(dayCostRaw),
    active: body.active !== false,
    sortOrder: int(body.sortOrder, { max: 9999 })
  }
}

// ---------- Template modul ----------

export function parseTemplateBody(body = {}) {
  const name = text(body.name, 160)
  if (!name) throw createError({ statusCode: 400, statusMessage: 'Nama modul wajib diisi' })
  const roles = (Array.isArray(body.roles) ? body.roles : [])
    .map((r, i) => ({ roleId: int(r.roleId), days: positiveDays(r.days), sortOrder: i }))
    .filter((r) => r.roleId > 0 && r.days > 0)
  if (!roles.length) throw createError({ statusCode: 400, statusMessage: 'Isi minimal satu peran dengan jumlah hari' })
  return {
    header: { name, category: text(body.category, 80), description: text(body.description, 1000) },
    roles
  }
}

export async function loadTemplates(db, ids = null) {
  const templates = await db
    .select()
    .from(schema.systemModuleTemplates)
    .where(ids ? inArray(schema.systemModuleTemplates.id, ids) : undefined)
    .orderBy(asc(schema.systemModuleTemplates.category), asc(schema.systemModuleTemplates.name))
  if (!templates.length) return []
  const lines = await db
    .select({
      id: schema.systemModuleTemplateRoles.id,
      templateId: schema.systemModuleTemplateRoles.templateId,
      roleId: schema.systemModuleTemplateRoles.roleId,
      days: schema.systemModuleTemplateRoles.days,
      sortOrder: schema.systemModuleTemplateRoles.sortOrder,
      roleName: schema.systemRoles.name,
      dayRate: schema.systemRoles.dayRate,
      dayCost: schema.systemRoles.dayCost,
      roleActive: schema.systemRoles.active
    })
    .from(schema.systemModuleTemplateRoles)
    .innerJoin(schema.systemRoles, eq(schema.systemRoles.id, schema.systemModuleTemplateRoles.roleId))
    .where(inArray(schema.systemModuleTemplateRoles.templateId, templates.map((t) => t.id)))
    .orderBy(asc(schema.systemModuleTemplateRoles.sortOrder))
  return templates.map((t) => {
    const roles = lines.filter((l) => l.templateId === t.id)
    const days = roles.reduce((s, r) => s + Number(r.days || 0), 0)
    const price = Math.round(roles.reduce((s, r) => s + Number(r.days || 0) * r.dayRate, 0))
    return { ...t, roles, days: Math.round(days * 100) / 100, price }
  })
}

export async function replaceTemplateRoles(tx, templateId, roles) {
  await tx.delete(schema.systemModuleTemplateRoles).where(eq(schema.systemModuleTemplateRoles.templateId, templateId))
  if (roles.length) {
    await tx.insert(schema.systemModuleTemplateRoles).values(roles.map((r) => ({ ...r, templateId })))
  }
}

// ---------- Proyek ----------

export function parseProjectBody(body = {}, { partial = false } = {}) {
  const out = {}
  const has = (k) => Object.prototype.hasOwnProperty.call(body, k)
  if (!partial || has('name')) {
    out.name = text(body.name, 200)
    if (!out.name) throw createError({ statusCode: 400, statusMessage: 'Nama proyek wajib diisi' })
  }
  if (!partial || has('customerName')) {
    out.customerName = text(body.customerName, 200)
    if (!out.customerName && !(Number(body.customerId) > 0)) throw createError({ statusCode: 400, statusMessage: 'Nama klien wajib diisi' })
  }
  for (const k of ['customerContact', 'customerAddress', 'picName', 'kind', 'nextAction', 'contractNumber', 'team']) {
    if (!partial || has(k)) out[k] = text(body[k], 500)
  }
  for (const k of ['description', 'notes']) {
    if (!partial || has(k)) out[k] = text(body[k], 5000)
  }
  for (const k of ['nextActionDate', 'startedAt', 'targetHandoverAt', 'handoverAt']) {
    if (!partial || has(k)) out[k] = dateOrNull(body[k])
  }
  if (!partial || has('estimatedValue')) {
    out.estimatedValue = body.estimatedValue === null || body.estimatedValue === '' || body.estimatedValue === undefined
      ? null
      : int(body.estimatedValue)
  }
  if (!partial || has('businessModel')) {
    out.businessModel = body.businessModel === 'investment' ? 'investment' : 'sale'
  }
  if (!partial || has('partnerTerms')) out.partnerTerms = text(body.partnerTerms, 5000)
  if (!partial || has('partnerScheme')) out.partnerScheme = normalizeScheme(body.partnerScheme)
  if (!partial || has('revenueShare')) out.revenueShare = normalizeRevenueShare(body.revenueShare)
  if (!partial || has('laborValue')) {
    out.laborValue = body.laborValue === null || body.laborValue === '' || body.laborValue === undefined ? null : int(body.laborValue)
  }
  if (has('stage')) {
    if (!SYSTEM_PROJECT_STAGE_VALUES.includes(body.stage)) {
      throw createError({ statusCode: 400, statusMessage: 'Tahap tidak valid' })
    }
    out.stage = body.stage
  }
  return out
}

export async function getProjectOr404(db, id) {
  const [row] = await db.select().from(schema.systemProjects).where(eq(schema.systemProjects.id, id))
  if (!row) throw createError({ statusCode: 404, statusMessage: 'Proyek tidak ditemukan' })
  return row
}

// ---------- Penawaran ----------

export async function getQuoteOr404(db, id) {
  const [row] = await db.select().from(schema.systemQuotes).where(eq(schema.systemQuotes.id, id))
  if (!row) throw createError({ statusCode: 404, statusMessage: 'Penawaran tidak ditemukan' })
  return row
}

export async function loadQuoteChildren(db, quoteIds) {
  const map = new Map(quoteIds.map((id) => [id, { modules: [], fixedItems: [], recurringItems: [], terms: [] }]))
  if (!quoteIds.length) return map
  const modules = await db
    .select()
    .from(schema.systemQuoteModules)
    .where(inArray(schema.systemQuoteModules.quoteId, quoteIds))
    .orderBy(asc(schema.systemQuoteModules.sortOrder), asc(schema.systemQuoteModules.id))
  const moduleIds = modules.map((m) => m.id)
  const roles = moduleIds.length
    ? await db
      .select()
      .from(schema.systemQuoteModuleRoles)
      .where(inArray(schema.systemQuoteModuleRoles.moduleId, moduleIds))
      .orderBy(asc(schema.systemQuoteModuleRoles.sortOrder), asc(schema.systemQuoteModuleRoles.id))
    : []
  for (const m of modules) {
    map.get(m.quoteId).modules.push({ ...m, roles: roles.filter((r) => r.moduleId === m.id) })
  }
  const [fixed, recurring, terms] = await Promise.all([
    db.select().from(schema.systemQuoteFixedItems).where(inArray(schema.systemQuoteFixedItems.quoteId, quoteIds)).orderBy(asc(schema.systemQuoteFixedItems.sortOrder)),
    db.select().from(schema.systemQuoteRecurringItems).where(inArray(schema.systemQuoteRecurringItems.quoteId, quoteIds)).orderBy(asc(schema.systemQuoteRecurringItems.sortOrder)),
    db.select().from(schema.systemQuoteTerms).where(inArray(schema.systemQuoteTerms.quoteId, quoteIds)).orderBy(asc(schema.systemQuoteTerms.sortOrder))
  ])
  for (const f of fixed) map.get(f.quoteId).fixedItems.push(f)
  for (const r of recurring) map.get(r.quoteId).recurringItems.push(r)
  for (const t of terms) map.get(t.quoteId).terms.push(t)
  return map
}

export async function loadQuoteFull(db, quote, rounding = 0) {
  const children = (await loadQuoteChildren(db, [quote.id])).get(quote.id)
  // Kolom `terms` (teks S&K) bertabrakan nama dengan baris termin → kirim sebagai termsText.
  const { terms: termsText, ...header } = quote
  const full = { ...header, termsText, ...children }
  return { ...full, totals: systemQuoteTotals(full, { rounding }) }
}

// Validasi isi penawaran dari editor. Tarif tiap baris peran ikut dikirim
// (snapshot); kalau baris baru tanpa tarif, ambil dari tabel peran.
export function parseQuoteBody(body = {}, rolesById = new Map()) {
  const modules = (Array.isArray(body.modules) ? body.modules : []).map((m, i) => {
    const name = text(m.name, 200)
    if (!name) throw createError({ statusCode: 400, statusMessage: `Nama modul ke-${i + 1} wajib diisi` })
    const roles = (Array.isArray(m.roles) ? m.roles : [])
      .map((r, j) => {
        const roleId = int(r.roleId) || null
        const role = roleId ? rolesById.get(roleId) : null
        const roleName = text(r.roleName, 80) || role?.name
        if (!roleName) return null
        const hasRate = r.dayRate !== undefined && r.dayRate !== null && r.dayRate !== ''
        const hasCost = r.dayCost !== undefined && r.dayCost !== null && r.dayCost !== ''
        return {
          roleId,
          roleName,
          days: positiveDays(r.days),
          dayRate: hasRate ? int(r.dayRate) : (role?.dayRate ?? 0),
          dayCost: hasCost ? int(r.dayCost) : (role?.dayCost ?? null),
          sortOrder: j
        }
      })
      .filter((r) => r && r.days > 0)
    return {
      templateId: int(m.templateId) || null,
      name,
      description: text(m.description, 2000),
      sortOrder: i,
      roles
    }
  })
  const fixedItems = (Array.isArray(body.fixedItems) ? body.fixedItems : [])
    .map((f, i) => ({ name: text(f.name, 200), amount: int(f.amount), sortOrder: i }))
    .filter((f) => f.name)
  const recurringItems = (Array.isArray(body.recurringItems) ? body.recurringItems : [])
    .map((r, i) => ({
      name: text(r.name, 200),
      description: text(r.description, 500),
      amount: int(r.amount),
      costAmount: int(r.costAmount),
      sortOrder: i
    }))
    .filter((r) => r.name)
  const terms = (Array.isArray(body.terms) ? body.terms : [])
    .map((t, i) => ({
      label: text(t.label, 120),
      trigger: text(t.trigger, 200),
      percent: Math.min(Math.max(Math.round(Number(t.percent) * 100) / 100 || 0, 0), 100),
      sortOrder: i
    }))
    .filter((t) => t.label)
  const header = {
    validUntil: dateOrNull(body.validUntil),
    recurringCycle: body.recurringCycle === 'yearly' ? 'yearly' : 'monthly',
    discount: int(body.discount),
    changeNote: text(body.changeNote, 1000),
    terms: text(body.termsText, 5000)
  }
  return { header, modules, fixedItems, recurringItems, terms }
}

export async function replaceQuoteChildren(tx, quoteId, { modules, fixedItems, recurringItems, terms }) {
  await tx.delete(schema.systemQuoteModules).where(eq(schema.systemQuoteModules.quoteId, quoteId))
  await tx.delete(schema.systemQuoteFixedItems).where(eq(schema.systemQuoteFixedItems.quoteId, quoteId))
  await tx.delete(schema.systemQuoteRecurringItems).where(eq(schema.systemQuoteRecurringItems.quoteId, quoteId))
  await tx.delete(schema.systemQuoteTerms).where(eq(schema.systemQuoteTerms.quoteId, quoteId))
  for (const m of modules) {
    const { roles, ...mod } = m
    const [created] = await tx.insert(schema.systemQuoteModules).values({ ...mod, quoteId }).returning({ id: schema.systemQuoteModules.id })
    if (roles.length) {
      await tx.insert(schema.systemQuoteModuleRoles).values(roles.map((r) => ({ ...r, moduleId: created.id })))
    }
  }
  if (fixedItems.length) await tx.insert(schema.systemQuoteFixedItems).values(fixedItems.map((f) => ({ ...f, quoteId })))
  if (recurringItems.length) await tx.insert(schema.systemQuoteRecurringItems).values(recurringItems.map((r) => ({ ...r, quoteId })))
  if (terms.length) await tx.insert(schema.systemQuoteTerms).values(terms.map((t) => ({ ...t, quoteId })))
}

// Ubah baris anak hasil load menjadi bentuk input replaceQuoteChildren (untuk salin versi).
export function childrenForCopy(children) {
  return {
    modules: children.modules.map((m, i) => ({
      templateId: m.templateId,
      name: m.name,
      description: m.description,
      sortOrder: i,
      roles: m.roles.map((r, j) => ({
        roleId: r.roleId, roleName: r.roleName, days: r.days, dayRate: r.dayRate, dayCost: r.dayCost, sortOrder: j
      }))
    })),
    fixedItems: children.fixedItems.map(({ name, amount, sortOrder }) => ({ name, amount, sortOrder })),
    recurringItems: children.recurringItems.map(({ name, description, amount, costAmount, sortOrder }) => ({ name, description, amount, costAmount, sortOrder })),
    terms: children.terms.map(({ label, trigger, percent, sortOrder }) => ({ label, trigger, percent, sortOrder }))
  }
}

export async function nextQuoteNumber(tx, year = new Date().getFullYear()) {
  const prefix = `PNW-${year}-`
  const rows = await tx
    .select({ number: schema.systemQuotes.number })
    .from(schema.systemQuotes)
    .where(like(schema.systemQuotes.number, `${prefix}%`))
  let max = 0
  for (const r of rows) {
    const n = Number(String(r.number).slice(prefix.length))
    if (Number.isFinite(n) && n > max) max = n
  }
  return formatSystemQuoteNumber(year, max + 1)
}

export const DEFAULT_TERMS = [
  { label: 'DP', trigger: 'Tanda tangan kontrak', percent: 30, sortOrder: 0 },
  { label: 'Termin 2', trigger: 'Selesai UAT', percent: 40, sortOrder: 1 },
  { label: 'Pelunasan', trigger: 'Serah terima (BAST)', percent: 30, sortOrder: 2 }
]

export async function latestQuotesByProject(db, projectIds) {
  if (!projectIds.length) return new Map()
  const quotes = await db
    .select()
    .from(schema.systemQuotes)
    .where(inArray(schema.systemQuotes.projectId, projectIds))
    .orderBy(desc(schema.systemQuotes.createdAt), desc(schema.systemQuotes.id))
  // Prioritas: penawaran yang disetujui, lalu versi terbaru yang belum diganti.
  const latest = new Map()
  for (const q of quotes) {
    if (q.status === 'approved' && !latest.has(q.projectId)) latest.set(q.projectId, q)
  }
  for (const q of quotes) {
    if (q.status === 'replaced') continue
    if (!latest.has(q.projectId)) latest.set(q.projectId, q)
  }
  return latest
}

// ---------- Hasil investasi (proyek jenis investasi) ----------

const RETURN_KIND_VALUES = ['profit_share', 'fixed', 'dividend', 'buyout', 'other']

export function parseInvestmentReturn(body = {}) {
  const amount = int(body.amount)
  if (!amount) throw createError({ statusCode: 400, statusMessage: 'Nominal hasil wajib diisi' })
  const date = dateOrNull(body.date)
  if (!date) throw createError({ statusCode: 400, statusMessage: 'Tanggal terima wajib diisi' })
  return {
    date,
    amount,
    kind: RETURN_KIND_VALUES.includes(body.kind) ? body.kind : 'other',
    period: text(body.period, 60),
    notes: text(body.notes, 1000)
  }
}

export async function getInvestmentReturnOr404(db, id) {
  const [row] = await db.select().from(schema.systemInvestmentReturns).where(eq(schema.systemInvestmentReturns.id, id))
  if (!row) throw createError({ statusCode: 404, statusMessage: 'Catatan hasil tidak ditemukan' })
  return row
}
