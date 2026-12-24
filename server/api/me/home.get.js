import { loadTechnicianHome, requireLinkedTechnicianId } from '../../utils/technicianWork.js'

export default defineEventHandler(async (event) => loadTechnicianHome(await requireLinkedTechnicianId(event)))
