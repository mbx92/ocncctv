import { and, asc, desc, eq, gte, inArray } from 'drizzle-orm'
import { useDb, schema } from '../db/index.js'
import { getSettings } from './settings.js'
import { localDateStr } from './dates.js'
import { coolifyFromSettings } from './coolify.js'
import { checkNotice, hostOf, siteToken } from './traefikServers.js'
import { getSubscriptionOr404 } from './subscriptionBilling.js'
import { serviceState, BLOCK_MODES, TEMP_ACTIVE_DAYS } from '../../utils/serviceBlock.js'
import { GRACE_PATH } from '../../utils/traefikRoutes.js'
import { addDays } from '../../utils/subscriptions.js'

// Pelaksana blokir otomatis langganan lewat Coolify. Aturannya di utils/serviceBlock.js.

export function blockConfig(sub, settings) {
  return {
    enabled: sub.blockEnabled,
    warnDays: sub.blockWarnDays ?? settings.coolifyWarnDays,
    suspendDays: sub.blockSuspendDays ?? settings.coolifySuspendDays,
    mode: BLOCK_MODES[sub.blockMode] ? sub.blockMode : settings.coolifyMode,
    exemptUntil: sub.blockExemptUntil,
    graceNotice: sub.graceNotice
  }
}

// Map subscriptionId → { ...serviceState, apps, config }.
export async function loadServiceStates(db, subs, today = localDateStr()) {
  const map = new Map()
  if (!subs.length) return map
  const ids = subs.map((s) => s.id)
  const settings = await getSettings()
  const [apps, invoices] = await Promise.all([
    db.select().from(schema.subscriptionApps).where(inArray(schema.subscriptionApps.subscriptionId, ids)).orderBy(asc(schema.subscriptionApps.id)),
    db.selectDistinct({
      subscriptionId: schema.subscriptionInvoiceLines.subscriptionId,
      id: schema.subscriptionInvoices.id,
      number: schema.subscriptionInvoices.number,
      dueDate: schema.subscriptionInvoices.dueDate,
      issueDate: schema.subscriptionInvoices.issueDate,
      total: schema.subscriptionInvoices.total
    }).from(schema.subscriptionInvoiceLines)
      .innerJoin(schema.subscriptionInvoices, eq(schema.subscriptionInvoices.id, schema.subscriptionInvoiceLines.invoiceId))
      .where(and(inArray(schema.subscriptionInvoiceLines.subscriptionId, ids), eq(schema.subscriptionInvoices.status, 'unpaid')))
  ])
  for (const sub of subs) {
    const mine = apps.filter((a) => a.subscriptionId === sub.id)
    const config = blockConfig(sub, settings)
    map.set(sub.id, {
      ...serviceState({
        today,
        invoices: invoices.filter((i) => i.subscriptionId === sub.id),
        apps: mine,
        subStatus: sub.status,
        ...config,
        autoResume: settings.coolifyAutoResume,
        warnedInvoiceId: sub.warnedInvoiceId,
        warnedOn: sub.warnedOn,
        suspendedBy: sub.suspendedBy
      }),
      suspendedOn: sub.suspendedAt ? localDateStr(sub.suspendedAt) : null,
      suspendedBy: sub.suspendedBy,
      apps: mine,
      config
    })
  }
  return map
}

// Pengunjung melihat halaman masa tenggang hanya bila tanggal jedanya memang akan dijalankan.
export const inGrace = (state, settings) => state.config.graceNotice && state.key === 'warning' && !!state.suspendOn && !settings.coolifyDryRun

// Aplikasi di satu server yang sedang masa tenggang, untuk aturan Traefik.
export async function graceEntries(db, serverId, settings, secret) {
  if (settings.coolifyDryRun) return []
  const rows = await db.select({ app: schema.subscriptionApps, sub: schema.subscriptions }).from(schema.subscriptionApps)
    .innerJoin(schema.subscriptions, eq(schema.subscriptions.id, schema.subscriptionApps.subscriptionId))
    .where(and(eq(schema.subscriptionApps.serverId, serverId), eq(schema.subscriptions.graceNotice, true)))
  if (!rows.length) return []
  const today = localDateStr()
  const states = await loadServiceStates(db, [...new Map(rows.map((r) => [r.sub.id, r.sub])).values()], today)
  return rows.filter((r) => inGrace(states.get(r.sub.id), settings))
    .map(({ app }) => ({ key: `g${app.id}`, domains: app.domains, path: `${GRACE_PATH}/${siteToken(app.id, secret)}`, graceDay: today }))
}

