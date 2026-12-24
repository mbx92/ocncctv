import bcrypt from 'bcryptjs'
import { and, asc, desc, eq, inArray, isNotNull, isNull, like, lt, sql } from 'drizzle-orm'
import { useDb, schema } from '../db/index.js'
import { ACCESS_KINDS, MAX_CODE_ATTEMPTS, UNLOCK_REASONS, cleanSignature, handoverState, handoverStatements, isWeakPassword, maskPhone } from '../../utils/deviceAccess.js'
import { logAudit } from './audit.js'
import { localDateStr } from './dates.js'
import { codeHash, handoverPrefix, newLink, nextHandoverNumber, openGrant, signGrant, tokenHash } from './handoverRules.js'
import { checkLoginRateLimit, clearLoginAttempts, recordLoginFailure } from './rateLimit.js'
import { openSecret, sealSecret } from './secretBox.js'
import { timingSafeEquals } from './session.js'
import { getSettings } from './settings.js'

const A = schema.projectAccesses
const H = schema.projectHandovers
const P = schema.projectAccessPasswords
const L = schema.projectAccessLogs

const UNLOCK_COOKIE = 'ocn_akses'
const UNLOCK_SECONDS = 10 * 60
const CUSTOMER_COOKIE = 'ocn_serah'
const CUSTOMER_SECONDS = 30 * 60
const NO_COPY_MS = 24 * 60 * 60 * 1000
// Kunci advisory supaya dua serah terima tidak mengambil nomor yang sama.
const NUMBER_LOCK = 81_2612

const secret = () => useRuntimeConfig().sessionSecret
const fail = (statusCode, statusMessage) => createError({ statusCode, statusMessage })
const text = (v, max) => String(v ?? '').replace(/\s+/g, ' ').trim().slice(0, max) || null
const secureCookie = (event) => getHeader(event, 'x-forwarded-proto') === 'https' || process.env.NODE_ENV === 'production'

/** Jawaban yang bisa memuat password tidak boleh disimpan browser atau perantara. */
export const noStore = (event) => setResponseHeader(event, 'Cache-Control', 'no-store, private')

async function actorName(event) {
  const [row] = await useDb().select({ username: schema.users.username }).from(schema.users).where(eq(schema.users.id, event.context.auth.id))
  return row?.username || `user#${event.context.auth.id}`
}

const log = (db, productId, summary, actor, accessId = null) => db.insert(L).values({ productId, accessId, summary, actor })

// ---------- Membuka password ----------

/** Password akun sendiri diminta lagi, supaya layar yang tertinggal terbuka tidak membocorkan perangkat pelanggan. */
export async function unlockAccess(event, body) {
  const productId = Number(body?.productId) || 0
  const reason = UNLOCK_REASONS.includes(body?.reason) ? body.reason : null
  if (!reason) throw fail(400, 'Pilih alasan membuka password')
  const db = useDb()
  const [user] = await db.select().from(schema.users).where(eq(schema.users.id, event.context.auth.id))
  const [project] = await db.select({ id: schema.products.id }).from(schema.products).where(eq(schema.products.id, productId))
  if (!user || !project) throw fail(404, 'Proyek tidak ditemukan')

  const ip = getRequestIP(event, { xForwardedFor: true }) || 'unknown'
  const key = `akses:${user.username}`
  const limit = checkLoginRateLimit(ip, key)
  if (limit.blocked) throw fail(429, `Terlalu banyak percobaan. Coba lagi dalam ${Math.ceil(limit.retryAfterSec / 60)} menit.`)
  if (!(await bcrypt.compare(String(body?.password || ''), user.passwordHash))) {
    recordLoginFailure(ip, key)
    await log(db, productId, 'Gagal membuka password, password akun salah', user.username)
    throw fail(400, 'Password akun salah')
  }
  clearLoginAttempts(ip, key)
  await log(db, productId, `Password dibuka 10 menit, alasan ${reason.toLowerCase()}`, user.username)
  setCookie(event, UNLOCK_COOKIE, signGrant('buka', [user.id, productId], UNLOCK_SECONDS, secret()), {
    httpOnly: true, sameSite: 'strict', path: '/api', maxAge: UNLOCK_SECONDS, secure: secureCookie(event)
  })
  return { until: Date.now() + UNLOCK_SECONDS * 1000 }
}

export const lockAccess = (event) => deleteCookie(event, UNLOCK_COOKIE, { path: '/api' })

