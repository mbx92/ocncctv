import { loadReportData, sendReportFile } from '../../utils/reportData.js'
import { renderReportPdf } from '../../utils/reportPdf.js'

// GET /api/reports/pdf?tab=laba-rugi&dateFrom=&dateTo= (neraca memakai &date=).
export default defineEventHandler(async (event) => {
  const data = await loadReportData(event)
  return sendReportFile(event, await renderReportPdf(data), `${data.filename}.pdf`, 'application/pdf')
})
