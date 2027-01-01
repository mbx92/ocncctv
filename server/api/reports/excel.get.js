import { loadReportData, sendReportFile } from '../../utils/reportData.js'
import { renderReportXlsx } from '../../utils/reportXlsx.js'

// GET /api/reports/excel: parameter dan isinya sama dengan /api/reports/pdf.
export default defineEventHandler(async (event) => {
  const data = await loadReportData(event)
  return sendReportFile(event, renderReportXlsx(data), `${data.filename}.xlsx`, 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')
})