export function unlockedUntil(event, productId) {
  const grant = openGrant('buka', getCookie(event, UNLOCK_COOKIE), secret())
  return grant && grant.parts[0] === event.context.auth.id && grant.parts[1] === productId ? grant.expiresAt : null
}

function requireUnlocked(event, productId) {
  if (!unlockedUntil(event, productId)) throw fail(423, 'Buka password dulu dengan password akun Anda')
}

// ---------- Data akses ----------

const presentAccess = ({ passwordEnc, ...a }) => ({ ...a, hasPassword: !!passwordEnc })
const presentHandover = (h) => h && {
  id: h.id, number: h.number, recipientName: h.recipientName, recipientRole: h.recipientRole, phone: h.recipientPhone, phoneMasked: maskPhone(h.recipientPhone),
  itemCount: h.items.length, keepCopy: h.keepCopy, sentAt: h.sentAt, linkExpiresAt: h.linkExpiresAt, resendCount: h.resendCount,
  signerName: h.signerName, signedVia: h.signedVia, signedAt: h.signedAt, hasLink: !!h.tokenHash,
  canResend: h.keepCopy || !h.signedAt || !!h.revealEnc
}

async function findAccess(id) {
  const [row] = await useDb().select().from(A).where(eq(A.id, Number(id) || 0))
  if (!row) throw fail(404, 'Akses tidak ditemukan')
  return row
}

async function findProject(id, db = useDb()) {
  const [row] = await db
    .select({ id: schema.products.id, name: schema.products.name, customerName: schema.products.customerName, status: schema.products.status, completedAt: schema.products.completedAt })
    .from(schema.products)
    .where(eq(schema.products.id, Number(id) || 0))
  if (!row) throw fail(404, 'Proyek tidak ditemukan')
  return row
}

/** Password sementara (OCN tidak menyimpan salinan) dibuang begitu masa tampilnya habis. */
export async function purgeExpiredReveals(db = useDb()) {
  await db.update(H).set({ revealEnc: null }).where(and(isNotNull(H.revealEnc), lt(H.revealUntil, new Date())))
}

export async function listAccessProjects() {
  const db = useDb()
  await purgeExpiredReveals(db)
  const accesses = await db.select().from(A).orderBy(asc(A.id))
  const handovers = await db.select().from(H)
  const ids = [...new Set(accesses.map((a) => a.productId))]
  if (!ids.length) return []
  const projects = await db.select().from(schema.products).where(inArray(schema.products.id, ids))
  const customers = await db
    .select({ productId: schema.customOrders.projectId, name: schema.customOrders.customerName })
    .from(schema.customOrders)
    .where(inArray(schema.customOrders.projectId, ids))
  const customerOf = new Map(customers.map((c) => [c.productId, c.name]))
  return projects.map((p) => {
    const mine = accesses.filter((a) => a.productId === p.id)
    const state = handoverState(mine, handovers.filter((h) => h.productId === p.id))
    return {
      id: p.id, name: p.name, customerName: p.customerName || customerOf.get(p.id) || '', projectStatus: p.status, completedAt: p.completedAt,
      accessCount: mine.length, weakCount: mine.filter((a) => a.passwordWeak && a.passwordEnc).length,
      search: mine.flatMap((a) => [a.name, a.address, a.serialNumber, a.username, a.location]).filter(Boolean).join(' '),
      status: state.status, reason: state.reason, latest: presentHandover(state.latest), open: presentHandover(state.open)
    }
  })
}

export async function projectAccess(event, productId) {
  const db = useDb()
  const project = await findProject(productId, db)
  await purgeExpiredReveals(db)
  const accesses = await db.select().from(A).where(eq(A.productId, project.id)).orderBy(asc(A.id))
  const handovers = await db.select().from(H).where(eq(H.productId, project.id))
  const logs = await db.select().from(L).where(eq(L.productId, project.id)).orderBy(desc(L.id)).limit(100)
  const oldCounts = accesses.length
    ? await db.select({ accessId: P.accessId, n: sql`count(*)::int` }).from(P).where(inArray(P.accessId, accesses.map((a) => a.id))).groupBy(P.accessId)
    : []
  const old = new Map(oldCounts.map((r) => [r.accessId, r.n]))
  const state = handoverState(accesses, handovers)
  const covered = new Set(state.latest?.items.map((i) => i.accessId) || [])
  const settings = await getSettings()
  return {
    accesses: accesses.map((a) => ({ ...presentAccess(a), oldPasswords: old.get(a.id) || 0, received: covered.has(a.id) })),
    status: state.status, reason: state.reason, latest: presentHandover(state.latest), open: presentHandover(state.open),
    logs, unlockedUntil: unlockedUntil(event, project.id),
    hideSeconds: settings.accessHideSeconds, linkDays: settings.accessLinkDays, statements: settings.accessStatements || ''
  }
}

