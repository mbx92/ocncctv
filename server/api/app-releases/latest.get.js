import {
  hasMandatoryAfter,
  latestRelease,
  presentRelease,
  requireTabletApp
} from '../../utils/appReleases.js'

// GET /api/app-releases/latest?current=<versionCode>
// Hanya dari aplikasi tablet yang sudah login (cookie sesi + header x-ocn-app).
export default defineEventHandler(async (event) => {
  const platform = requireTabletApp(event)
  const current = Number(getQuery(event).current) || 0
  const latest = presentRelease(await latestRelease(platform))
  setResponseHeader(event, 'Cache-Control', 'no-store')
  if (!latest) return { latest: null, updateAvailable: false, mandatory: false }
  const updateAvailable = current > 0 && latest.versionCode > current
  const mandatory = updateAvailable && (latest.mandatory || (await hasMandatoryAfter(platform, current)))
  return { latest, updateAvailable, mandatory }
})
