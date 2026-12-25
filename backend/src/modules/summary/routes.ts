import { Router } from 'express';
import type { Database } from '../../db.ts';
import { many, one } from '../../db.ts';
import { sessionOf } from '../auth/guard.ts';
import { DEBT_COLUMNS, TODAY } from '../debts/columns.ts';

const OPEN = 'cancelled_at is null and remaining > 0';

/** Özet ekranı (VAD-4). Listeler kısa tutulur, sayılar tamamını gösterir. */
export function summaryRoutes(database: Database): Router {
  const r = Router();
  r.get('/', async (req, res) => {
    const list = (where: string) => `select ${DEBT_COLUMNS} from debt_balances where ${OPEN} and ${where} order by due_date, id limit 20`;
    res.json(
      await database.firm(sessionOf(req), async (db) => ({
        ...(await one(
          db,
          `select ${TODAY} as today,
             count(*) filter (where due_date = ${TODAY}) as "todayCount",
             count(*) filter (where due_date < ${TODAY}) as "overdueCount",
             count(*) filter (where due_date > ${TODAY} and due_date <= ${TODAY} + 7) as "weekCount"
           from debt_balances where ${OPEN}`,
        )),
        totals: await many(
          db,
          `select direction, unit, sum(remaining)::bigint as remaining,
             coalesce(sum(remaining) filter (where due_date < ${TODAY}), 0)::bigint as overdue
           from debt_balances where ${OPEN} group by direction, unit
           order by array_position(array['TRY', 'USD', 'EUR', 'GBP', 'XAU24', 'XAU22'], unit)`,
        ),
        dueToday: await many(db, list(`due_date = ${TODAY}`)),
        overdue: await many(db, list(`due_date < ${TODAY}`)),
        week: await many(db, list(`due_date > ${TODAY} and due_date <= ${TODAY} + 7`)),
      })),
    );
  });
  return r;
}
