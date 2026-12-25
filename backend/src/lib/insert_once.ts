import type { Db } from '../db.ts';
import { one } from '../db.ts';
import { ApiError } from '../errors.ts';

/**
 * Aynı request_id ile ikinci kez gelen istek yeni satır açmaz, ilkini döndürür (ODE-3).
 * Aynı numara başka içerikle gelirse sessizce yutulmaz, reddedilir.
 * Tablo ve sütun adları koddan gelir, kullanıcıdan gelmez.
 */
export async function insertOnce(db: Db, table: 'contacts' | 'debts' | 'payments', values: Record<string, unknown>): Promise<{ id: string }> {
  const columns = Object.keys(values);
  const params = Object.values(values);
  const same = columns.map((c, i) => `${c} is not distinct from $${i + 1}`).join(' and ');
  const requestParam = columns.indexOf('request_id') + 1;
  const find = () =>
    one<{ id: string; same: boolean }>(db, `select id, (${same}) as same from ${table} where request_id = $${requestParam}`, params);

  let row = await find();
  if (!row) {
    const inserted = await one<{ id: string }>(
      db,
      `insert into ${table} (${columns.join(', ')}) values (${columns.map((_, i) => `$${i + 1}`).join(', ')})
       on conflict (firm_id, request_id) do nothing returning id`,
      params,
    );
    if (inserted) return inserted;
    row = await find();
  }
  if (!row?.same) throw new ApiError(409, 'istek_cakisti', 'Bu işlem daha önce farklı bilgilerle gönderilmiş. Listeyi yenileyip tekrar deneyin.');
  return { id: row.id };
}
