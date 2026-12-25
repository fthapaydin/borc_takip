import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';
import { day, startApi, uid } from './helpers.ts';

let api: Awaited<ReturnType<typeof startApi>>;
let n = 0;
const newFirm = () => api.firm(`firma${++n}@ornek.test`);
before(async () => { api = await startApi(); });
after(() => api.stop());

test('CAR-1, CAR-3: cari eklenir, aranır, arşivlenir', async () => {
  const f = await newFirm();
  const id = await f.contact('  Işık Kuyumculuk ');
  assert.equal((await f.as('POST', '/contacts', { requestId: uid(), name: '   ' })).status, 400);
  assert.equal((await f.as('PUT', `/contacts/${id}`, { name: 'Işık Kuyumculuk', phone: '0532 000 00 00', note: '' })).status, 200);
  assert.equal((await f.as('GET', '/contacts?q=KUYUM')).body.items[0].name, 'Işık Kuyumculuk');
  assert.equal((await f.as('GET', '/contacts?q=isik')).body.items.length, 1);
  const debt = await f.debt(id);
  const archive = (archived: boolean) => f.as('POST', `/contacts/${id}/archive`, { archived });
  assert.equal((await archive(true)).body.error.code, 'carinin_acik_kaydi_var');
  await f.pay(debt, 100_000);
  assert.equal((await archive(true)).status, 200);
  assert.equal((await f.as('GET', '/contacts')).body.items.length, 0);
  assert.equal((await f.as('GET', '/contacts?archived=true')).body.items.length, 1);
  const blocked = await f.as('POST', '/debts', { requestId: uid(), contactId: id, direction: 'payable', unit: 'TRY', amount: 1, issueDate: day(), dueDate: null });
  assert.equal(blocked.body.error.code, 'cari_yok_ya_da_arsivde');
  assert.equal((await archive(false)).status, 200);
  await f.debt(id);
});

test('cari listesi Türkçe alfabeye göre sıralanır', async () => {
  const f = await newFirm();
  for (const name of ['Zeki', 'Çelik', 'ışık', 'Cemal', 'İnci', 'Demir', 'Şahin', 'Selin']) await f.contact(name);
  const names = (await f.as('GET', '/contacts')).body.items.map((c: any) => c.name);
  assert.deepEqual(names, ['Cemal', 'Çelik', 'Demir', 'ışık', 'İnci', 'Selin', 'Şahin', 'Zeki']);
});

test('KYT-2, KYT-3, KYT-4, CAR-2: birimler ayrı toplanır, alacak borçtan düşülmez', async () => {
  const f = await newFirm();
  const c = await f.contact();
  await f.debt(c, { unit: 'XAU24', amount: 100_000 }); // 100 gram
  await f.debt(c, { unit: 'XAU22', amount: 1 });
  await f.debt(c, { amount: 10 });
  await f.debt(c, { amount: 20 }); // 0,10 + 0,20 tam 0,30 eder
  await f.debt(c, { direction: 'payable', amount: 5 });
  const expected = [
    ['receivable', 'TRY', 30], ['payable', 'TRY', 5], ['receivable', 'XAU24', 100_000], ['receivable', 'XAU22', 1],
  ];
  const key = (rows: any[]) => rows.map((t) => [t.direction, t.unit, t.remaining]).sort();
  assert.deepEqual(key((await f.as('GET', '/summary')).body.totals), expected.sort());
  assert.deepEqual(key((await f.as('GET', `/contacts/${c}`)).body.balances), expected);
  for (const amount of [0, -5, 1.5, '100', 1e13]) {
    const r = await f.as('POST', '/debts', { requestId: uid(), contactId: c, direction: 'payable', unit: 'TRY', amount, issueDate: day(), dueDate: null });
    assert.equal(r.status, 400, String(amount));
  }
});

