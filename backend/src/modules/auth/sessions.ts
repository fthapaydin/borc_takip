import type { Database, Db, FirmContext } from '../../db.ts';
import { one } from '../../db.ts';
import { ApiError } from '../../errors.ts';
import type { ClientInfo } from '../../lib/http.ts';
import { newToken, tokenHash } from '../../lib/secrets.ts';

const ACCESS = `now() + interval '15 minutes'`;
const REFRESH = `now() + interval '60 days'`;

export interface Tokens {
  accessToken: string;
  refreshToken: string;
}
export interface SessionContext extends FirmContext {
  sessionId: string;
}

export const sessionEnded = (): ApiError => new ApiError(401, 'oturum_bitti', 'Oturumunuz sona erdi. Lütfen tekrar giriş yapın.');

const newTokens = (): Tokens => ({ accessToken: newToken(), refreshToken: newToken() });

export async function openSession(db: Db, userId: string, firmId: string, client: ClientInfo): Promise<Tokens> {
  const t = newTokens();
  await db.query(
    `insert into sessions (user_id, firm_id, access_hash, access_expires_at, refresh_hash, device_name, ip, expires_at)
     values ($1, $2, $3, ${ACCESS}, $4, $5, $6, ${REFRESH})`,
    [userId, firmId, tokenHash(t.accessToken), tokenHash(t.refreshToken), client.device, client.ip],
  );
  return t;
}

/** Her istekte oturumun hâlâ açık olduğu veritabanından okunur; kapatılan oturum o an biter (OTR-5). */
export async function readSession(database: Database, accessToken: string): Promise<SessionContext> {
  const row = await database.auth((db) =>
    one<{ id: string; user_id: string; firm_id: string }>(
      db,
      `with live as (
         select id, user_id, firm_id, confirmed, last_used_at from sessions
         where access_hash = $1 and revoked_at is null and access_expires_at > now()
       ), touch as (
         update sessions s set confirmed = true, last_used_at = now() from live
         where s.id = live.id and (not live.confirmed or live.last_used_at < now() - interval '1 minute')
       )
       select id, user_id, firm_id from live`,
      [tokenHash(accessToken)],
    ),
  );
  if (!row) throw sessionEnded();
  return { sessionId: row.id, userId: row.user_id, firmId: row.firm_id };
}

export async function refreshSession(database: Database, refreshToken: string, client: ClientInfo): Promise<Tokens> {
  const hash = tokenHash(refreshToken);
  const tokens = await database.auth(async (db) => {
    const s = await one<{ id: string; refresh_hash: string; confirmed: boolean }>(
      db,
      `select id, refresh_hash, confirmed from sessions
       where (refresh_hash = $1 or previous_refresh_hash = $1) and revoked_at is null and expires_at > now() for update`,
      [hash],
    );
    if (!s) return null;
    // Yenisi kullanılmışken eskisi geldi: anahtarın bir kopyası başkasında (OTR-4)
    if (s.refresh_hash !== hash && s.confirmed) {
      await db.query(`update sessions set revoked_at = now(), revoke_reason = 'reuse' where id = $1`, [s.id]);
      return null;
    }
    const t = newTokens();
    await db.query(
      `update sessions set access_hash = $2, access_expires_at = ${ACCESS}, refresh_hash = $3, previous_refresh_hash = $4,
         confirmed = false, last_used_at = now(), expires_at = ${REFRESH}, ip = $5 where id = $1`,
      [s.id, tokenHash(t.accessToken), tokenHash(t.refreshToken), hash, client.ip],
    );
    return t;
  });
  if (!tokens) throw sessionEnded();
  return tokens;
}

export async function closeByRefreshToken(database: Database, refreshToken: string): Promise<void> {
  await database.auth((db) =>
    db.query(
      `update sessions set revoked_at = now(), revoke_reason = 'logout'
       where (refresh_hash = $1 or previous_refresh_hash = $1) and revoked_at is null`,
      [tokenHash(refreshToken)],
    ),
  );
}

export async function closeAll(db: Db, userId: string, reason: string, exceptSessionId: string | null = null): Promise<number> {
  const r = await db.query(
    `update sessions set revoked_at = now(), revoke_reason = $2
     where user_id = $1 and revoked_at is null and id is distinct from $3::uuid`,
    [userId, reason, exceptSessionId],
  );
  return r.rowCount ?? 0;
}
