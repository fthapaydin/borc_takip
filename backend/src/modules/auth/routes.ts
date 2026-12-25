import { Router } from 'express';
import { z } from 'zod';
import type { Database } from '../../db.ts';
import { clientInfo, requiredText, uuid } from '../../lib/http.ts';
import type { AuthService } from './service.ts';
import { closeByRefreshToken, refreshSession } from './sessions.ts';

const email = z.string({ error: 'E-posta gerekli.' }).trim().toLowerCase().max(254).pipe(z.email('E-posta adresi geçersiz.'));
export const newPassword = z.string({ error: 'Parola gerekli.' }).min(8, 'Parola en az 8 karakter olmalı.').max(128, 'Parola en çok 128 karakter olabilir.');
export const anyPassword = z.string({ error: 'Parola gerekli.' }).min(1, 'Parola gerekli.').max(128, 'Parola en çok 128 karakter olabilir.');
const code = z.string({ error: 'Kod gerekli.' }).trim().regex(/^\d{6}$/, 'Kod 6 haneli olmalı.');
const token = z.string().min(20).max(100);

const registerBody = z.object({ fullName: requiredText(120, 'Ad soyad'), firmName: requiredText(120, 'Firma adı'), email, password: newPassword });
const verifyBody = z.object({ registrationId: uuid, code });
const loginBody = z.object({ email, password: anyPassword });
const resetBody = z.object({ resetId: uuid, code, newPassword });

export function authRoutes(auth: AuthService): Router {
  const r = Router();
  r.post('/register', async (req, res) => {
    res.status(202).json(await auth.register(registerBody.parse(req.body), clientInfo(req)));
  });
  r.post('/register/verify', async (req, res) => {
    const b = verifyBody.parse(req.body);
    res.status(201).json(await auth.verifyRegistration(b.registrationId, b.code, clientInfo(req)));
  });
  r.post('/login', async (req, res) => {
    const b = loginBody.parse(req.body);
    res.json(await auth.login(b.email, b.password, clientInfo(req)));
  });
  r.post('/forgot-password', async (req, res) => {
    res.status(202).json(await auth.forgotPassword(z.object({ email }).parse(req.body).email, clientInfo(req)));
  });
  r.post('/reset-password', async (req, res) => {
    const b = resetBody.parse(req.body);
    await auth.resetPassword(b.resetId, b.code, b.newPassword, clientInfo(req));
    res.status(204).end();
  });
  return r;
}

/** Parola denemesi içermeyen uçlar: giriş sınırına takılmasınlar diye ayrı durur. */
export function sessionRoutes(database: Database): Router {
  const r = Router();
  const body = z.object({ refreshToken: token });
  r.post('/refresh', async (req, res) => {
    res.json(await refreshSession(database, body.parse(req.body).refreshToken, clientInfo(req)));
  });
  r.post('/logout', async (req, res) => {
    await closeByRefreshToken(database, body.parse(req.body).refreshToken);
    res.status(204).end();
  });
  return r;
}