function readAccess(body, { password = true } = {}) {
  const values = {
    kind: ACCESS_KINDS.includes(body?.kind) ? body.kind : null,
    name: text(body?.name, 120), address: text(body?.address, 200), port: text(body?.port, 20), username: text(body?.username, 120),
    serialNumber: text(body?.serialNumber, 120), location: text(body?.location, 120), notes: text(body?.notes, 500),
    handover: body?.handover !== false
  }
  if (!values.kind) throw fail(400, 'Pilih jenis akses')
  if (!values.name) throw fail(400, 'Isi nama perangkat')
  if (values.port && !/^\d{1,5}([,\s/]+\d{1,5})*$/.test(values.port)) throw fail(400, 'Port hanya berisi angka')
  // Password tidak dirapikan: spasi dan tanda bisa memang bagian dari password.
  const plain = password && typeof body?.password === 'string' ? body.password : ''
  if (plain.length > 200) throw fail(400, 'Password terlalu panjang')
  return { values, plain }
}
const sealed = (plain) => ({ passwordEnc: sealSecret(plain, secret()), passwordWeak: isWeakPassword(plain), passwordClearedAt: null })

export async function createAccess(event, productId) {
  const { values, plain } = readAccess(await readBody(event))
  const project = await findProject(productId)
  const actor = await actorName(event)
  const row = await useDb().transaction(async (tx) => {
    const [created] = await tx.insert(A).values({ productId: project.id, ...values, ...(plain ? sealed(plain) : {}), changedAt: new Date() }).returning()
    await log(tx, project.id, `Akses ${created.name} dicatat`, actor, created.id)
    return created
  })
  await logAudit(event, { action: 'create', entity: 'device_access', entityId: row.id, summary: `Tambah akses "${row.name}" di proyek "${project.name}"` })
  return presentAccess(row)
}

export async function updateAccess(event, id) {
  const before = await findAccess(id)
  const { values, plain } = readAccess(await readBody(event))
  const actor = await actorName(event)
  const newPassword = !!plain && plain !== openSecret(before.passwordEnc, secret())
  const changed = newPassword || ['address', 'port', 'username'].some((k) => (values[k] || null) !== (before[k] || null)) || (values.handover && !before.handover)
  const row = await useDb().transaction(async (tx) => {
    if (newPassword && before.passwordEnc) await tx.insert(P).values({ accessId: before.id, username: before.username, passwordEnc: before.passwordEnc, replacedBy: actor })
    const [updated] = await tx.update(A).set({ ...values, ...(newPassword ? sealed(plain) : {}), ...(changed ? { changedAt: new Date() } : {}) }).where(eq(A.id, before.id)).returning()
    await log(tx, before.productId, newPassword ? `Password ${updated.name} diganti` : `Akses ${updated.name} diubah`, actor, before.id)
    return updated
  })
  await logAudit(event, { action: 'update', entity: 'device_access', entityId: row.id, summary: newPassword ? `Ganti password akses "${row.name}"` : `Ubah akses "${row.name}"` })
  return presentAccess(row)
}

export async function deleteAccess(event, id) {
  const row = await findAccess(id)
  const actor = await actorName(event)
  await useDb().transaction(async (tx) => {
    await tx.delete(A).where(eq(A.id, row.id))
    await log(tx, row.productId, `Akses ${row.name} dihapus`, actor)
  })
  await logAudit(event, { action: 'delete', entity: 'device_access', entityId: row.id, summary: `Hapus akses "${row.name}"` })
}

