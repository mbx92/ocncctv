import { eq } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { requireAdmin } from '../../utils/rbac.js'
import { logAudit } from '../../utils/audit.js'
import { getSettings } from '../../utils/settings.js'
import { normalizeNotice } from '../../../utils/suspendedNotice.js'
import { waNumber } from '../../../utils/serviceBlock.js'

export default defineEventHandler(async (event) => {
  requireAdmin(event)
  const notice = normalizeNotice((await readBody(event)) || {})
  if (notice.wa && !waNumber(notice.wa)) throw createError({ statusCode: 400, statusMessage: 'Nomor WhatsApp tidak valid' })
  const s = await getSettings()
  await useDb().update(schema.appSettings).set({ coolifyNotice: notice }).where(eq(schema.appSettings.id, s.id))
  await logAudit(event, { action: 'update', entity: 'settings', entityId: s.id, summary: 'Ubah halaman pemberitahuan layanan ditangguhkan' })
  return notice
})
