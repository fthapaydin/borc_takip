import fs from 'node:fs';
import pg from 'pg';

const FOLDER = new URL('../migrations/', import.meta.url);

/** Uygulanmamış migration dosyalarını sırayla, her birini tek işlemde çalıştırır. */
export async function migrate(connectionString: string, apiPassword: string): Promise<string[]> {
  if (apiPassword.length < 16) throw new Error('API_DB_PASSWORD en az 16 karakter olmalı.');
  const db = new pg.Client({ connectionString });
  await db.connect();
  const applied: string[] = [];
  try {
    await db.query('select pg_advisory_lock(728401)');
    await db.query('create table if not exists schema_migrations (name text primary key, applied_at timestamptz not null default now())');
    await db.query('alter table schema_migrations enable row level security');
    const done = new Set((await db.query<{ name: string }>('select name from schema_migrations')).rows.map((r) => r.name));
    for (const name of fs.readdirSync(FOLDER).filter((f) => f.endsWith('.sql')).sort()) {
      if (done.has(name)) continue;
      await db.query('begin');
      try {
        await db.query(fs.readFileSync(new URL(name, FOLDER), 'utf8'));
        await db.query('insert into schema_migrations (name) values ($1)', [name]);
        await db.query('commit');
      } catch (err) {
        await db.query('rollback');
        throw new Error(`${name} uygulanamadı: ${(err as Error).message}`, { cause: err });
      }
      applied.push(name);
    }
    await db.query(`alter role borc_api password ${pg.escapeLiteral(apiPassword)}`);
  } finally {
    await db.end();
  }
  return applied;
}
