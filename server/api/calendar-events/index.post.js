import { useDb, schema } from '../../db/index.js'
import { logAudit } from '../../utils/audit.js'
import { resolveCustomer } from '../../utils/customers.js'
import { parseCalendarEventBody } from '../../utils/calendarEvent.js'
import { queueReminderDispatch } from '../../utils/reminders.js'

export default defineEventHandler(async (event) => {
  const body = await readBody(event)
  const values = parseCalendarEventBody(body)
  const db = useDb()
  const row = await db.transaction(async (tx) => {
    const customer = await resolveCustomer(tx, body)
    const [created] = await tx.insert(schema.calendarEvents).values({ ...values, ...customer }).returning()
    return created
  })
  await logAudit(event, {
    action: 'create',
    entity: 'calendar_event',
    entityId: row.id,
    summary: `Jadwal ${row.kind} "${row.title}" ${row.date}`
  })
  queueReminderDispatch('calendar-create')
  return row
})