/** Satu password, atau password lamanya bila `old`. Setiap akses dicatat sekali per 10 menit. */
export async function revealPassword(event, id, { old = false } = {}) {
  const row = await findAccess(id)
  requireUnlocked(event, row.productId)
  const db = useDb()
  const actor = await actorName(event)
  const summary = old ? `Password lama ${row.name} dilihat` : `Password ${row.name} dilihat`
  const [recent] = await db.select({ id: L.id }).from(L)
    .where(and(eq(L.accessId, row.id), eq(L.actor, actor), eq(L.summary, summary), sql`${L.createdAt} > now() - interval '10 minutes'`)).limit(1)
  if (!recent) await log(db, row.productId, summary, actor, row.id)
  if (old) {
    const rows = await db.select().from(P).where(eq(P.accessId, row.id)).orderBy(desc(P.id))
    return rows.map((r) => ({ id: r.id, username: r.username, password: openSecret(r.passwordEnc, secret()), replacedAt: r.replacedAt, replacedBy: r.replacedBy }))
  }
  if (!row.passwordEnc) throw fail(404, row.passwordClearedAt ? 'OCN tidak menyimpan password ini' : 'Password belum diisi')
  const password = openSecret(row.passwordEnc, secret())
  if (password === null) throw fail(409, 'Password tidak bisa dibuka karena kunci server sudah berganti. Isi ulang passwordnya.')
  return { password }
}

// ---------- Serah terima ----------

const snapshot = (a) => ({ accessId: a.id, kind: a.kind, name: a.name, address: a.address, port: a.port, username: a.username, serialNumber: a.serialNumber })

const liveAccesses = (db, handover) =>
  db.select().from(A).where(and(eq(A.productId, handover.productId), inArray(A.id, [0, ...handover.items.map((i) => i.accessId)]), eq(A.handover, true))).orderBy(asc(A.id))

/** Simpan tanda terima; dipakai halaman pelanggan dan tanda tangan di tempat. */
async function signHandover(tx, handover, { signerName, signature, via, actor }) {
  await tx.execute(sql`select pg_advisory_xact_lock(${NUMBER_LOCK})`)
  const accesses = await liveAccesses(tx, handover)
  if (!accesses.length) throw fail(410, 'Akses ini sudah dihapus. Minta tautan baru.')
  const now = new Date()
  const today = localDateStr(now)
  const used = await tx.select({ number: H.number }).from(H).where(like(H.number, `${handoverPrefix(today)}%`))
  const patch = { signedAt: now, signerName, signature, signedVia: via, items: accesses.map(snapshot), number: nextHandoverNumber(used.map((r) => r.number), today) }
  if (!handover.keepCopy) {
    // Pelanggan masih perlu membaca passwordnya, jadi salinan sementara bertahan paling lama 24 jam.
    const plain = Object.fromEntries(accesses.map((a) => [a.id, openSecret(a.passwordEnc, secret())]))
    const until = new Date(Math.min(now.getTime() + NO_COPY_MS, handover.linkExpiresAt ? new Date(handover.linkExpiresAt).getTime() : Infinity))
    Object.assign(patch, { revealEnc: sealSecret(JSON.stringify(plain), secret()), revealUntil: until }, handover.linkExpiresAt ? { linkExpiresAt: until } : {})
  }
  const [row] = await tx.update(H).set(patch).where(and(eq(H.id, handover.id), isNull(H.signedAt))).returning()
  if (!row) throw fail(409, 'Serah terima ini sudah ditandatangani')
  if (!handover.keepCopy) {
    const ids = accesses.map((a) => a.id)
    await tx.update(A).set({ passwordEnc: null, passwordWeak: false, passwordClearedAt: now }).where(inArray(A.id, ids))
    await tx.delete(P).where(inArray(P.accessId, ids))
  }
  await log(tx, handover.productId, `Diterima dan ditandatangani ${signerName}`, actor)
  return row
}

const readSigner = (body) => {
  const signerName = text(body?.signerName, 120)
  const signature = cleanSignature(body?.signature)
  if (!signerName) throw fail(400, 'Isi nama lengkap')
  if (!signature) throw fail(400, 'Tanda tangan belum lengkap')
  if (body?.agreed !== true) throw fail(400, 'Semua pernyataan perlu disetujui')
  return { signerName, signature }
}

