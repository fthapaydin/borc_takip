import crypto from 'node:crypto';
import type { AddressInfo } from 'node:net';
import pg from 'pg';
import { createApp } from '../src/app.ts';
import { configFromEnv } from '../src/config.ts';
import { Database } from '../src/db.ts';
import type { Mail } from '../src/lib/mailer.ts';

const { TEST_DB_PORT, TEST_API_PASSWORD } = process.env;
const url = (user: string, password: string, db: string) => `postgres://${user}:${password}@127.0.0.1:${TEST_DB_PORT}/${db}`;

export interface Reply {
  status: number;
  // Testlerde yanıtın her alanına bakılır
  body: any;
}
export type Tokens = { accessToken: string; refreshToken: string };

export const PASSWORD = 'dogru-at-pil-zimba';
export const uid = (): string => crypto.randomUUID();
/** Sunucudaki gibi Türkiye günü; n gün kaydırılır. */
export const day = (n = 0): string =>
  new Intl.DateTimeFormat('en-CA', { timeZone: 'Europe/Istanbul' }).format(new Date(Date.now() + n * 86_400_000));

/** Her test dosyası kendi veritabanında ve kendi sunucusunda çalışır. */
export async function startApi(limits = { perMinute: 100_000, authPer15Min: 100_000 }) {
  const name = `t_${crypto.randomBytes(6).toString('hex')}`;
  const root = new pg.Client({ connectionString: url('postgres', 'yalnizca-test', 'postgres') });
  await root.connect();
  // İki dosya aynı anda aynı şablonu kopyalayamaz
  await root.query('select pg_advisory_lock(1)');
  await root.query(`create database ${name} template sablon`);
  await root.end();

  const apiUrl = url('borc_api', TEST_API_PASSWORD!, name);
  const admin = new pg.Pool({ connectionString: url('postgres', 'yalnizca-test', name), max: 2 });
  const database = new Database(apiUrl);
  const mails: Mail[] = [];
  const config = {
    ...configFromEnv({ DATABASE_URL: apiUrl, TOKEN_PEPPER: 'p'.repeat(40), TRUST_PROXY: '1' }),
    limits,
  };
  const app = createApp({ config, database, brand: 'Deneme', mailer: { send: async (m) => void mails.push(m) } });
  const server = app.listen(0, '127.0.0.1');
  await new Promise((resolve) => server.once('listening', resolve));
  const base = `http://127.0.0.1:${(server.address() as AddressInfo).port}/api/v1`;

  async function call(method: string, path: string, options: { token?: string; body?: unknown; ip?: string; device?: string } = {}): Promise<Reply> {
    const headers: Record<string, string> = { 'x-forwarded-for': options.ip ?? '10.0.0.1', 'x-device-name': options.device ?? 'Test' };
    if (options.token) headers.authorization = `Bearer ${options.token}`;
    if (options.body !== undefined) headers['content-type'] = 'application/json';
    const res = await fetch(base + path, { method, headers, body: options.body === undefined ? undefined : JSON.stringify(options.body) });
    const text = await res.text();
    return { status: res.status, body: text ? JSON.parse(text) : null };
  }

  const lastCode = (to: string): string => {
    const mail = mails.findLast((m) => m.to === to && /: \d{6}/.test(m.text));
    if (!mail) throw new Error(`${to} adresine kod gitmedi`);
    return /: (\d{6})/.exec(mail.text)![1]!;
  };

  async function signUp(email: string, firmName = 'Firma'): Promise<Tokens> {
    const r = await call('POST', '/auth/register', { body: { fullName: 'Deneme Kişi', firmName, email, password: PASSWORD } });
    if (r.status !== 202) throw new Error(JSON.stringify(r.body));
    const v = await call('POST', '/auth/register/verify', { body: { registrationId: r.body.registrationId, code: lastCode(email) } });
    if (v.status !== 201) throw new Error(JSON.stringify(v.body));
    return v.body;
  }

  async function firm(email: string) {
    const { accessToken: token } = await signUp(email);
    const as = (method: string, path: string, body?: unknown) => call(method, path, { token, body });
    const contact = async (name = 'Ahmet Yılmaz'): Promise<string> =>
      (await as('POST', '/contacts', { requestId: uid(), name })).body.id;
    const debt = async (contactId: string, over: Record<string, unknown> = {}): Promise<string> => {
      const r = await as('POST', '/debts', {
        requestId: uid(), contactId, direction: 'receivable', unit: 'TRY', amount: 100_000, issueDate: day(-10), dueDate: day(5), ...over,
      });
      if (r.status !== 201) throw new Error(JSON.stringify(r.body));
      return r.body.id;
    };
    const pay = (debtId: string, amount: number, requestId = uid()) =>
      as('POST', `/debts/${debtId}/payments`, { requestId, amount, paidOn: day() });
    return { token, as, contact, debt, pay };
  }

  const stop = async () => {
    server.closeAllConnections();
    server.close();
    await database.close();
    await admin.end();
  };
  return { call, mails, lastCode, signUp, firm, admin, database, apiUrl, stop };
}
