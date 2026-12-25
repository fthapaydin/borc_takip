import { Router } from 'express';
import { z } from 'zod';
import type { Database } from '../../db.ts';
import { many, one } from '../../db.ts';
import { ApiError, notFound } from '../../errors.ts';
import { idParam, isoDate, optionalText, requiredText, uuid } from '../../lib/http.ts';
import { insertOnce } from '../../lib/insert_once.ts';
import { sessionOf } from '../auth/guard.ts';
import { DEBT_COLUMNS, TODAY } from './columns.ts';

export const MAX_AMOUNT = 1_000_000_000_000;
const amount = z.int({ error: 'Tutar geçersiz.' }).min(1, 'Tutar sıfırdan büyük olmalı.').max(MAX_AMOUNT, 'Tutar çok büyük.');
const reason = z.object({ reason: requiredText(300, 'İptal nedeni') });

const createBody = z
  .object({
    requestId: uuid,
    contactId: uuid,
    direction: z.enum(['receivable', 'payable'], { error: 'Alacak ya da borç seçin.' }),
    unit: z.enum(['TRY', 'USD', 'EUR', 'GBP', 'XAU24', 'XAU22'], { error: 'Birim seçin.' }),
    amount,
    issueDate: isoDate,
    dueDate: isoDate.nullable(),
    description: optionalText(500, 'Açıklama'),
  })
  .refine((b) => !b.dueDate || b.dueDate >= b.issueDate, 'Vade, kayıt tarihinden önce olamaz.');
const updateBody = z.object({ dueDate: isoDate.nullable(), description: optionalText(500, 'Açıklama') });
const paymentBody = z.strictObject({ requestId: uuid, amount, paidOn: isoDate, note: optionalText(300, 'Not') }, 'Ödeme, kaydın kendi birimiyle girilir.');

const FILTERS = {
  open: 'cancelled_at is null and remaining > 0',
  overdue: `cancelled_at is null and remaining > 0 and due_date < ${TODAY}`,
  today: `cancelled_at is null and remaining > 0 and due_date = ${TODAY}`,
  paid: 'cancelled_at is null and remaining = 0',
  cancelled: 'cancelled_at is not null',
} as const;
const listQuery = z.object({
  status: z.enum(['open', 'overdue', 'today', 'paid', 'cancelled']).default('open'),
  direction: z.enum(['receivable', 'payable']).optional(),
  contactId: uuid.optional(),
  after: z.string().regex(/^(infinity|\d{4}-\d{2}-\d{2})\|[0-9a-f-]{36}$/, 'Sayfa bilgisi geçersiz.').optional(),
  limit: z.coerce.number().int().min(1).max(100).default(50),
});

