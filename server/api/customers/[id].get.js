import { useDb } from '../../db/index.js'
import { getCustomerOr404, loadCustomerRecords } from '../../utils/customers.js'
import { customerHistory, summarizeCustomer } from '../../../utils/customers.js'

export default defineEventHandler(async (event) => {
  const db = useDb()
  const { nameKey: _k, ...customer } = await getCustomerOr404(db, Number(getRouterParam(event, 'id')))
  const records = (await loadCustomerRecords(db, [customer.id])).get(customer.id)
  return { ...customer, ...summarizeCustomer(records), history: customerHistory(records) }
})