test('KYT-5, KYT-6, KYT-7: vade değişir, tutar değişmez, iptal geçmişe yazılır', async () => {
  const f = await newFirm();
  const id = await f.debt(await f.contact(), { dueDate: day(3) });
  assert.equal((await f.as('PATCH', `/debts/${id}`, { dueDate: day(30), description: 'Uzatıldı', amount: 1, direction: 'payable' })).status, 200);
  assert.equal((await f.as('PATCH', `/debts/${id}`, { dueDate: day(-30) })).status, 400);
  const p = (await f.pay(id, 40_000)).body.id;
  assert.equal((await f.as('POST', `/debts/${id}/cancel`, { reason: 'Yanlış' })).body.error.code, 'kaydin_odemesi_var');
  assert.equal((await f.as('POST', `/debts/${id}/payments/${p}/void`, { reason: '' })).status, 400);
  assert.equal((await f.as('POST', `/debts/${id}/payments/${p}/void`, { reason: 'Çek döndü' })).status, 200);
  assert.equal((await f.as('POST', `/debts/${id}/payments/${p}/void`, { reason: 'Yine' })).body.error.code, 'odeme_zaten_iptal');
  assert.equal((await f.as('POST', `/debts/${id}/cancel`, { reason: 'Yanlış cari' })).status, 200);
  assert.equal((await f.pay(id, 1)).body.error.code, 'kayit_iptal');
  assert.equal((await f.as('PATCH', `/debts/${id}`, { dueDate: null })).body.error.code, 'kayit_iptal');
  const d = (await f.as('GET', `/debts/${id}`)).body;
  assert.deepEqual([d.amount, d.direction, d.status, d.cancelReason], [100_000, 'receivable', 'cancelled', 'Yanlış cari']);
  assert.deepEqual(d.history.map((h: any) => h.action), ['kayit_iptal', 'odeme_iptal', 'odeme_eklendi', 'vade_degisti', 'kayit_eklendi']);
  assert.deepEqual(d.history[3].details, { from: day(3), to: day(30) });
  const { rows } = await api.admin.query('select count(*)::int as n from activity_log where debt_id = $1 and user_id is null', [id]);
  assert.equal(rows[0].n, 0);
});

test('ODE-1, ODE-4: kısmi ödeme düşer, kapanır, iptal edilince geri açılır', async () => {
  const f = await newFirm();
  const id = await f.debt(await f.contact());
  const state = async () => { const d = (await f.as('GET', `/debts/${id}`)).body; return [d.paid, d.remaining, d.status]; };
  await f.pay(id, 30_000);
  assert.deepEqual(await state(), [30_000, 70_000, 'open']);
  const last = (await f.pay(id, 70_000)).body.id;
  assert.deepEqual(await state(), [100_000, 0, 'paid']);
  assert.equal((await f.as('GET', '/debts?status=paid')).body.items.length, 1);
  await f.as('POST', `/debts/${id}/payments/${last}/void`, { reason: 'Hata' });
  assert.deepEqual(await state(), [30_000, 70_000, 'open']);
});

test('ODE-2: ödeme kalandan fazla olamaz, aynı anda girilse de', async () => {
  const f = await newFirm();
  const id = await f.debt(await f.contact());
  assert.equal((await f.pay(id, 100_001)).body.error.code, 'odeme_kalandan_fazla');
  const r = await Promise.all(Array.from({ length: 10 }, () => f.pay(id, 30_000)));
  assert.equal(r.filter((x) => x.status === 201).length, 3);
  assert.equal((await f.as('GET', `/debts/${id}`)).body.remaining, 10_000);
});

test('ODE-5: altın borcu yalnızca gramla kapanır, başka birimle ödeme reddedilir', async () => {
  const f = await newFirm();
  const id = await f.debt(await f.contact(), { unit: 'XAU24', amount: 100_000 });
  const lira = await f.as('POST', `/debts/${id}/payments`, { requestId: uid(), amount: 50_000, paidOn: day(), unit: 'TRY' });
  assert.equal(lira.status, 400);
  assert.equal(lira.body.error.message, 'Ödeme, kaydın kendi birimiyle girilir.');
  assert.equal((await f.as('GET', `/debts/${id}`)).body.remaining, 100_000);
  assert.equal((await f.pay(id, 37_500)).status, 201);
  assert.equal((await f.as('GET', `/debts/${id}`)).body.remaining, 62_500);
});

