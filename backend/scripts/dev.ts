// Tek komutla yerel sunucu: PostgreSQL'i açar, şemayı kurar, API'yi başlatır. Ayar dosyası istemez.
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import pg from 'pg';
import { createApp } from '../src/app.ts';
import { configFromEnv } from '../src/config.ts';
import { Database } from '../src/db.ts';
import { brandName } from '../src/lib/brand.ts';
import { LogMailer } from '../src/lib/mailer.ts';
import { migrate } from '../src/migrate.ts';
import { startPostgres } from './local_postgres.ts';

if (process.env.NODE_ENV === 'production') throw new Error('Bu komut yalnızca geliştirme içindir.');

const folder = path.resolve(import.meta.dirname, '../.yerel');
const secretsFile = path.join(folder, 'gizli.json');
fs.mkdirSync(folder, { recursive: true });
if (!fs.existsSync(secretsFile)) {
  const random = () => crypto.randomBytes(32).toString('hex');
  fs.writeFileSync(secretsFile, JSON.stringify({ postgres: random(), api: random(), pepper: random() }, null, 2));
}
const secrets = JSON.parse(fs.readFileSync(secretsFile, 'utf8')) as { postgres: string; api: string; pepper: string };

const DB = 'borc_takip';
const dbPort = Number(process.env.DEV_DB_PORT || 54329);
const postgres = await startPostgres(folder, dbPort, secrets.postgres, true);
const admin = new pg.Client({ connectionString: postgres.adminUrl('postgres') });
await admin.connect();
if (!(await admin.query('select 1 from pg_database where datname = $1', [DB])).rowCount) await admin.query(`create database ${DB}`);
await admin.end();
const applied = await migrate(postgres.adminUrl(DB), secrets.api);
if (applied.length) console.log(`Şema güncellendi: ${applied.join(', ')}`);

const config = configFromEnv({
  PORT: process.env.PORT,
  DATABASE_URL: `postgres://borc_api:${secrets.api}@127.0.0.1:${dbPort}/${DB}`,
  TOKEN_PEPPER: secrets.pepper,
});
const mailFile = path.join(folder, 'posta.log');
const database = new Database(config.databaseUrl);
const server = createApp({ config, database, mailer: new LogMailer(mailFile), brand: brandName() }).listen(config.port, () => {
  console.log(`API hazır: http://localhost:${config.port}/api/v1`);
  console.log(`Kayıt ve parola kodları burada ve şu dosyada görünür: ${mailFile}`);
});

let stopping = false;
async function stop(): Promise<void> {
  if (stopping) return;
  stopping = true;
  server.closeAllConnections();
  server.close();
  await database.close();
  await postgres.stop();
  process.exitCode = 0;
}
for (const signal of ['SIGINT', 'SIGTERM', 'SIGBREAK'] as const) process.on(signal, () => void stop());
