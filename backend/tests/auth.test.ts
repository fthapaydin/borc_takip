import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';
import { configFromEnv } from '../src/config.ts';
import { productionMailer } from '../src/lib/mailer.ts';
import { PASSWORD, startApi, uid } from './helpers.ts';

let api: Awaited<ReturnType<typeof startApi>>;
before(async () => { api = await startApi(); });
after(() => api.stop());

const login = (email: string, password: string, ip = '10.0.0.1', device = 'Test') =>
  api.call('POST', '/auth/login', { body: { email, password }, ip, device });

test('HSP-1: hesap ancak doğru kodla açılır, kod bir kez kullanılır', async () => {
  const email = 'kayit@ornek.test';
  const r = await api.call('POST', '/auth/register', { body: { fullName: 'A', firmName: 'B', email: ' Kayit@Ornek.test ', password: PASSWORD } });
  assert.equal(r.status, 202);
  assert.equal((await login(email, PASSWORD)).status, 401);
  const code = api.lastCode(email);
  const wrong = code === '000000' ? '111111' : '000000';
  const verify = (c: string) => api.call('POST', '/auth/register/verify', { body: { registrationId: r.body.registrationId, code: c } });
  assert.equal((await verify(wrong)).body.error.code, 'kod_gecersiz');
  const ok = await verify(code);
  assert.equal(ok.status, 201);
  assert.equal((await verify(code)).status, 400);
  const me = await api.call('GET', '/me', { token: ok.body.accessToken });
  assert.deepEqual(me.body, { fullName: 'A', email, firmName: 'B' });
});

test('HSP-2: kayıtlı ve kayıtsız e-posta aynı yanıtı alır', async () => {
  await api.signUp('var@ornek.test');
  const strip = (r: { status: number; body: object }) => ({ status: r.status, keys: Object.keys(r.body) });
  const reg = (email: string) => api.call('POST', '/auth/register', { body: { fullName: 'A', firmName: 'B', email, password: PASSWORD } });
  assert.deepEqual(strip(await reg('var@ornek.test')), strip(await reg('yok1@ornek.test')));
  assert.match(api.mails.findLast((m) => m.to === 'var@ornek.test')!.text, /zaten bir hesabınız var/);

  const forgot = (email: string) => api.call('POST', '/auth/forgot-password', { body: { email } });
  const known = await forgot('var@ornek.test');
  const unknown = await forgot('yok2@ornek.test');
  assert.deepEqual(strip(known), strip(unknown));
  assert.equal(api.mails.some((m) => m.to === 'yok2@ornek.test'), false);
  const reset = (resetId: string) => api.call('POST', '/auth/reset-password', { body: { resetId, code: '000001', newPassword: PASSWORD } });
  assert.deepEqual(await reset(known.body.resetId), await reset(unknown.body.resetId));
  assert.deepEqual(await login('var@ornek.test', 'yanlis-parola'), await login('yok3@ornek.test', 'yanlis-parola'));
});

test('HSP-2: başkasının başlattığı kayıt, benim kodumla açılmaz', async () => {
  const email = 'kurban@ornek.test';
  const start = async (password: string) =>
    (await api.call('POST', '/auth/register', { body: { fullName: 'A', firmName: 'B', email, password } })).body.registrationId;
  const mine = await start(PASSWORD);
  const myCode = api.lastCode(email);
  await start('saldirganin-parolasi');
  assert.equal((await api.call('POST', '/auth/register/verify', { body: { registrationId: mine, code: myCode } })).status, 201);
  assert.equal((await login(email, 'saldirganin-parolasi')).status, 401);
  assert.equal((await login(email, PASSWORD)).status, 200);
});