export async function createHandover(event, productId) {
  const body = await readBody(event)
  const project = await findProject(productId)
  const onsite = body?.onsite ? readSigner(body.onsite) : null
  // Tautan membuka password bagi pemegangnya, jadi syaratnya sama dengan melihat password.
  if (!onsite) requireUnlocked(event, project.id)
  const recipientName = text(body?.recipientName, 120) || onsite?.signerName
  if (!recipientName) throw fail(400, 'Isi nama penerima')
  const ids = [...new Set((Array.isArray(body?.accessIds) ? body.accessIds : []).map(Number).filter(Number.isInteger))]
  const db = useDb()
  const accesses = ids.length ? await db.select().from(A).where(and(eq(A.productId, project.id), eq(A.handover, true), inArray(A.id, ids))) : []
  if (!accesses.length) throw fail(400, 'Pilih akses yang diserahkan')
  const settings = await getSettings()
  const actor = await actorName(event)
  const keepCopy = body?.keepCopy !== false
  const link = onsite ? null : newLink(secret(), settings.accessLinkDays)
  const row = await db.transaction(async (tx) => {
    // Hanya satu tautan yang belum ditandatangani yang berlaku per proyek.
    await tx.update(H).set({ tokenHash: null, codeHash: null }).where(and(eq(H.productId, project.id), isNull(H.signedAt)))
    const [created] = await tx.insert(H).values({
      productId: project.id, recipientName, recipientRole: text(body?.recipientRole, 120), recipientPhone: text(body?.recipientPhone, 40),
      items: accesses.map(snapshot), statements: handoverStatements(settings.accessStatements, keepCopy), keepCopy, createdBy: actor, ...link?.row
    }).returning()
    if (onsite) return signHandover(tx, created, { ...onsite, via: 'onsite', actor: `di tempat, ${actor}` })
    await log(tx, project.id, `Tautan serah terima dibuat untuk ${recipientName}`, actor)
    return created
  })
  await logAudit(event, { action: 'create', entity: 'device_handover', entityId: row.id, summary: `${onsite ? 'Serah terima akses di tempat' : 'Buat tautan serah terima akses'} proyek "${project.name}" untuk ${recipientName}` })
  return { handover: presentHandover(row), ...(link && { token: link.token, code: link.code }) }
}

export async function findHandover(id) {
  const [row] = await useDb().select().from(H).where(eq(H.id, Number(id) || 0))
  if (!row) throw fail(404, 'Serah terima tidak ditemukan')
  return row
}

export async function renewHandoverLink(event, id) {
  await purgeExpiredReveals()
  const row = await findHandover(id)
  requireUnlocked(event, row.productId)
  if (!row.keepCopy && row.signedAt && !row.revealEnc) throw fail(409, 'OCN tidak menyimpan password ini, jadi tidak bisa dikirim ulang')
  const settings = await getSettings()
  const link = newLink(secret(), settings.accessLinkDays)
  if (row.signedAt && row.revealUntil) link.row.linkExpiresAt = row.revealUntil
  const actor = await actorName(event)
  // Setelah tanda tangan di tempat, tautan pertama belum dihitung sebagai permintaan ulang.
  const again = !!row.signedAt && !!row.sentAt
  const updated = await useDb().transaction(async (tx) => {
    const [saved] = await tx.update(H).set({ ...link.row, ...(again ? { resendCount: sql`${H.resendCount} + 1` } : {}) }).where(eq(H.id, row.id)).returning()
    await log(tx, row.productId, again ? 'Tautan baru dibuat, pelanggan minta ulang' : 'Tautan dan kode baru dibuat', actor)
    return saved
  })
  await logAudit(event, { action: 'update', entity: 'device_handover', entityId: row.id, summary: `Buat ulang tautan akses untuk ${row.recipientName}` })
  return { handover: presentHandover(updated), token: link.token, code: link.code }
}

/** Data bukti serah terima tanpa password. */
export async function handoverDocument(handover) {
  const settings = await getSettings()
  const project = await findProject(handover.productId)
  return {
    number: handover.number, projectName: project.name, customerName: await customerName(project), recipientName: handover.recipientName, recipientRole: handover.recipientRole,
    items: handover.items, statements: handover.statements, signerName: handover.signerName, signature: handover.signature, signedVia: handover.signedVia, signedAt: handover.signedAt,
    businessName: settings.invoiceBusinessName || 'OCN'
  }
}

async function customerName(project) {
  if (project.customerName) return project.customerName
  const [rab] = await useDb().select({ name: schema.customOrders.customerName }).from(schema.customOrders).where(eq(schema.customOrders.projectId, project.id)).limit(1)
  return rab?.name || ''
}

// ---------- Halaman pelanggan ----------

