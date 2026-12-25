// Geçici bir PostgreSQL açar; tip denetimini ve testleri aynı anda çalıştırır; bitince her şeyi siler.
// Yalnızca bir dosya: npm test -- tests/auth.test.ts
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';
import pg from 'pg';
import { migrate } from '../src/migrate.ts';
import { startPostgres } from './local_postgres.ts';

const root = path.resolve(import.meta.dirname, '..');
const folder = fs.mkdtempSync(path.join(os.tmpdir(), 'borc-test-'));
const port = await new Promise<number>((resolve) => {
  const s = net.createServer().listen(0, '127.0.0.1', () => {
    const { port } = s.address() as net.AddressInfo;
    s.close(() => resolve(port));
  });
});
const run = (args: string[], env: NodeJS.ProcessEnv = {}): Promise<number> =>
  new Promise((resolve) => {
    spawn(process.execPath, args, { cwd: root, stdio: 'inherit', env: { ...process.env, ...env } }).on('exit', (code) => resolve(code ?? 1));
  });

const API_PASSWORD = 'yalnizca-test-icin-parola';
const typecheck = run(['node_modules/typescript/bin/tsc', '--noEmit']);
const postgres = await startPostgres(folder, port, 'yalnizca-test', false);
let failed = 1;
try {
  const admin = new pg.Client({ connectionString: postgres.adminUrl('postgres') });
  await admin.connect();
  await admin.query('create database sablon');
  await migrate(postgres.adminUrl('sablon'), API_PASSWORD);
  await admin.end();
  const files = process.argv.slice(2);
  const all = fs.readdirSync(path.join(root, 'tests')).filter((f) => f.endsWith('.test.ts')).map((f) => `tests/${f}`);
  const [tests, types] = await Promise.all([
    run(['--test', ...(files.length ? files : all)], { TEST_DB_PORT: String(port), TEST_API_PASSWORD: API_PASSWORD }),
    typecheck,
  ]);
  console.log(types === 0 ? 'Tip denetimi: geçti' : 'Tip denetimi: HATA');
  failed = tests || types;
} finally {
  await postgres.stop();
  fs.rmSync(folder, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 });
}
process.exitCode = failed;