test('HSP-3, HSP-4: sıfırlama kodu tek kullanımlık, bütün oturumlar kapanır', async () => {
  const email = 'sifirla@ornek.test';
  const old = await api.signUp(email);
  const { resetId } = (await api.call('POST', '/auth/forgot-password', { body: { email } })).body;
  const code = api.lastCode(email);
  const reset = (newPassword: string) => api.call('POST', '/auth/reset-password', { body: { resetId, code, newPassword } });
  assert.equal((await reset('12345678')).body.error.code, 'zayif_parola');
  assert.equal((await reset('yepyeni-bir-parola')).status, 204);
  assert.equal((await reset('baska-bir-parola')).body.error.code, 'kod_gecersiz');
  assert.equal((await api.call('GET', '/me', { token: old.accessToken })).status, 401);
  assert.equal((await api.call('POST', '/auth/refresh', { body: { refreshToken: old.refreshToken } })).status, 401);
  assert.equal((await login(email, PASSWORD)).status, 401);
  assert.equal((await login(email, 'yepyeni-bir-parola')).status, 200);
});

test('HSP-3: 5 yanlış denemeden ya da 15 dakikadan sonra doğru kod da geçmez', async () => {
  const email = 'kod@ornek.test';
  await api.signUp(email);
  const start = async () => {
    const { resetId } = (await api.call('POST', '/auth/forgot-password', { body: { email } })).body;
    return { resetId, code: api.lastCode(email) };
  };
  const reset = (resetId: string, code: string) => api.call('POST', '/auth/reset-password', { body: { resetId, code, newPassword: 'yepyeni-bir-parola' } });
  const first = await start();
  const wrong = first.code === '000000' ? '111111' : '000000';
  // Aynı anda gönderilen denemeler de sayılır
  await Promise.all(Array.from({ length: 5 }, () => reset(first.resetId, wrong)));
  assert.equal((await reset(first.resetId, first.code)).status, 400);

  const second = await start();
  await api.admin.query(`update password_resets set expires_at = now() - interval '1 second' where id = $1`, [second.resetId]);
  assert.equal((await reset(second.resetId, second.code)).status, 400);
});

test('bir adrese saatte en çok 5 kod gider', async () => {
  const forgot = () => api.call('POST', '/auth/forgot-password', { body: { email: 'posta@ornek.test' } });
  for (let i = 0; i < 5; i++) assert.equal((await forgot()).status, 202);
  assert.equal((await forgot()).status, 429);
});

test('HSP-5: parola değişince diğer cihazlar kapanır, bu cihaz kalır', async () => {
  const email = 'degistir@ornek.test';
  const a = await api.signUp(email);
  const b = (await login(email, PASSWORD)).body;
  const change = (currentPassword: string) =>
    api.call('POST', '/me/password', { token: a.accessToken, body: { currentPassword, newPassword: 'yepyeni-bir-parola' } });
  assert.equal((await change('yanlis-parola')).body.error.code, 'parola_hatali');
  assert.equal((await change(PASSWORD)).status, 204);
  assert.equal((await api.call('GET', '/me', { token: a.accessToken })).status, 200);
  assert.equal((await api.call('GET', '/me', { token: b.accessToken })).status, 401);
});

test('HSP-6: kısa, bilinen ve e-postayla aynı parola reddedilir', async () => {
  const reg = (password: string) =>
    api.call('POST', '/auth/register', { body: { fullName: 'A', firmName: 'B', email: 'zayifparola@ornek.test', password } });
  for (const p of ['kisa1', 'Galatasaray1905', 'aaaaaaaaaa', 'zayifparola', 'x'.repeat(129)]) assert.equal((await reg(p)).status, 400, p);
});

