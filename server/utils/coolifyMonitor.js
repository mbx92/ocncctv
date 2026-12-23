import { desc, eq } from 'drizzle-orm'
import { getRequestHost } from 'h3'
import { schema } from '../db/index.js'
import { hostOf, listServers } from './traefikServers.js'
import { loadServiceStates } from './subscriptionService.js'
import { appState, backupState, sortApps, sortDatabases } from '../../utils/coolifyMonitor.js'

// Panggilan tambahan per aplikasi/database dibatasi supaya panel tidak kena batas permintaan.
const MAX_DETAILS = 10

export const APP_UUID = /^[\w-]{1,100}$/

export function uuidParam(event) {
  const uuid = String(getRouterParam(event, 'uuid') || '')
  if (!APP_UUID.test(uuid)) throw createError({ statusCode: 400, statusMessage: 'UUID tidak valid' })
  return uuid
}

// Aplikasi OCN sendiri, supaya tidak bisa dihentikan dari dalam OCN.
export function selfCheck(event, settings) {
  const hosts = new Set([getRequestHost(event, { xForwardedHost: true }).replace(/:\d+$/, ''), hostOf(settings.coolifyPublicUrl)].filter(Boolean).map((h) => h.toLowerCase()))
  const uuid = process.env.COOLIFY_RESOURCE_UUID
  return (app) => (!!uuid && app.uuid === uuid) || (app.domains || []).some((d) => hosts.has((hostOf(d) || '').toLowerCase()))
}

async function linkedApps(db) {
  const rows = await db.select({ app: schema.subscriptionApps, sub: schema.subscriptions }).from(schema.subscriptionApps)
    .innerJoin(schema.subscriptions, eq(schema.subscriptions.id, schema.subscriptionApps.subscriptionId))
  const states = await loadServiceStates(db, [...new Map(rows.map((r) => [r.sub.id, r.sub])).values()])
  return { rows, states }
}

function presentSubscription(sub, state) {
  return {
    id: sub.id,
    name: sub.name,
    customerName: sub.customerName,
    status: sub.status,
    invoice: state?.invoice ? { number: state.invoice.number, dueDate: state.invoice.dueDate, lateDays: Math.max(state.lateDays, 0) } : null
  }
}

function blockSummary(settings, states) {
  const all = [...states.values()]
  return {
    dryRun: settings.coolifyDryRun,
    warnDays: settings.coolifyWarnDays,
    suspendDays: settings.coolifySuspendDays,
    suspended: all.filter((s) => s.key === 'suspended').length,
    warning: all.filter((s) => s.key === 'warning').length
  }
}

