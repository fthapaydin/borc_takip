import type { Db } from '../../db.ts';
import { one } from '../../db.ts';
import type { ClientInfo } from '../../lib/http.ts';

export type AttemptKind = 'login' | 'register' | 'password_reset' | 'code_request';

/**
 * Denemeyi parola kontrolünden ÖNCE yazar ve sınırı aynı kilit altında sayar; aynı anda yağdırılan
 * denemeler de sayılır (OTR-2). Sınır e-posta özetine bağlıdır, hesabı olmayan adreste de aynı işler.
 * Sınır aşıldıysa null döner.
 */
export async function reserveAttempt(db: Db, kind: 'login' | 'code_request', emailHash: string, client: ClientInfo): Promise<string | null> {
  await db.query('select pg_advisory_xact_lock(hashtextextended($1, 0))', [emailHash]);
  const blocked = kind === 'login' ? await loginBlocked(db, emailHash, client.ip) : await codesBlocked(db, emailHash);
  const row = await one<{ id: string }>(
    db,
    `insert into login_events (email_hash, kind, outcome, ip, device_name) values ($1, $2, $3, $4, $5) returning id`,
    [emailHash, kind, blocked ? 'blocked' : 'pending', client.ip, client.device],
  );
  return blocked ? null : row!.id;
}

async function loginBlocked(db: Db, emailHash: string, ip: string | null): Promise<boolean> {
  const row = await one<{ same_ip: number; total: number }>(
    db,
    `with recent as (
       select ip, outcome, created_at from login_events
       where email_hash = $1 and kind in ('login', 'password_reset') and created_at > now() - interval '15 minutes'
     )
     select count(*) filter (where ip is not distinct from $2 and created_at > coalesce(
              (select max(created_at) from recent where outcome = 'success' and ip is not distinct from $2), '-infinity')) as same_ip,
            count(*) filter (where created_at > coalesce(
              (select max(created_at) from recent where outcome = 'success'), '-infinity')) as total
     from recent where outcome in ('failed', 'pending')`,
    [emailHash, ip],
  );
  return row!.same_ip >= 5 || row!.total >= 20;
}

/** Bir adrese saatte en çok 5 kod: posta kutusu doldurulamaz, kod tahmini yavaşlar. */
async function codesBlocked(db: Db, emailHash: string): Promise<boolean> {
  const row = await one<{ n: number }>(
    db,
    `select count(*) as n from login_events
     where email_hash = $1 and kind = 'code_request' and outcome <> 'blocked' and created_at > now() - interval '1 hour'`,
    [emailHash],
  );
  return row!.n >= 5;
}

export async function finishAttempt(db: Db, id: string, success: boolean, userId: string | null): Promise<void> {
  await db.query('update login_events set outcome = $2, user_id = $3 where id = $1', [id, success ? 'success' : 'failed', userId]);
}

export async function recordEvent(db: Db, kind: AttemptKind, success: boolean, emailHash: string, userId: string | null, client: ClientInfo): Promise<void> {
  await db.query(
    `insert into login_events (email_hash, user_id, kind, outcome, ip, device_name) values ($1, $2, $3, $4, $5, $6)`,
    [emailHash, userId, kind, success ? 'success' : 'failed', client.ip, client.device],
  );
}