test('OTR-1: girişler kim, ne zaman, hangi cihaz ve sonuç bilgisiyle yazılır', async () => {
  const email = 'gecmis@ornek.test';
  await api.signUp(email);
  await login(email, 'yanlis-parola', '10.9.9.9', 'Yabanci telefon');
  const t = (await login(email, PASSWORD, '10.0.0.5', 'Telefonum')).body;
  const { items } = (await api.call('GET', '/me/logins', { token: t.accessToken })).body;
  assert.deepEqual(items.map((i: any) => [i.kind, i.outcome, i.ip, i.device]), [
    ['login', 'success', '10.0.0.5', 'Telefonum'],
    ['login', 'failed', '10.9.9.9', 'Yabanci telefon'],
    ['register', 'success', '10.0.0.1', 'Test'],
  ]);
  assert.ok(Date.now() - Date.parse(items[0].createdAt) < 60_000);
  // Hesabı olmayan adres açık yazılmaz
  await login('kimse@ornek.test', 'yanlis-parola');
  const { rows } = await api.admin.query(`select * from login_events where user_id is null`);
  assert.ok(rows.length > 0 && !JSON.stringify(rows).includes('kimse@'));
});

test('OTR-2: aynı anda yağan yanlış denemeler sınırı aşamaz, olmayan hesapta da aynı', async () => {
  await api.signUp('kaba@ornek.test');
  for (const email of ['kaba@ornek.test', 'hicyok@ornek.test']) {
    const tries = await Promise.all(Array.from({ length: 12 }, () => login(email, 'yanlis-parola', '10.1.1.1')));
    const count = (s: number) => tries.filter((t) => t.status === s).length;
    assert.deepEqual([count(401), count(429)], [5, 7], email);
  }
  // Doğru parola da beklemeli; başka yerdeki asıl sahibi ise girebilir
  assert.equal((await login('kaba@ornek.test', PASSWORD, '10.1.1.1')).status, 429);
  assert.equal((await login('kaba@ornek.test', PASSWORD, '10.2.2.2')).status, 200);
  await api.admin.query(`update login_events set created_at = created_at - interval '16 minutes'`);
  assert.equal((await login('kaba@ornek.test', PASSWORD, '10.1.1.1')).status, 200);
});

test('OTR-2: IP değiştirerek deneme de 20 yanlışta durur', async () => {
  await api.signUp('dagitik@ornek.test');
  const tries = await Promise.all(Array.from({ length: 24 }, (_, i) => login('dagitik@ornek.test', 'yanlis-parola', `10.3.0.${i}`)));
  assert.equal(tries.filter((t) => t.status === 401).length, 20);
});

test('OTR-3: erişim anahtarı süresi dolunca yenilenir, eskisi ölür', async () => {
  const t = await api.signUp('yenile@ornek.test');
  await api.admin.query(`update sessions set access_expires_at = now() - interval '1 second'`);
  assert.equal((await api.call('GET', '/me', { token: t.accessToken })).body.error.code, 'oturum_bitti');
  const n = await api.call('POST', '/auth/refresh', { body: { refreshToken: t.refreshToken } });
  assert.equal(n.status, 200);
  assert.equal((await api.call('GET', '/me', { token: n.body.accessToken })).status, 200);
  await api.admin.query(`update sessions set expires_at = now() - interval '1 second'`);
  assert.equal((await api.call('POST', '/auth/refresh', { body: { refreshToken: n.body.refreshToken } })).status, 401);
});

test('OTR-4: yanıt kaybolduysa yeniden denenir, kullanılmış anahtar oturumu kapatır', async () => {
  const t = await api.signUp('calinti@ornek.test');
  const refresh = (refreshToken: string) => api.call('POST', '/auth/refresh', { body: { refreshToken } });
  assert.equal((await refresh(t.refreshToken)).status, 200); // bu yanıt telefona ulaşmadı say
  const second = await refresh(t.refreshToken);
  assert.equal(second.status, 200);
  assert.equal((await api.call('GET', '/me', { token: second.body.accessToken })).status, 200);
  assert.equal((await refresh(t.refreshToken)).status, 401);
  assert.equal((await api.call('GET', '/me', { token: second.body.accessToken })).status, 401);
  assert.equal((await refresh(second.body.refreshToken)).status, 401);
});

