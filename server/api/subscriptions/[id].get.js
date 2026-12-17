import { useDb } from '../../db/index.js'
import { idParam } from '../../utils/systemProjects.js'
import { loadSubscriptionDetail } from '../../utils/subscriptionBilling.js'
import { rateChangeOptions } from '../../../utils/subscriptions.js'
import { localDateStr } from '../../utils/dates.js'

export default defineEventHandler(async (event) => {
  const detail = await loadSubscriptionDetail(useDb(), idParam(event))
  return {
    ...detail,
    rateChangeOptions: rateChangeOptions({ anchor: detail.anchorDate, cycle: detail.cycle, billed: detail.periodsBilled, noticeDate: localDateStr(), count: 8 })
  }
})
