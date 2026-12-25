import pg from 'pg';

export type Db = pg.PoolClient;
type Role = 'borc_oturum' | 'borc_firma';

const safeInteger = (value: string): number => {
  const n = Number(value);
  if (!Number.isSafeInteger(n)) throw new Error('Tutar güvenli tam sayı sınırını aştı.');
  return n;
};
pg.types.setTypeParser(pg.types.builtins.INT8, safeInteger);
// Tarih saat dilimine göre kaymasın: 2026-01-31 olduğu gibi kalır
pg.types.setTypeParser(pg.types.builtins.DATE, (value) => value);

export interface FirmContext {
  firmId: string;
  userId: string;
}

export class Database {
  readonly pool: pg.Pool;

  constructor(connectionString: string) {
    this.pool = new pg.Pool({ connectionString, max: 10 });
    this.pool.on('error', (err) => console.error('Veritabanı bağlantısı:', err.message));
  }

  async #transaction<T>(role: Role, context: FirmContext | null, work: (db: Db) => Promise<T>): Promise<T> {
    const db = await this.pool.connect();
    let broken: Error | undefined;
    try {
      await db.query('begin');
      await db.query(`set local role ${role}`);
      if (context) {
        await db.query(`select set_config('app.firm_id', $1, true), set_config('app.user_id', $2, true)`, [
          context.firmId,
          context.userId,
        ]);
      }
      const result = await work(db);
      await db.query('commit');
      return result;
    } catch (err) {
      await db.query('rollback').catch((e: Error) => { broken = e; });
      throw err;
    } finally {
      db.release(broken);
    }
  }

  /** Hesap ve oturum tabloları. Firma kayıtlarını göremez (YET-3). */
  auth<T>(work: (db: Db) => Promise<T>): Promise<T> {
    return this.#transaction('borc_oturum', null, work);
  }

  /** Firma kayıtları. Veritabanı yalnızca bu firmanın satırlarını gösterir (YET-1). */
  firm<T>(context: FirmContext, work: (db: Db) => Promise<T>): Promise<T> {
    return this.#transaction('borc_firma', context, work);
  }

  close(): Promise<void> {
    return this.pool.end();
  }
}

export async function one<T extends pg.QueryResultRow>(db: Db, sql: string, params: unknown[] = []): Promise<T | undefined> {
  return (await db.query<T>(sql, params)).rows[0];
}
export async function many<T extends pg.QueryResultRow>(db: Db, sql: string, params: unknown[] = []): Promise<T[]> {
  return (await db.query<T>(sql, params)).rows;
}
