import { getSettings } from './settings.js'
import { toDateStr } from './dates.js'
import { REPORT_TABS } from './profitLoss.js'

/** Data satu tab Laporan untuk berkas unduhan; angkanya dari endpoint yang sama dengan halamannya. */
export async function loadReportData(event) {
  const q = getQuery(event)
  const tab = REPORT_TABS.some((t) => t.key === q.tab) ? q.tab : REPORT_TABS[0].key
  const dateFrom = toDateStr(q.dateFrom) || undefined
  const dateTo = toDateStr(q.dateTo) || undefined
  const query = { dateFrom, dateTo }
  const needs = (...tabs) => tabs.includes(tab)
  const [settings, summary, expenses, products, monthly, balance] = await Promise.all([
    getSettings(),
    needs('laba-rugi', 'proyek') ? event.$fetch('/api/reports/summary', { query }) : null,
    needs('laba-rugi', 'pengeluaran') ? event.$fetch('/api/reports/expenses', { query }) : null,
    needs('proyek') ? event.$fetch('/api/reports/products', { query }) : null,
    // Grafik melewati bulan berjalan, jadi ambil satu bulan lebih.
    needs('grafik', 'bulanan') ? event.$fetch('/api/reports/monthly', { query: { months: 13 } }) : null,
    needs('neraca') ? event.$fetch('/api/reports/balance', { query: { date: toDateStr(q.date) || undefined } }) : null
  ])
  const printedAt = new Date().toLocaleDateString('en-CA', { timeZone: 'Asia/Makassar' })
  const dated = balance?.date || (needs('grafik', 'bulanan') ? printedAt : dateTo || printedAt)
  return { tab, dateFrom, dateTo, printedAt, business: settings.invoiceBusinessName, summary, expenses, products, monthly, balance, filename: `Laporan-${tab}-${dated}` }
}

export function sendReportFile(event, bytes, name, type) {
  setResponseHeaders(event, { 'Content-Type': type, 'Content-Disposition': `attachment; filename="${name}"`, 'Cache-Control': 'no-store' })
  return Buffer.from(bytes)
}