// Semua data halaman kecuali pemakaian CPU/RAM/disk, yang lebih lambat dan dimuat terpisah.
export async function loadOverview(db, event, settings, client) {
  const isSelf = selfCheck(event, settings)
  const [{ rows: linked, states }, traefik, ownRows] = await Promise.all([linkedApps(db), listServers(db), db.select().from(schema.coolifyOwnApps)])
  const own = new Set(ownRows.map((r) => r.uuid))
  const linkOf = new Map(linked.map((l) => [l.app.uuid, l]))
  const base = { baseUrl: settings.coolifyBaseUrl, checkedAt: new Date(), block: blockSummary(settings, states) }

  const present = (a, serverUuid) => {
    const link = linkOf.get(a.uuid)
    const self = isSelf(a)
    return {
      uuid: a.uuid, name: a.name, domain: a.domain, url: a.domains?.[0] || null, status: a.status, environmentId: a.environmentId || null, limits: a.limits || null, serverUuid,
      state: appState(a.status, !!link?.app.suspendedMode),
      suspendedMode: link?.app.suspendedMode || null,
      subscription: link ? presentSubscription(link.sub, states.get(link.sub.id)) : null,
      own: self || own.has(a.uuid),
      self,
      lastDeploy: null
    }
  }
  const withTraefik = (s) => {
    const t = traefik.find((x) => x.uuid === s.uuid)
    return { ...s, traefik: t ? { status: t.status, secondsAgo: t.secondsAgo } : null }
  }

  let apps
  try {
    apps = await client.listApplications()
  } catch (e) {
    // Coolify mati: tampilkan yang tercatat di OCN saja.
    const serverUuid = new Map(traefik.map((t) => [t.id, t.uuid]))
    return {
      ...base, connected: false, error: e.message, version: null, databases: null,
      apps: sortApps(linked.map(({ app }) => present({ ...app, status: null }, serverUuid.get(app.serverId) || null))),
      servers: traefik.map((t) => withTraefik({ uuid: t.uuid, name: t.name, reachable: null, apps: t.apps }))
    }
  }

  const warnings = []
  const soft = (label) => (e) => { warnings.push(`${label}: ${e.message}`); return null }
  const [version, databases, servers] = await Promise.all([
    client.version().catch(() => null),
    client.listDatabases().catch(soft('Database')),
    client.listServers().catch(soft('Server'))
  ])
  const resources = await Promise.all((servers || []).map((s) => client.serverResources(s.uuid).catch(soft(`Isi server ${s.name}`))))
  const serverOf = (uuid) => servers?.find((_, i) => resources[i]?.has(uuid))?.uuid || null

  const rows = apps.map((a) => present(a, serverOf(a.uuid)))
  await Promise.all(rows.filter((a) => ['check', 'down'].includes(a.state.key) && !a.own).slice(0, MAX_DETAILS).map(async (a) => {
    a.lastDeploy = (await client.deployments(a.uuid, 1).catch(() => []))[0] || null
  }))

  let lookups = 0
  const dbRows = databases && await Promise.all(databases.map(async (d) => {
    const state = backupState(d.engine, d.backups)
    const active = d.backups.filter((b) => b.enabled)
    let last = active.map((b) => b.latest).filter((r) => r?.status === 'success').sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt)))[0] || null
    const broken = state === 'failed' ? active.find((b) => b.latest?.status === 'failed') : null
    if (broken && lookups < MAX_DETAILS) {
      lookups += 1
      last = await client.lastBackupSuccess(d.uuid, broken.uuid).catch(() => null)
    }
    // Tidak ada tautan langsung di Coolify; environment yang sama dianggap satu sistem.
    const owner = rows.find((a) => a.subscription && a.environmentId && a.environmentId === d.environmentId)
    return {
      uuid: d.uuid, name: d.name, engine: d.engine, environmentId: d.environmentId, serverUuid: serverOf(d.uuid),
      customerName: owner?.subscription.customerName || null,
      backup: { state, lastSuccessAt: last?.createdAt || null, size: last?.size || null }
    }
  }))

  return {
    ...base, connected: true, error: null, version, warnings,
    apps: sortApps(rows),
    databases: dbRows && sortDatabases(dbRows),
    servers: (servers || traefik.map((t) => ({ uuid: t.uuid, name: t.name, reachable: null })))
      .map((s) => withTraefik({ ...s, apps: rows.filter((a) => a.serverUuid === s.uuid).length }))
  }
}

export async function listAppLogs(db, uuid) {
  const [manual, linked] = await Promise.all([
    db.select().from(schema.coolifyAppLogs).where(eq(schema.coolifyAppLogs.uuid, uuid)).orderBy(desc(schema.coolifyAppLogs.id)).limit(10),
    db.select({ log: schema.subscriptionServiceLogs }).from(schema.subscriptionServiceLogs)
      .innerJoin(schema.subscriptionApps, eq(schema.subscriptionApps.subscriptionId, schema.subscriptionServiceLogs.subscriptionId))
      .where(eq(schema.subscriptionApps.uuid, uuid)).orderBy(desc(schema.subscriptionServiceLogs.id)).limit(10)
  ])
  const LABEL = { start: 'Dinyalakan', stop: 'Dihentikan', restart: 'Di-restart' }
  const SERVICE = { warn: 'Peringatan', suspend: 'Ditangguhkan', resume: 'Aktif lagi', simulate: 'Simulasi', error: 'Gagal' }
  return [
    ...manual.map((m) => ({ key: `m${m.id}`, at: m.createdAt, text: `${LABEL[m.action] || m.action} oleh ${m.actor}` })),
    ...linked.map(({ log: l }) => ({ key: `s${l.id}`, at: l.createdAt, text: `${SERVICE[l.action] || l.action} · ${l.detail}` }))
  ].sort((a, b) => b.at - a.at).slice(0, 8)
}