test('OTR-5, OTR-6: cihaz kapatma ve çıkış anında geçerli', async () => {
  const email = 'cihaz@ornek.test';
  const a = await api.signUp(email);
  const b = (await login(email, PASSWORD, undefined, 'Eski telefon')).body;
  const c = (await login(email, PASSWORD)).body;
  const list = (await api.call('GET', '/me/sessions', { token: a.accessToken })).body.items;
  assert.equal(list.length, 3);
  assert.equal(list[0].current, true);
  const old = list.find((s: any) => s.device === 'Eski telefon');
  // Başka kullanıcı benim oturumumu kapatamaz
  const stranger = await api.signUp('yabanci@ornek.test');
  assert.equal((await api.call('DELETE', `/me/sessions/${old.id}`, { token: stranger.accessToken })).status, 404);
  assert.equal((await api.call('DELETE', `/me/sessions/${old.id}`, { token: a.accessToken })).status, 204);
  assert.equal((await api.call('GET', '/me', { token: b.accessToken })).status, 401);
  assert.equal((await api.call('POST', '/me/sessions/close-others', { token: a.accessToken })).body.closed, 1);
  assert.equal((await api.call('GET', '/me', { token: c.accessToken })).status, 401);
  assert.equal((await api.call('POST', '/auth/logout', { body: { refreshToken: a.refreshToken } })).status, 204);
  assert.equal((await api.call('GET', '/me', { token: a.accessToken })).status, 401);
});

test('GUV-1, GUV-2: veritabanında parola, anahtar ve kod açık durmaz', async () => {
  const email = 'ozet@ornek.test';
  const t = await api.signUp(email);
  const r = await api.call('POST', '/auth/forgot-password', { body: { email } });
  const dump = JSON.stringify([
    (await api.admin.query('select * from users where email = $1', [email])).rows,
    (await api.admin.query('select * from sessions')).rows,
    (await api.admin.query('select * from password_resets where id = $1', [r.body.resetId])).rows.map((x) => x.code_hash),
  ]);
  for (const secret of [PASSWORD, t.accessToken, t.refreshToken, api.lastCode(email)]) assert.equal(dump.includes(secret), false);
  assert.match(dump, /scrypt\$32768\$8\$3\$/);
});

test('GUV-3: hatalı istek ham hata göstermez', async () => {
  const t = await api.signUp('hata@ornek.test');
  const bad = await api.call('GET', '/debts/abc', { token: t.accessToken });
  assert.deepEqual([bad.status, bad.body.error.message], [400, 'Kayıt numarası geçersiz.']);
  const empty = await api.call('POST', '/auth/login', { body: {} });
  assert.deepEqual([empty.status, empty.body.error.message], [400, 'E-posta gerekli.']);
  assert.equal((await api.call('GET', `/contacts/${uid()}`, { token: t.accessToken })).status, 404);
  assert.equal((await api.call('GET', '/contacts?after=bozuk', { token: t.accessToken })).status, 400);
});

test('GUV-5: eksik ayarla sunucu açılmaz', () => {
  const env = { DATABASE_URL: 'x', TOKEN_PEPPER: 'p'.repeat(32), NODE_ENV: 'production' };
  assert.throws(() => configFromEnv({ ...env, TOKEN_PEPPER: 'kisa' }), /TOKEN_PEPPER/);
  assert.throws(() => configFromEnv({ ...env, NODE_TLS_REJECT_UNAUTHORIZED: '0' }), /TLS/);
  assert.throws(() => productionMailer(undefined), /MAIL_PROVIDER/);
});

test('GUV-6: IP başına istek sınırı', async () => {
  const strict = await startApi({ perMinute: 1000, authPer15Min: 3 });
  try {
    const hit = (ip: string) => strict.call('POST', '/auth/login', { body: {}, ip });
    for (let i = 0; i < 3; i++) assert.equal((await hit('10.0.0.1')).status, 400);
    assert.equal((await hit('10.0.0.1')).body.error.code, 'cok_fazla_istek');
    assert.equal((await hit('10.0.0.2')).status, 400);
  } finally {
    await strict.stop();
  }
});
