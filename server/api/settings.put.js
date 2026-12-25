import { eq } from 'drizzle-orm'
import { useDb, schema } from '../db/index.js'
import { getSettings, presentSettings } from '../utils/settings.js'
import { requireAdmin } from '../utils/rbac.js'
import { logAudit } from '../utils/audit.js'
import { parseDocDesign } from '../utils/docDesign.js'
import { clampShareTtlDays } from '../utils/invoice.js'
import { SUBTOTAL_ROUNDING_OPTIONS } from '../../utils/systemQuote.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const body = await readBody(event)
  const current = await getSettings()
  const db = useDb()
  const patch = {
    electricityRatePerKwh: current.electricityRatePerKwh,
    machineUsageHoursPerMonth: current.machineUsageHoursPerMonth,
    defaultMarginPercent: Math.min(Math.max(Number(body.defaultMarginPercent) || 40, 0), 95),
    salePriceRounding: [0, 100, 500, 1000, 5000].includes(Math.round(Number(body.salePriceRounding)))
      ? Math.round(Number(body.salePriceRounding))
      : 500,
    invoiceBusinessName: String(body.invoiceBusinessName || '').trim() || 'OCN',
    invoiceAddress: String(body.invoiceAddress || '').trim() || null,
    invoicePhone: String(body.invoicePhone || '').trim() || null,
    invoiceFooter: String(body.invoiceFooter || '').replace(/\r\n/g, '\n').trim() || null,
    rabFooter: String(body.rabFooter || '').replace(/\r\n/g, '\n').trim() || null,
    quoteOfficialTitle: String(body.quoteOfficialTitle || '').replace(/\r\n/g, '\n').trim() || null,
    quoteOfficialGreeting: String(body.quoteOfficialGreeting || '').replace(/\r\n/g, '\n').trim() || null,
    quoteOfficialIntro: String(body.quoteOfficialIntro || '').replace(/\r\n/g, '\n').trim() || null,
    quoteOfficialTerms: String(body.quoteOfficialTerms || '').replace(/\r\n/g, '\n').trim() || null,
    quoteOfficialClosing: String(body.quoteOfficialClosing || '').replace(/\r\n/g, '\n').trim() || null,
    quoteOfficialSignOff: String(body.quoteOfficialSignOff || '').replace(/\r\n/g, '\n').trim() || null,
    quoteOfficialSigner: String(body.quoteOfficialSigner || '').replace(/\r\n/g, '\n').trim() || null,
    quoteOfficialSignHint: String(body.quoteOfficialSignHint || '').replace(/\r\n/g, '\n').trim() || null,
    invoiceShareTtlDays: clampShareTtlDays(body.invoiceShareTtlDays)
  }
  // Kolom baru: tablet lama tidak mengirimnya, jadi hanya diubah bila ada.
  if (Object.prototype.hasOwnProperty.call(body, 'docStyle')) patch.docStyle = body.docStyle === 'resmi' ? 'resmi' : 'ringkas'
  if (Object.prototype.hasOwnProperty.call(body, 'docDesign')) patch.docDesign = parseDocDesign(body.docDesign)
  if (Object.prototype.hasOwnProperty.call(body, 'accessStatements')) {
    patch.accessStatements = String(body.accessStatements || '').replace(/\r\n/g, '\n').trim().slice(0, 2000) || null
  }
  if (Object.prototype.hasOwnProperty.call(body, 'accessLinkDays')) patch.accessLinkDays = Math.min(Math.max(Math.round(Number(body.accessLinkDays)) || 7, 1), 30)
  if (Object.prototype.hasOwnProperty.call(body, 'accessHideSeconds')) patch.accessHideSeconds = Math.min(Math.max(Math.round(Number(body.accessHideSeconds)) || 30, 10), 300)
  // Tablet lama mengirim seluruh pengaturan tanpa receiptCity — jangan dikosongkan.
  if (Object.prototype.hasOwnProperty.call(body, 'receiptCity')) {
    patch.receiptCity = String(body.receiptCity || '').trim().slice(0, 80) || null
  }
  if (Object.prototype.hasOwnProperty.call(body, 'systemSubtotalRounding')) {
    const r = Math.round(Number(body.systemSubtotalRounding))
    patch.systemSubtotalRounding = SUBTOTAL_ROUNDING_OPTIONS.includes(r) ? r : 0
  }
  if (Object.prototype.hasOwnProperty.call(body, 'systemHoursPerDay')) {
    patch.systemHoursPerDay = Math.min(Math.max(Math.round(Number(body.systemHoursPerDay)) || 8, 1), 24)
  }
  if (Object.prototype.hasOwnProperty.call(body, 'systemDefaultRoleId')) {
    patch.systemDefaultRoleId = Number(body.systemDefaultRoleId) > 0 ? Math.round(Number(body.systemDefaultRoleId)) : null
  }
  if (Object.prototype.hasOwnProperty.call(body, 'erpSyncBaseUrl')) {
    patch.erpSyncBaseUrl = String(body.erpSyncBaseUrl || '').trim() || null
  }
  const nextKey = String(body.erpSyncApiKey || '').trim()
  if (nextKey) patch.erpSyncApiKey = nextKey
  const rows = await db
    .update(schema.appSettings)
    .set(patch)
    .where(eq(schema.appSettings.id, current.id))
    .returning()
  await logAudit(event, { action: 'update', entity: 'settings', entityId: current.id, summary: 'Ubah pengaturan' })
  return presentSettings(rows[0])
})