// Satu tindakan pada satu waktu: jadwal, pembayaran, dan tombol manual tidak boleh bertabrakan.
let queue = Promise.resolve()
export function serviceLock(fn) {
  const run = queue.then(fn, fn)
  queue = run.catch(() => {})
  return run
}

export async function addServiceLog(db, subscriptionId, action, detail, actor = 'Sistem') {
  await db.insert(schema.subscriptionServiceLogs).values({ subscriptionId, action, detail, actor, createdAt: new Date() })
}

// Galat & simulasi berulang tiap 30 menit; cukup dicatat sekali sehari.
async function addDailyLog(db, subscriptionId, action, detail, today) {
  const [dup] = await db.select({ id: schema.subscriptionServiceLogs.id }).from(schema.subscriptionServiceLogs).where(and(
    eq(schema.subscriptionServiceLogs.subscriptionId, subscriptionId),
    eq(schema.subscriptionServiceLogs.action, action),
    eq(schema.subscriptionServiceLogs.actor, 'Sistem'),
    gte(schema.subscriptionServiceLogs.createdAt, new Date(`${today}T00:00:00`))
  )).limit(1)
  if (!dup) await addServiceLog(db, subscriptionId, action, detail)
}

async function systemAudit(db, sub, summary) {
  await db.insert(schema.auditLogs).values({ userId: null, username: 'Sistem', action: 'update', entity: 'subscription', entityId: sub.id, summary })
}

const secret = () => useRuntimeConfig().sessionSecret

// Klien API dibuat saat dibutuhkan saja: cara Traefik tetap bisa membuka blokir walau Coolify mati.
function lazyClient(settings) {
  let client = null
  return () => (client ||= coolifyFromSettings(settings, secret()))
}

