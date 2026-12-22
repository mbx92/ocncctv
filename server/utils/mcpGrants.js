import { and, desc, eq, gt, isNotNull, isNull, lt, or } from 'drizzle-orm'
import { OAuthError, OAuthErrorCode } from '@modelcontextprotocol/server'
import { useDb, schema } from '../db/index.js'
import { grantScopes, hashSecret, newSecret, pkceMatches } from './mcpOAuth.js'

const CODE_TTL_MS = 5 * 60 * 1000
const ACCESS_TTL_MS = 60 * 60 * 1000
const REFRESH_TTL_MS = 60 * 24 * 60 * 60 * 1000 // 60 hari sejak terakhir dipakai
// Permintaan refresh kembar (jaringan putus lalu diulang) tidak dianggap kebocoran.
const REFRESH_REPLAY_GRACE_MS = 60 * 1000
const LAST_USED_STEP_MS = 5 * 60 * 1000

const t = schema.mcpGrants
const fromNow = (ms) => new Date(Date.now() + ms)
const invalidGrant = () => Object.assign(new Error('invalid_grant'), { oauth: 'invalid_grant' })

export const roleCanConnect = (role) => role === 'admin' || role === 'staff'

export async function createGrantCode({ userId, client, clientId, redirectUri, codeChallenge, canWrite }) {
  const db = useDb()
  // Sapu izin yang tak pernah selesai atau sudah mati.
  await db.delete(t).where(
    or(and(isNull(t.refreshHash), lt(t.codeExpiresAt, new Date())), lt(t.refreshExpiresAt, new Date()))
  )
  const code = newSecret()
  await db.insert(t).values({
    userId,
    clientName: client.name,
    clientHash: hashSecret(clientId),
    canWrite,
    codeHash: hashSecret(code),
    codeChallenge,
    redirectUri,
    codeExpiresAt: fromNow(CODE_TTL_MS)
  })
  return code
}

async function issueTokens(db, grant, where, extra = {}) {
  const access = newSecret()
  const refresh = newSecret()
  const [row] = await db
    .update(t)
    .set({
      accessHash: hashSecret(access),
      accessExpiresAt: fromNow(ACCESS_TTL_MS),
      refreshHash: hashSecret(refresh),
      refreshExpiresAt: fromNow(REFRESH_TTL_MS),
      refreshedAt: new Date(),
      ...extra
    })
    .where(where)
    .returning({ id: t.id })
  if (!row) throw invalidGrant()
  return {
    access_token: access,
    token_type: 'Bearer',
    expires_in: ACCESS_TTL_MS / 1000,
    refresh_token: refresh,
    scope: grantScopes(grant.canWrite).join(' ')
  }
}

export async function exchangeCode({ code, clientId, redirectUri, verifier }) {
  const db = useDb()
  const codeHash = hashSecret(code)
  const [grant] = await db.select().from(t).where(and(eq(t.codeHash, codeHash), gt(t.codeExpiresAt, new Date())))
  if (!grant) throw invalidGrant()
  const valid =
    grant.clientHash === hashSecret(clientId) &&
    grant.redirectUri === redirectUri &&
    pkceMatches(verifier, grant.codeChallenge)
  if (!valid) {
    await db.delete(t).where(eq(t.id, grant.id))
    throw invalidGrant()
  }
  // Syarat codeHash di UPDATE membuat kode hanya bisa ditukar sekali walau dikirim bersamaan.
  return issueTokens(db, grant, and(eq(t.id, grant.id), eq(t.codeHash, codeHash)), {
    codeHash: null,
    codeChallenge: null,
    redirectUri: null,
    codeExpiresAt: null
  })
}

export async function refreshGrant({ refreshToken, clientId }) {
  const db = useDb()
  const hash = hashSecret(refreshToken)
  const [grant] = await db
    .select()
    .from(t)
    .where(and(eq(t.refreshHash, hash), eq(t.clientHash, hashSecret(clientId)), gt(t.refreshExpiresAt, new Date())))
  if (!grant) {
    await db
      .delete(t)
      .where(and(eq(t.previousRefreshHash, hash), lt(t.refreshedAt, fromNow(-REFRESH_REPLAY_GRACE_MS))))
    throw invalidGrant()
  }
  return issueTokens(db, grant, and(eq(t.id, grant.id), eq(t.refreshHash, hash)), { previousRefreshHash: hash })
}

// Role dibaca dari database tiap permintaan: ubah role / hapus user langsung berlaku.
export async function verifyAccessToken(token) {
  const db = useDb()
  const [row] = await db
    .select({
      id: t.id,
      clientName: t.clientName,
      canWrite: t.canWrite,
      accessExpiresAt: t.accessExpiresAt,
      lastUsedAt: t.lastUsedAt,
      userId: schema.users.id,
      username: schema.users.username,
      role: schema.users.role
    })
    .from(t)
    .innerJoin(schema.users, eq(schema.users.id, t.userId))
    .where(and(eq(t.accessHash, hashSecret(token)), gt(t.accessExpiresAt, new Date())))
  if (!row || !roleCanConnect(row.role)) {
    throw new OAuthError(OAuthErrorCode.InvalidToken, 'Token tidak berlaku. Sambungkan ulang OCN.')
  }
  if (!row.lastUsedAt || Date.now() - row.lastUsedAt.getTime() > LAST_USED_STEP_MS) {
    await db.update(t).set({ lastUsedAt: new Date() }).where(eq(t.id, row.id))
  }
  return {
    token,
    clientId: row.clientName,
    scopes: grantScopes(row.canWrite),
    expiresAt: Math.floor(row.accessExpiresAt.getTime() / 1000),
    extra: { user: { id: row.userId, username: row.username, role: row.role } }
  }
}

// Admin melihat semua sambungan, staff hanya miliknya.
export async function listGrants(auth) {
  return useDb()
    .select({
      id: t.id,
      username: schema.users.username,
      clientName: t.clientName,
      canWrite: t.canWrite,
      createdAt: t.createdAt,
      lastUsedAt: t.lastUsedAt
    })
    .from(t)
    .innerJoin(schema.users, eq(schema.users.id, t.userId))
    .where(
      and(isNotNull(t.refreshHash), gt(t.refreshExpiresAt, new Date()), auth.role === 'admin' ? undefined : eq(t.userId, auth.id))
    )
    .orderBy(desc(t.createdAt))
}

export async function revokeGrant(auth, id) {
  const [row] = await useDb()
    .delete(t)
    .where(and(eq(t.id, id), auth.role === 'admin' ? undefined : eq(t.userId, auth.id)))
    .returning({ id: t.id, clientName: t.clientName })
  return row || null
}
