import { Router } from 'express';
import { z } from 'zod';
import type { Database } from '../../db.ts';
import { many, one } from '../../db.ts';
import { notFound } from '../../errors.ts';
import { clientInfo, idParam, requiredText } from '../../lib/http.ts';
import { sessionOf } from '../auth/guard.ts';
import { anyPassword, newPassword } from '../auth/routes.ts';
import type { AuthService } from '../auth/service.ts';
import { closeAll } from '../auth/sessions.ts';

const passwordBody = z.object({ currentPassword: anyPassword, newPassword });

export function accountRoutes(database: Database, auth: AuthService): Router {
  const r = Router();

  r.get('/me', async (req, res) => {
    const { userId } = sessionOf(req);
    const row = await database.auth((db) =>
      one(db, `select u.full_name as "fullName", u.email, f.name as "firmName"
               from users u join firms f on f.id = u.firm_id where u.id = $1`, [userId]),
    );
    res.json(row);
  });

  r.patch('/firm', async (req, res) => {
    const { name } = z.object({ name: requiredText(120, 'Firma adı') }).parse(req.body);
    const row = await database.firm(sessionOf(req), (db) => one(db, 'update firms set name = $1 returning name', [name]));
    res.json(row);
  });

  r.post('/me/password', async (req, res) => {
    const b = passwordBody.parse(req.body);
    await auth.changePassword(sessionOf(req), b.currentPassword, b.newPassword, clientInfo(req));
    res.status(204).end();
  });

  r.get('/me/sessions', async (req, res) => {
    const { userId, sessionId } = sessionOf(req);
    const items = await database.auth((db) =>
      many(db, `select id, device_name as device, ip, created_at as "createdAt", last_used_at as "lastUsedAt", id = $2 as current
                from sessions where user_id = $1 and revoked_at is null and expires_at > now()
                order by id = $2 desc, last_used_at desc`, [userId, sessionId]),
    );
    res.json({ items });
  });

  r.delete('/me/sessions/:id', async (req, res) => {
    const id = idParam(req);
    const done = await database.auth((db) =>
      one(db, `update sessions set revoked_at = now(), revoke_reason = 'user'
               where id = $1 and user_id = $2 and revoked_at is null returning id`, [id, sessionOf(req).userId]),
    );
    if (!done) throw notFound();
    res.status(204).end();
  });

  r.post('/me/sessions/close-others', async (req, res) => {
    const { userId, sessionId } = sessionOf(req);
    res.json({ closed: await database.auth((db) => closeAll(db, userId, 'user', sessionId)) });
  });

  r.get('/me/logins', async (req, res) => {
    const items = await database.auth((db) =>
      many(db, `select e.id, e.kind, e.outcome, e.ip, e.device_name as device, e.created_at as "createdAt"
                from login_events e
                where e.user_id = $1 and e.kind <> 'code_request' and e.outcome in ('success', 'failed')
                order by e.created_at desc limit 50`, [sessionOf(req).userId]),
    );
    res.json({ items });
  });

  return r;
}