test('ODE-3: aynı istek kaç kez gelirse gelsin tek ödeme, tek kayıt, tek cari oluşur', async () => {
  const f = await newFirm();
  const c = await f.contact();
  const id = await f.debt(c);
  const requestId = uid();
  // Borcu tam kapatan ödeme: ikinci istek "kalandan fazla" hatası değil, ilk ödemeyi görmeli
  const pays = await Promise.all(Array.from({ length: 8 }, () => f.pay(id, 100_000, requestId)));
  assert.deepEqual(new Set(pays.map((p) => p.status)), new Set([201]));
  assert.equal(new Set(pays.map((p) => p.body.id)).size, 1);
  assert.equal((await f.as('GET', `/debts/${id}`)).body.payments.length, 1);
  assert.equal((await f.pay(id, 5, requestId)).body.error.code, 'istek_cakisti');

  const debtBody = { requestId: uid(), contactId: c, direction: 'payable', unit: 'USD', amount: 7, issueDate: day(), dueDate: null };
  const debts = await Promise.all(Array.from({ length: 5 }, () => f.as('POST', '/debts', debtBody)));
  assert.equal(new Set(debts.map((d) => d.body.id)).size, 1);
  const contactBody = { requestId: uid(), name: 'Tek' };
  const contacts = await Promise.all(Array.from({ length: 5 }, () => f.as('POST', '/contacts', contactBody)));
  assert.equal(new Set(contacts.map((x) => x.body.id)).size, 1);
});

test('ODE-6: ileri tarihli ödeme girilemez', async () => {
  const f = await newFirm();
  const id = await f.debt(await f.contact());
  const pay = (paidOn: string) => f.as('POST', `/debts/${id}/payments`, { requestId: uid(), amount: 1, paidOn });
  assert.equal((await pay(day(1))).status, 400);
  assert.equal((await pay('2026-02-30')).status, 400);
  assert.equal((await pay(day())).status, 201);
});

test('VAD-2, VAD-3, VAD-4: özet bugünü, gecikeni ve yaklaşanı ayırır', async () => {
  const f = await newFirm();
  const c = await f.contact();
  const today = await f.debt(c, { dueDate: day(0) });
  const late = await f.debt(c, { dueDate: day(-1), amount: 500 });
  const soon = await f.debt(c, { dueDate: day(7) });
  await f.debt(c, { dueDate: day(8) });
  await f.debt(c, { dueDate: null });
  await f.pay(await f.debt(c, { dueDate: day(-2) }), 100_000); // kapandı, gecikmiş sayılmaz
  const s = (await f.as('GET', '/summary')).body;
  assert.equal(s.today, day());
  assert.deepEqual([s.todayCount, s.overdueCount, s.weekCount], [1, 1, 1]);
  assert.deepEqual([s.dueToday, s.overdue, s.week].map((l) => l.map((d: any) => d.id)), [[today], [late], [soon]]);
  assert.equal(s.totals[0].overdue, 500);
  const reminders = (await f.as('GET', '/debts/reminders')).body.items;
  assert.equal(reminders.length, 4);
});

test('VAD-3, VAD-5: vade listesi sayfa sayfa eksiksiz gelir, vadesizler sonda', async () => {
  const f = await newFirm();
  const c = await f.contact();
  const created = await Promise.all(Array.from({ length: 23 }, (_, i) => f.debt(c, { dueDate: i % 5 === 0 ? null : day(i % 3) })));
  for (const status of ['open']) {
    const seen: any[] = [];
    let after: string | null = '';
    while (after !== null) {
      const r: any = (await f.as('GET', `/debts?status=${status}&limit=4${after ? `&after=${encodeURIComponent(after)}` : ''}`)).body;
      seen.push(...r.items);
      after = r.next;
    }
    assert.deepEqual(seen.map((d) => d.id).sort(), [...created].sort());
    const dates = seen.map((d) => d.dueDate ?? '9999');
    assert.deepEqual(dates, [...dates].sort());
  }
});

test('VAD-5: cari listesi 100 kayıttan sonra da eksiksiz', async () => {
  const f = await newFirm();
  await api.admin.query(
    `insert into contacts (firm_id, request_id, name) select id, gen_random_uuid(), 'Çınar ' || i from firms, generate_series(1, 250) i
     where id = (select firm_id from users where email = $1)`, [`firma${n}@ornek.test`],
  );
  const ids = new Set<string>();
  let after: string | null = '';
  while (after !== null) {
    const r: any = (await f.as('GET', `/contacts?${after ? `after=${after}` : ''}`)).body;
    for (const i of r.items) ids.add(i.id);
    after = r.next;
  }
  assert.equal(ids.size, 250);
});
