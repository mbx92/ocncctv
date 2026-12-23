import { asc } from 'drizzle-orm'
import { useDb, schema } from '../../db/index.js'
import { loadTechnicianWork } from '../../utils/technicianWork.js'

// Sisa upah per teknisi, hanya yang masih ada sisanya.
export default defineEventHandler(async () => {
  const rows = await useDb().select({ id: schema.technicians.id }).from(schema.technicians).orderBy(asc(schema.technicians.name))
  const works = await Promise.all(rows.map((t) => loadTechnicianWork(t.id)))
  return works
    .filter((w) => w.summary.unpaidTotal > 0)
    .map((w) => ({
      id: w.technician.id,
      name: w.technician.name,
      amount: w.summary.unpaidTotal,
      projectCount: w.projects.filter((p) => p.unpaidAmount > 0).length
    }))
    .sort((a, b) => b.amount - a.amount)
})
