import { getSettings } from '../../utils/settings.js'
import { toDateStr } from '../../utils/dates.js'
import { REPORT_TABS } from '../../utils/profitLoss.js'
import { renderReportPdf } from '../../utils/reportPdf.js'

// GET /api/reports/pdf?tab=laba-rugi&dateFrom=&dateTo= — angkanya dari endpoint laporan yang sama dengan halamannya.
export default defineEventHandler(async (event) => {
  const q = getQuery(event)
  const tab = REPORT_TABS.some((t) => t.key === q.tab) ? q.tab : REPORT_TABS[0].key
  const dateFrom = toDateStr(q.dateFrom) || undefined
  const dateTo = toDateStr(q.dateTo) || undefined
  const query = { dateFrom, dateTo }
  const yearly = tab === 'grafik' || tab === 'bulanan'
  const [settings, summary, expenses, products, monthly] = await Promise.all([
    getSettings(),
    yearly ? null : event.$fetch('/api/reports/summary', { query }),
    yearly ? null : event.$fetch('/api/reports/expenses', { query }),
    tab === 'proyek' ? event.$fetch('/api/reports/products', { query }) : null,
    yearly ? event.$fetch('/api/reports/monthly', { query: { months: 12 } }) : null
  ])
  const printedAt = new Date().toLocaleDateString('en-CA', { timeZone: 'Asia/Makassar' })
  const bytes = await renderReportPdf({ tab, dateFrom, dateTo, printedAt, business: settings.invoiceBusinessName, summary, expenses, products, monthly })
  setResponseHeaders(event, {
    'Content-Type': 'application/pdf',
    'Content-Disposition': `attachment; filename="Laporan-${tab}-${dateTo && !yearly ? dateTo : printedAt}.pdf"`,
    'Cache-Control': 'no-store'
  })
  return Buffer.from(bytes)
})
