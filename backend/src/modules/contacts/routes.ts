import { Router } from 'express';
import { z } from 'zod';
import type { Database } from '../../db.ts';
import { many, one } from '../../db.ts';
import { notFound } from '../../errors.ts';
import { idParam, optionalText, requiredText, uuid } from '../../lib/http.ts';
import { insertOnce } from '../../lib/insert_once.ts';
import { sessionOf } from '../auth/guard.ts';

const fields = {
  name: requiredText(120, 'Ad'),
  phone: optionalText(30, 'Telefon'),
  note: optionalText(1000, 'Not'),
};
const createBody = z.object({ requestId: uuid, ...fields });
const updateBody = z.object(fields);
const cursor = z.tuple([z.string(), uuid]);
const encodeCursor = (c: z.infer<typeof cursor>): string => Buffer.from(JSON.stringify(c)).toString('base64url');
function decodeCursor(text: string, ctx: z.RefinementCtx): z.infer<typeof cursor> {
  try {
    return cursor.parse(JSON.parse(Buffer.from(text, 'base64url').toString()));
  } catch {
    ctx.addIssue({ code: 'custom', message: 'Sayfa bilgisi geçersiz.' });
    return z.NEVER;
  }
}
const listQuery = z.object({
  q: z.string().trim().max(120).default(''),
  archived: z.enum(['true', 'false']).default('false'),
  after: z.string().max(1000).transform(decodeCursor).optional(),
});
const PAGE = 100;

const COLUMNS = `c.id, c.name, c.phone, c.note, c.archived_at is not null as archived`;
/** Yön ve birim başına kalan; farklı birimler toplanmaz (KYT-4). */
const BALANCES = `coalesce((
  select json_agg(json_build_object('direction', t.direction, 'unit', t.unit, 'remaining', t.remaining) order by t.direction desc, t.unit)
  from (select direction, unit, sum(remaining)::bigint as remaining from debt_balances b
        where b.contact_id = c.id and b.cancelled_at is null and b.remaining > 0 group by direction, unit) t
), '[]') as balances`;

export function contactRoutes(database: Database): Router {
  const r = Router();

  r.get('/', async (req, res) => {
    const { q, archived, after } = listQuery.parse(req.query);
    const [afterName, afterId] = after ?? [null, null];
    const items = await database.firm(sessionOf(req), (db) =>
      many<{ id: string; name: string }>(
        db,
        `select ${COLUMNS}, ${BALANCES} from contacts c
         where (c.archived_at is not null) = $1::boolean
           and ($2 = '' or strpos(search_fold(c.name), search_fold($2)) > 0 or strpos(coalesce(c.phone, ''), $2) > 0)
           and ($3::text is null or (c.name collate "tr-x-icu", c.id) > ($3 collate "tr-x-icu", $4::uuid))
         order by c.name collate "tr-x-icu", c.id limit ${PAGE + 1}`,
        [archived === 'true', q, afterName, afterId],
      ),
    );
    const page = items.slice(0, PAGE);
    const last = page.at(-1);
    const next = items.length > PAGE && last ? encodeCursor([last.name, last.id]) : null;
    res.json({ items: page, next });
  });

  r.post('/', async (req, res) => {
    const { requestId, name, phone, note } = createBody.parse(req.body);
    const row = await database.firm(sessionOf(req), (db) =>
      insertOnce(db, 'contacts', { firm_id: sessionOf(req).firmId, request_id: requestId, name, phone, note }),
    );
    res.status(201).json({ id: row.id });
  });

  r.get('/:id', async (req, res) => {
    const id = idParam(req);
    const row = await database.firm(sessionOf(req), (db) => one(db, `select ${COLUMNS}, ${BALANCES} from contacts c where c.id = $1`, [id]));
    if (!row) throw notFound();
    res.json(row);
  });

  r.put('/:id', async (req, res) => {
    const b = updateBody.parse(req.body);
    const row = await database.firm(sessionOf(req), (db) =>
      one(db, 'update contacts set name = $2, phone = $3, note = $4 where id = $1 returning id', [idParam(req), b.name, b.phone, b.note]),
    );
    if (!row) throw notFound();
    res.json(row);
  });

  r.post('/:id/archive', async (req, res) => {
    const { archived } = z.object({ archived: z.boolean() }).parse(req.body);
    const row = await database.firm(sessionOf(req), (db) =>
      one(db, 'update contacts set archived_at = case when $2 then coalesce(archived_at, now()) end where id = $1 returning id', [idParam(req), archived]),
    );
    if (!row) throw notFound();
    res.json(row);
  });

  return r;
}