async function findByToken(token) {
  await purgeExpiredReveals()
  const [row] = await useDb().select().from(H).where(eq(H.tokenHash, tokenHash(token)))
  if (!row || !row.linkExpiresAt || new Date(row.linkExpiresAt) <= new Date()) throw fail(404, 'Tautan ini sudah tidak berlaku')
  return row
}
const verified = (event, row) => openGrant('serah', getCookie(event, CUSTOMER_COOKIE), secret())?.parts[0] === row.tokenHash

function requireVerified(event, row) {
  if (!verified(event, row)) throw fail(401, 'Masukkan kode dulu')
}

/** Password yang boleh dibaca pelanggan; hanya setelah tanda tangan. */
async function revealed(row) {
  const live = await useDb().select().from(A).where(inArray(A.id, [0, ...row.items.map((i) => i.accessId)]))
  const byId = new Map(live.map((a) => [a.id, a]))
  const temp = row.revealEnc ? JSON.parse(openSecret(row.revealEnc, secret()) || '{}') : null
  return row.items.map((i) => {
    const a = byId.get(i.accessId)
    // Akses yang diubah atau dihapus setelah diterima perlu diserahkan ulang, jadi tidak ditampilkan di sini.
    const stale = !a || new Date(a.changedAt) > new Date(row.signedAt)
    return { ...i, password: stale ? null : temp ? temp[i.accessId] ?? null : openSecret(a.passwordEnc, secret()), stale }
  })
}

export async function publicHandover(event, token) {
  const row = await findByToken(token)
  const settings = await getSettings()
  const project = await findProject(row.productId)
  const ok = verified(event, row)
  const locked = !ok && row.codeAttempts >= MAX_CODE_ATTEMPTS
  return {
    business: { name: settings.invoiceBusinessName || 'OCN', phone: settings.invoicePhone || null },
    projectName: project.name, customerName: await customerName(project), recipientName: row.recipientName,
    step: locked ? 'locked' : !ok ? 'code' : row.signedAt ? 'done' : 'sign',
    ...(ok && {
      expiresAt: row.linkExpiresAt, signedAt: row.signedAt, statements: row.statements, keepCopy: row.keepCopy,
      items: row.signedAt ? await revealed(row) : (await liveAccesses(useDb(), row)).map(snapshot)
    })
  }
}

export async function verifyHandoverCode(event, token) {
  const row = await findByToken(token)
  const body = await readBody(event)
  const db = useDb()
  // Hitungan dinaikkan sebelum kode dicocokkan, supaya tebakan serentak tidak melewati batas.
  const [counted] = await db.update(H).set({ codeAttempts: sql`${H.codeAttempts} + 1` }).where(and(eq(H.id, row.id), eq(H.tokenHash, row.tokenHash), lt(H.codeAttempts, MAX_CODE_ATTEMPTS))).returning()
  if (!counted) throw createError({ statusCode: 423, statusMessage: 'Tautan ini terkunci' })
  if (!timingSafeEquals(codeHash(body?.code, row.tokenHash, secret()), counted.codeHash)) {
    const left = MAX_CODE_ATTEMPTS - counted.codeAttempts
    if (!left) await log(db, row.productId, 'Tautan terkunci, kode salah 5 kali', 'lewat tautan')
    throw createError({ statusCode: left ? 400 : 423, statusMessage: left ? `Kode salah. Sisa ${left} kali percobaan.` : 'Tautan ini terkunci', data: { left } })
  }
  await db.update(H).set({ codeAttempts: 0 }).where(eq(H.id, row.id))
  await log(db, row.productId, 'Tautan dibuka dengan kode yang cocok', 'lewat tautan')
  setCookie(event, CUSTOMER_COOKIE, signGrant('serah', [row.tokenHash], CUSTOMER_SECONDS, secret()), {
    httpOnly: true, sameSite: 'strict', path: '/', maxAge: CUSTOMER_SECONDS, secure: secureCookie(event)
  })
}

export async function acceptHandover(event, token) {
  const row = await findByToken(token)
  requireVerified(event, row)
  const signer = readSigner(await readBody(event))
  await useDb().transaction((tx) => signHandover(tx, row, { ...signer, via: 'link', actor: 'lewat tautan' }))
}

export async function customerPasswords(event, token) {
  const row = await findByToken(token)
  requireVerified(event, row)
  if (!row.signedAt) throw fail(409, 'Tanda tangani dulu')
  return { ...(await handoverDocument(row)), items: await revealed(row) }
}
