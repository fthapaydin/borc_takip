import fs from 'node:fs';
import path from 'node:path';
import EmbeddedPostgres from 'embedded-postgres';

/** Kurulum istemeyen gerçek PostgreSQL. Yalnızca bu bilgisayardan erişilir. */
export async function startPostgres(folder: string, port: number, password: string, persistent: boolean): Promise<{ adminUrl: (db: string) => string; stop: () => Promise<void> }> {
  const databaseDir = path.join(folder, 'pg');
  const server = new EmbeddedPostgres({
    databaseDir,
    port,
    user: 'postgres',
    password,
    persistent,
    initdbFlags: ['--encoding=UTF8', '--locale=C'],
    postgresFlags: ['-c', 'listen_addresses=127.0.0.1', '-c', 'log_min_messages=fatal'],
    onLog: () => {},
    onError: (err) => { if (err) console.error('PostgreSQL:', err); },
  });
  if (!fs.existsSync(path.join(databaseDir, 'PG_VERSION'))) await server.initialise();
  await server.start();
  return {
    adminUrl: (db) => `postgres://postgres:${password}@127.0.0.1:${port}/${db}`,
    stop: () => server.stop(),
  };
}
