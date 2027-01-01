import { chartMonths, chartSpanText } from '../../utils/reportChart.js'
import { longDate, periodLine } from '../../utils/period.js'

/** Baris tanggal di bawah judul, sama untuk PDF dan Excel. */
export function reportSubtitle(data) {
  if (data.tab === 'neraca') return `Per ${longDate(data.balance?.date)}`
  if (data.tab === 'grafik') return chartSpanText(chartMonths(data.monthly, data.printedAt))
  if (data.tab === 'bulanan') return '12 bulan terakhir'
  return periodLine(data.dateFrom, data.dateTo)
}
