import cors from 'cors';
import express, { type Express } from 'express';
import { rateLimit } from 'express-rate-limit';
import helmet from 'helmet';
import type { Config } from './config.ts';
import type { Database } from './db.ts';
import { ApiError, errorHandler } from './errors.ts';
import type { Mailer } from './lib/mailer.ts';
import { Pepper } from './lib/secrets.ts';
import { accountRoutes } from './modules/account/routes.ts';
import { requireSession } from './modules/auth/guard.ts';
import { authRoutes, sessionRoutes } from './modules/auth/routes.ts';
import { AuthService } from './modules/auth/service.ts';
import { contactRoutes } from './modules/contacts/routes.ts';
import { debtRoutes } from './modules/debts/routes.ts';
import { summaryRoutes } from './modules/summary/routes.ts';

export interface Dependencies {
  config: Config;
  database: Database;
  mailer: Mailer;
  brand: string;
}

export function createApp({ config, database, mailer, brand }: Dependencies): Express {
  const app = express();
  app.set('trust proxy', config.trustProxy);
  app.use(helmet());
  app.use(
    cors({
      origin: (origin, done) => done(null, !origin || isAllowed(origin, config)),
      allowedHeaders: ['authorization', 'content-type', 'x-device-name'],
      maxAge: 600,
    }),
  );
  app.get('/health', (_req, res) => void res.json({ ok: true }));

  const limit = (windowMs: number, max: number) =>
    rateLimit({
      windowMs,
      limit: max,
      standardHeaders: 'draft-7',
      legacyHeaders: false,
      handler: (_req, _res, next) => next(new ApiError(429, 'cok_fazla_istek', 'Çok fazla istek gönderildi. Biraz bekleyip tekrar deneyin.')),
    });
  app.use(limit(60_000, config.limits.perMinute));
  app.use(express.json({ limit: '20kb' }));

  const auth = new AuthService(database, mailer, new Pepper(config.tokenPepper), brand);
  const v1 = express.Router();
  v1.use('/auth', sessionRoutes(database));
  v1.use('/auth', limit(15 * 60_000, config.limits.authPer15Min), authRoutes(auth));
  v1.use(requireSession(database));
  v1.use(accountRoutes(database, auth));
  v1.use('/summary', summaryRoutes(database));
  v1.use('/contacts', contactRoutes(database));
  v1.use('/debts', debtRoutes(database));
  app.use('/api/v1', v1);

  app.use((_req, _res, next) => next(new ApiError(404, 'bulunamadi', 'Adres bulunamadı.')));
  app.use(errorHandler);
  return app;
}

function isAllowed(origin: string, config: Config): boolean {
  if (config.corsOrigins.includes(origin)) return true;
  return !config.production && URL.canParse(origin) && ['localhost', '127.0.0.1'].includes(new URL(origin).hostname);
}
