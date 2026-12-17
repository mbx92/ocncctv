import { useDb } from '../../db/index.js'
import { loadTemplates } from '../../utils/systemProjects.js'

export default defineEventHandler(async () => loadTemplates(useDb()))
