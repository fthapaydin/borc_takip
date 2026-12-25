import type { Request, RequestHandler } from 'express';
import type { Database } from '../../db.ts';
import { readSession, sessionEnded, type SessionContext } from './sessions.ts';

const sessions = new WeakMap<Request, SessionContext>();

export const requireSession = (database: Database): RequestHandler => async (req, _res, next) => {
  const header = req.get('authorization') ?? '';
  if (!header.startsWith('Bearer ')) throw sessionEnded();
  sessions.set(req, await readSession(database, header.slice(7).trim()));
  next();
};

/** Firma bilgisinin tek kaynağı (YET-2). */
export function sessionOf(req: Request): SessionContext {
  const s = sessions.get(req);
  if (!s) throw sessionEnded();
  return s;
}