export function debtRoutes(database: Database): Router {
  const r = Router();

  r.get('/', async (req, res) => {
    const q = listQuery.parse(req.query);
    const [afterDate, afterId] = q.after?.split('|') ?? [null, null];
    // Açık kayıtlar yakın vadeden uzağa, kapananlar yeniden eskiye
    const [op, dir] = q.status === 'paid' || q.status === 'cancelled' ? ['<', 'desc'] : ['>', 'asc'];
    const items = await database.firm(sessionOf(req), (db) =>
      many<{ id: string; dueDate: string | null }>(
        db,
        `select ${DEBT_COLUMNS} from debt_balances
         where ${FILTERS[q.status]} and ($1::text is null or direction = $1) and ($2::uuid is null or contact_id = $2)
           and ($3::date is null or (coalesce(due_date, 'infinity'::date), id) ${op} ($3::date, $4::uuid))
         order by coalesce(due_date, 'infinity'::date) ${dir}, id ${dir} limit $5`,
        [q.direction ?? null, q.contactId ?? null, afterDate, afterId, q.limit + 1],
      ),
    );
    const page = items.slice(0, q.limit);
    const last = page.at(-1);
    res.json({ items: page, next: items.length > q.limit && last ? `${last.dueDate ?? 'infinity'}|${last.id}` : null });
  });

  /** Telefondaki bildirimler bu listeden kurulur (HAT-1..4). */
  r.get('/reminders', async (req, res) => {
    const items = await database.firm(sessionOf(req), (db) =>
      many(db, `select ${DEBT_COLUMNS} from debt_balances
                where ${FILTERS.open} and due_date between ${TODAY} - 1 and ${TODAY} + 90 order by due_date, id limit 500`),
    );
    res.json({ items });
  });

  r.post('/', async (req, res) => {
    const b = createBody.parse(req.body);
    const session = sessionOf(req);
    const row = await database.firm(session, (db) =>
      insertOnce(db, 'debts', {
        firm_id: session.firmId, request_id: b.requestId, contact_id: b.contactId, direction: b.direction, unit: b.unit,
        amount: b.amount, issue_date: b.issueDate, due_date: b.dueDate, description: b.description,
      }),
    );
    res.status(201).json({ id: row.id });
  });

  r.get('/:id', async (req, res) => {
    const id = idParam(req);
    const result = await database.firm(sessionOf(req), async (db) => {
      const debt = await one(db, `select ${DEBT_COLUMNS} from debt_balances where id = $1`, [id]);
      if (!debt) throw notFound();
      const payments = await many(
        db,
        `select id, amount, paid_on as "paidOn", note, voided_at as "voidedAt", void_reason as "voidReason"
         from payments where debt_id = $1 order by paid_on desc, created_at desc`,
        [id],
      );
      const history = await many(
        db,
        `select id, action, details, created_at as "createdAt" from activity_log where debt_id = $1 order by id desc limit 200`,
        [id],
      );
      return { ...debt, payments, history };
    });
    res.json(result);
  });

  r.patch('/:id', async (req, res) => {
    const b = updateBody.parse(req.body);
    const row = await database.firm(sessionOf(req), async (db) => {
      const debt = await one<{ issue_date: string }>(db, 'select issue_date from debts where id = $1 for update', [idParam(req)]);
      if (!debt) throw notFound();
      if (b.dueDate && b.dueDate < debt.issue_date) throw new ApiError(400, 'gecersiz_bilgi', 'Vade, kayıt tarihinden önce olamaz.');
      return one(db, 'update debts set due_date = $2, description = $3 where id = $1 returning id', [idParam(req), b.dueDate, b.description]);
    });
    res.json(row);
  });

  r.post('/:id/cancel', async (req, res) => {
    const b = reason.parse(req.body);
    const row = await database.firm(sessionOf(req), (db) =>
      one(db, 'update debts set cancelled_at = now(), cancel_reason = $2 where id = $1 returning id', [idParam(req), b.reason]),
    );
    if (!row) throw notFound();
    res.json(row);
  });

  r.post('/:id/payments', async (req, res) => {
    const b = paymentBody.parse(req.body);
    const session = sessionOf(req);
    const debtId = idParam(req);
    const row = await database.firm(session, async (db) => {
      // Önce kayıt kilitlenir: iki kez basılan düğmenin ikinci isteği ilkini bekler, sonra onu bulur (ODE-3)
      if (!(await one(db, 'select 1 from debts where id = $1 for update', [debtId]))) throw notFound();
      const { ok } = (await one<{ ok: boolean }>(db, `select $1::date <= ${TODAY} as ok`, [b.paidOn]))!;
      if (!ok) throw new ApiError(400, 'gecersiz_bilgi', 'Ödeme tarihi ileri bir gün olamaz.');
      return insertOnce(db, 'payments', {
        firm_id: session.firmId, request_id: b.requestId, debt_id: debtId, amount: b.amount, paid_on: b.paidOn, note: b.note,
      });
    });
    res.status(201).json({ id: row.id });
  });

  r.post('/:id/payments/:paymentId/void', async (req, res) => {
    const b = reason.parse(req.body);
    const row = await database.firm(sessionOf(req), async (db) => {
      await one(db, 'select 1 from debts where id = $1 for update', [idParam(req)]);
      return one(db, 'update payments set voided_at = now(), void_reason = $3 where id = $2 and debt_id = $1 returning id', [
        idParam(req), idParam(req, 'paymentId'), b.reason,
      ]);
    });
    if (!row) throw notFound();
    res.json(row);
  });

  return r;
}