// Cara Traefik: cukup ubah status di database, server mengambil daftarnya sendiri.
async function prepareRoute(db, getClient, app, settings) {
  if (!settings.coolifyPublicUrl) throw new Error('alamat publik OCN belum diisi di Pengaturan')
  const [server] = app.serverId ? await db.select().from(schema.coolifyServers).where(eq(schema.coolifyServers.id, app.serverId)) : []
  if (!server) throw new Error('servernya belum dipasang di Pengaturan → Integrasi')
  if (!server.lastFetchAt) throw new Error(`Traefik di ${server.name} belum tersambung ke OCN`)
  // Domain bisa berubah sejak dihubungkan; kalau Coolify tidak menjawab, pakai yang tersimpan.
  const fresh = await getClient().getApplication(app.uuid).catch(() => null)
  const domains = fresh?.domains?.length ? fresh.domains : app.domains || []
  if (!domains.length) throw new Error('tidak punya domain')
  if (domains.some((d) => hostOf(d) === hostOf(settings.coolifyPublicUrl))) throw new Error('domainnya sama dengan domain OCN')
  return { domains, domain: domains[0].replace(/^https?:\/\//, '') }
}

// Tangguhkan aplikasi yang masih berjalan. Status disimpan per aplikasi, jadi kalau sebagian
// gagal, percobaan berikutnya hanya mengulang yang gagal. Mengembalikan daftar galat.
async function applySuspend(db, settings, sub, state, by) {
  const errors = []
  const getClient = lazyClient(settings)
  const mode = state.config.mode
  let done = 0
  for (const app of state.apps.filter((a) => !a.suspendedMode)) {
    try {
      let patch = {}
      if (mode === 'traefik') patch = { ...(await prepareRoute(db, getClient, app, settings)), routeChangedAt: new Date(), routeAppliedAt: null }
      else await getClient().suspend(app.uuid, mode)
      await db.update(schema.subscriptionApps).set({ ...patch, suspendedMode: mode }).where(eq(schema.subscriptionApps.id, app.id))
      done += 1
    } catch (e) {
      errors.push(`${app.name}: ${e.message}`)
    }
  }
  if (done) await db.update(schema.subscriptions).set({ suspendedAt: sub.suspendedAt || new Date(), suspendedBy: by }).where(eq(schema.subscriptions.id, sub.id))
  return { done, errors }
}

async function applyResume(db, settings, sub, state) {
  const errors = []
  const getClient = lazyClient(settings)
  let done = 0
  for (const app of state.apps.filter((a) => a.suspendedMode)) {
    try {
      const patch = app.suspendedMode === 'traefik' ? { routeChangedAt: new Date(), routeAppliedAt: null } : {}
      if (app.suspendedMode !== 'traefik') await getClient().resume(app.uuid, app.suspendedMode)
      await db.update(schema.subscriptionApps).set({ ...patch, suspendedMode: null }).where(eq(schema.subscriptionApps.id, app.id))
      done += 1
    } catch (e) {
      errors.push(`${app.name}: ${e.message}`)
    }
  }
  if (!errors.length) await db.update(schema.subscriptions).set({ suspendedAt: null, suspendedBy: null }).where(eq(schema.subscriptions.id, sub.id))
  return { done, errors }
}

async function checkOne(db, id, { today = localDateStr() } = {}) {
  const sub = await getSubscriptionOr404(db, id)
  const settings = await getSettings()
  const state = (await loadServiceStates(db, [sub], today)).get(id)
  if (!state.action) return null
  const inv = state.invoice
  if (state.action === 'warn') {
    await db.update(schema.subscriptions).set({ warnedInvoiceId: inv.id, warnedOn: today }).where(eq(schema.subscriptions.id, id))
    await addServiceLog(db, id, 'warn', `${inv.number} telat ${state.lateDays} hari — hubungi klien sebelum ditangguhkan`)
    return 'warn'
  }
  if (state.action === 'suspend' && settings.coolifyDryRun) {
    await addDailyLog(db, id, 'simulate', `${inv.number} telat ${state.lateDays} hari — ${state.apps.length} aplikasi akan ditangguhkan bila mode uji dimatikan`, today)
    return 'simulate'
  }
  let result
  try {
    result = state.action === 'suspend' ? await applySuspend(db, settings, sub, state, 'auto') : await applyResume(db, settings, sub, state)
  } catch (e) {
    result = { done: 0, errors: [e.message] }
  }
  if (result.done) {
    const detail = state.action === 'suspend' ? `${result.done} aplikasi · ${inv.number} telat ${state.lateDays} hari` : `${result.done} aplikasi · tidak ada lagi tagihan lewat tenggat`
    await addServiceLog(db, id, state.action, detail)
    await systemAudit(db, sub, `Layanan "${sub.name}" ${state.action === 'suspend' ? 'ditangguhkan' : 'diaktifkan lagi'} otomatis · ${detail}`)
  }
  if (result.errors.length) {
    await addDailyLog(db, id, 'error', `Gagal ${state.action === 'suspend' ? 'menangguhkan' : 'mengaktifkan'} ${result.errors.join('; ')}`.slice(0, 500), today)
    return 'error'
  }
  return state.action
}

// Cek semua langganan yang punya aplikasi terhubung (atau id tertentu).
export async function runServiceChecks({ subscriptionIds = null } = {}) {
  const db = useDb()
  const rows = await db.selectDistinct({ id: schema.subscriptionApps.subscriptionId }).from(schema.subscriptionApps)
    .where(subscriptionIds ? inArray(schema.subscriptionApps.subscriptionId, subscriptionIds) : undefined)
  const summary = { checked: rows.length, warn: 0, suspend: 0, resume: 0, simulate: 0, error: 0 }
  for (const { id } of rows) {
    try {
      const r = await serviceLock(() => checkOne(db, id))
      if (r) summary[r] += 1
    } catch (e) {
      summary.error += 1
      console.error(`[OCN] Cek layanan langganan #${id} gagal:`, e.statusMessage || e.message || e)
    }
  }
  return summary
}

export async function runServiceChecksQuietly(reason) {
  try {
    const s = await runServiceChecks()
    if (s.warn || s.suspend || s.resume || s.simulate || s.error) {
      console.log(`[OCN] Blokir langganan (${reason}): peringatan ${s.warn}, tangguhkan ${s.suspend}, aktif lagi ${s.resume}, simulasi ${s.simulate}, gagal ${s.error}`)
    }
  } catch (e) {
    console.error(`[OCN] Blokir langganan gagal (${reason}):`, e.statusMessage || e.message || e)
  }
}

// Setelah invoice lunas/dibatalkan: buka lagi yang ditangguhkan otomatis. Tidak menahan respons.
export function recheckInvoiceServices(invoiceId) {
  ;(async () => {
    const db = useDb()
    const rows = await db.selectDistinct({ id: schema.subscriptions.id })
      .from(schema.subscriptionInvoiceLines)
      .innerJoin(schema.subscriptions, eq(schema.subscriptions.id, schema.subscriptionInvoiceLines.subscriptionId))
      .where(and(eq(schema.subscriptionInvoiceLines.invoiceId, invoiceId), eq(schema.subscriptions.suspendedBy, 'auto')))
    if (rows.length) await runServiceChecks({ subscriptionIds: rows.map((r) => r.id) })
  })().catch((e) => console.error('[OCN] Aktifkan layanan setelah lunas gagal:', e.message || e))
}

function throwIfFailed({ done, errors }) {
  if (errors.length) throw createError({ statusCode: 502, statusMessage: 'Coolify gagal', data: { message: `${done ? `${done} aplikasi berhasil. ` : ''}${errors.join('; ')}` } })
}

export function suspendManually(id, actor) {
  return serviceLock(async () => {
    const db = useDb()
    const sub = await getSubscriptionOr404(db, id)
    const state = (await loadServiceStates(db, [sub])).get(id)
    if (!state.apps.some((a) => !a.suspendedMode)) throw createError({ statusCode: 409, statusMessage: 'Tidak ada aplikasi berjalan yang bisa ditangguhkan' })
    const r = await applySuspend(db, await getSettings(), sub, state, 'manual')
    if (r.done) await addServiceLog(db, id, 'suspend', `${r.done} aplikasi · manual`, actor)
    if (r.errors.length) await addServiceLog(db, id, 'error', `Gagal menangguhkan ${r.errors.join('; ')}`.slice(0, 500), actor)
    throwIfFailed(r)
    return { sub, count: r.done }
  })
}

// Bila masih ada tagihan lewat tenggat, beri jeda beberapa hari supaya jadwal tidak langsung memblokir lagi.
export function resumeManually(id, actor) {
  return serviceLock(async () => {
    const db = useDb()
    const sub = await getSubscriptionOr404(db, id)
    const today = localDateStr()
    const state = (await loadServiceStates(db, [sub], today)).get(id)
    if (!state.apps.some((a) => a.suspendedMode)) throw createError({ statusCode: 409, statusMessage: 'Layanan sudah aktif' })
    const until = state.lateDays >= state.config.warnDays ? addDays(today, TEMP_ACTIVE_DAYS) : null
    const r = await applyResume(db, await getSettings(), sub, state)
    if (r.done && until && (!sub.blockExemptUntil || sub.blockExemptUntil < until)) {
      await db.update(schema.subscriptions).set({ blockExemptUntil: until }).where(eq(schema.subscriptions.id, id))
    }
    if (r.done) await addServiceLog(db, id, 'resume', `${r.done} aplikasi · manual${until ? ` · tidak diblokir sampai ${until.split('-').reverse().join('/')}` : ''}`, actor)
    if (r.errors.length) await addServiceLog(db, id, 'error', `Gagal mengaktifkan ${r.errors.join('; ')}`.slice(0, 500), actor)
    throwIfFailed(r)
    return { sub, count: r.done, until }
  })
}

export function clientOrThrow(settings) {
  try {
    return coolifyFromSettings(settings, secret())
  } catch (e) {
    throw createError({ statusCode: 400, statusMessage: 'Coolify belum siap', data: { message: e.message } })
  }
}

export async function listServiceLogs(db, id, limit = 20) {
  return db.select().from(schema.subscriptionServiceLogs).where(eq(schema.subscriptionServiceLogs.subscriptionId, id))
    .orderBy(desc(schema.subscriptionServiceLogs.id)).limit(limit)
}

export async function actorName(event) {
  const [u] = await useDb().select({ username: schema.users.username }).from(schema.users).where(eq(schema.users.id, event.context.auth.id))
  return u?.username || 'admin'
}

// Status langsung untuk halaman detail: kondisi di Coolify, atau hasil membuka domainnya bila dibelokkan.
export async function liveAppStatus(app, settings) {
  try {
    if (app.suspendedMode === 'traefik') return { ...app, notice: await checkNotice(app.domains?.[0], settings.coolifyPublicUrl) }
    return { ...app, live: (await coolifyFromSettings(settings, secret()).getApplication(app.uuid)).status }
  } catch (e) {
    return { ...app, liveError: e.message }
  }
}
