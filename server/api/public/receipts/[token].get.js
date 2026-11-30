import { loadPublicReceipt } from '../../../utils/receiptPayload.js'

export default defineEventHandler(async (event) => {
  const { receipt, expiresAt } = await loadPublicReceipt(getRouterParam(event, 'token'))
  return { ...receipt, expiresAt }
})
