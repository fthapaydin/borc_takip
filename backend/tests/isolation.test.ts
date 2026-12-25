import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';
import pg from 'pg';
import { day, startApi, uid } from './helpers.ts';

let api: Awaited<ReturnType<typeof startApi>>;
let a: Awaited<ReturnType<typeof api.firm>>;
let b: Awaited<ReturnType<typeof api.firm>>;
let contactA: string, debtA: string, paymentA: string, firmA: string, firmB: string;

before(async () => {
  api = await startApi();
  a = await api.firm('a@ornek.test');
  b = await api.firm('b@ornek.test');
  contactA = await a.contact('A firmasının carisi');
  debtA = await a.debt(contactA);
  paymentA = (await a.pay(debtA, 1000)).body.id;
  const ids = await api.admin.query(`select email, firm_id from users order by email`);
  [firmA, firmB] = ids.rows.map((r) => r.firm_id);
});
after(() => api.stop());

const snapshot = async () =>
  JSON.stringify(await Promise.all(['contacts', 'debts', 'payments', 'activity_log'].map(async (t) => (await api.admin.query(`select * from ${t} order by id`)).rows)));

test('YET-1: B firması A kayıtlarını hiçbir uçtan göremez ve değiştiremez', async () => {
  const before = await snapshot();
  const attempts: [string, string, unknown?][] = [
    ['GET', `/contacts/${contactA}`],
    ['PUT', `/contacts/${contactA}`, { name: 'x' }],
    ['POST', `/contacts/${contactA}/archive`, { archived: true }],
    ['GET', `/debts/${debtA}`],
    ['PATCH', `/debts/${debtA}`, { dueDate: null }],
    ['POST', `/debts/${debtA}/cancel`, { reason: 'x' }],
    ['POST', `/debts/${debtA}/payments`, { requestId: uid(), amount: 1, paidOn: day() }],
    ['POST', `/debts/${debtA}/payments/${paymentA}/void`, { reason: 'x' }],
  ];
  for (const [method, path, body] of attempts) assert.equal((await b.as(method, path, body)).status, 404, `${method} ${path}`);
  // Kendi kaydını başkasının carisine bağlayamaz
  const link = await b.as('POST', '/debts', {
    requestId: uid(), contactId: contactA, direction: 'payable', unit: 'TRY', amount: 1, issueDate: day(), dueDate: null,
  });
  assert.equal(link.status, 409);
  assert.equal(await snapshot(), before);
});

test('YET-1: listeler ve özet yalnızca kendi firmasını gösterir', async () => {
  for (const path of ['/contacts', '/debts', '/debts?status=paid', '/debts/reminders', `/debts?contactId=${contactA}`, '/contacts?q=carisi']) {
    assert.deepEqual((await b.as('GET', path)).body.items, [], path);
  }
  assert.deepEqual((await b.as('GET', '/summary')).body.totals, []);
  assert.equal((await a.as('GET', '/summary')).body.totals[0].remaining, 99_000);
});

test('YET-2: istekle gelen firma bilgisi dikkate alınmaz', async () => {
  const r = await b.as('POST', '/contacts', { requestId: uid(), name: 'B carisi', firm_id: firmA, firmId: firmA });
  const { rows } = await api.admin.query('select firm_id from contacts where id = $1', [r.body.id]);
  assert.equal(rows[0].firm_id, firmB);
});

test('YET-1: sunucu kodu süzmeyi unutsa bile veritabanı ayırır', async () => {
  const ctx = { firmId: firmB, userId: uid() };
  for (const table of ['contacts', 'debts', 'payments', 'activity_log', 'debt_balances']) {
    const rows = await api.database.firm(ctx, async (db) => (await db.query(`select firm_id from ${table}`)).rows);
    assert.ok(rows.every((r) => r.firm_id === firmB), table);
  }
  const denied = (sql: string, params: unknown[] = []) => assert.rejects(api.database.firm(ctx, (db) => db.query(sql, params)), { code: '42501' }, sql);
  await denied('insert into contacts (firm_id, request_id, name) values ($1, $2, $3)', [firmA, uid(), 'sızma']);
  await denied('insert into activity_log (firm_id, action) values ($1, $2)', [firmB, 'uydurma']);
  await denied('update debts set amount = 1');
  await denied('update payments set amount = 1');
  for (const t of ['contacts', 'debts', 'payments', 'activity_log']) await denied(`delete from ${t}`);
  // Firma seçilmemişse hiçbir satır görünmez
  const none = await api.database.firm({ firmId: '', userId: '' }, async (db) => (await db.query('select 1 from contacts')).rowCount);
  assert.equal(none, 0);
});

test('YET-3: iki rol birbirinin tablolarını göremez, rolsüz bağlantı hiçbirini', async () => {
  const ctx = { firmId: firmB, userId: uid() };
  for (const t of ['users', 'sessions', 'password_resets', 'pending_registrations', 'login_events']) {
    await assert.rejects(api.database.firm(ctx, (db) => db.query(`select * from ${t}`)), { code: '42501' }, t);
  }
  for (const t of ['contacts', 'debts', 'payments', 'activity_log', 'debt_balances']) {
    await assert.rejects(api.database.auth((db) => db.query(`select * from ${t}`)), { code: '42501' }, t);
  }
  const raw = new pg.Client({ connectionString: api.apiUrl });
  await raw.connect();
  for (const t of ['users', 'debts', 'firms']) await assert.rejects(raw.query(`select * from ${t}`), { code: '42501' }, t);
  await raw.end();
});

test('YET-1: bütün tablolarda satır güvenliği açık', async () => {
  const { rows } = await api.admin.query(
    `select relname from pg_class c join pg_namespace n on n.oid = relnamespace where nspname = 'public' and relkind = 'r' and not relrowsecurity`,
  );
  assert.deepEqual(rows, []);
});

test('oturumsuz istek hiçbir firma ucuna giremez', async () => {
  for (const path of ['/me', '/contacts', '/debts', '/summary', '/me/sessions', '/me/logins', '/debts/reminders']) {
    assert.equal((await api.call('GET', path)).status, 401, path);
    assert.equal((await api.call('GET', path, { token: 'uydurma' })).status, 401, path);
  }
});
