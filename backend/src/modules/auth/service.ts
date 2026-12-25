import crypto from 'node:crypto';
import type { Database } from '../../db.ts';
import { one } from '../../db.ts';
import { ApiError } from '../../errors.ts';
import type { ClientInfo } from '../../lib/http.ts';
import type { Mailer } from '../../lib/mailer.ts';
import { assertPasswordAllowed, hashPassword, verifyPassword } from '../../lib/password.ts';
import { newCode, Pepper } from '../../lib/secrets.ts';
import { finishAttempt, recordEvent, reserveAttempt } from './attempts.ts';
import { closeAll, openSession, type SessionContext, type Tokens } from './sessions.ts';

const CODE_MINUTES = 15;
const MAX_CODE_ATTEMPTS = 5;

const tooMany = (wait: string) => new ApiError(429, 'cok_fazla_deneme', `Çok fazla deneme yapıldı. ${wait} sonra tekrar deneyin.`);
const badCode = () => new ApiError(400, 'kod_gecersiz', 'Kod hatalı ya da süresi dolmuş.');

export interface RegisterInput {
  fullName: string;
  firmName: string;
  email: string;
  password: string;
}

export class AuthService {
  readonly #database: Database;
  readonly #mailer: Mailer;
  readonly #pepper: Pepper;
  readonly #brand: string;

  constructor(database: Database, mailer: Mailer, pepper: Pepper, brand: string) {
    this.#database = database;
    this.#mailer = mailer;
    this.#pepper = pepper;
    this.#brand = brand;
  }

  /** Yanıt beklemeden gönderilir: gönderim süresi hesabın varlığını belli etmesin. */
  #mail(to: string, subject: string, text: string): void {
    this.#mailer.send({ to, subject: `${this.#brand}: ${subject}`, text }).catch((err: Error) => {
      console.error('E-posta gönderilemedi:', err.message);
    });
  }

  async register(input: RegisterInput, client: ClientInfo): Promise<{ registrationId: string }> {
    assertPasswordAllowed(input.password, input.email);
    const id = crypto.randomUUID();
    const code = newCode();
    const passwordHash = await hashPassword(input.password);
    const taken = await this.#database.auth(async (db) => {
      const attempt = await reserveAttempt(db, 'code_request', this.#pepper.email(input.email), client);
      if (!attempt) return null;
      const user = await one<{ id: string }>(db, 'select id from users where email = $1', [input.email]);
      await finishAttempt(db, attempt, true, user?.id ?? null);
      await db.query(`delete from pending_registrations where expires_at < now() - interval '1 day'`);
      await db.query(
        `insert into pending_registrations (id, email, full_name, firm_name, password_hash, code_hash, expires_at)
         values ($1, $2, $3, $4, $5, $6, now() + make_interval(mins => $7))`,
        [id, input.email, input.fullName, input.firmName, passwordHash, this.#pepper.code(id, code), CODE_MINUTES],
      );
      return user !== undefined;
    });
    if (taken === null) throw tooMany('Bir saat');
    if (taken) {
      this.#mail(input.email, 'zaten hesabınız var',
        'Bu adresle yeni bir kayıt denendi ama zaten bir hesabınız var. Giriş yapabilir, parolanızı unuttuysanız "Parolamı unuttum" bağlantısını kullanabilirsiniz. Bu işlemi siz yapmadıysanız bir şey yapmanız gerekmez.');
    } else {
      this.#mail(input.email, 'kayıt kodunuz', `Kayıt kodunuz: ${code}\nKod ${CODE_MINUTES} dakika geçerlidir. Kimseyle paylaşmayın.`);
    }
    return { registrationId: id };
  }

  async verifyRegistration(registrationId: string, code: string, client: ClientInfo): Promise<Tokens> {
    const tokens = await this.#database.auth(async (db) => {
      const p = await one<{ email: string; full_name: string; firm_name: string; password_hash: string; code_hash: string }>(
        db,
        `update pending_registrations set attempts = attempts + 1
         where id = $1 and used_at is null and expires_at > now() and attempts < $2
         returning email, full_name, firm_name, password_hash, code_hash`,
        [registrationId, MAX_CODE_ATTEMPTS],
      );
      if (!p || !this.#pepper.codeMatches(registrationId, code, p.code_hash)) return null;
      // Aynı adres için iki kayıt aynı anda onaylanırsa ikincisi burada bekler, sonra dolu görür
      await db.query('select pg_advisory_xact_lock(hashtextextended($1, 0))', [this.#pepper.email(p.email)]);
      if (await one(db, 'select 1 from users where email = $1', [p.email])) return null;
      const firm = await one<{ id: string }>(db, 'insert into firms (name) values ($1) returning id', [p.firm_name]);
      const user = await one<{ id: string }>(
        db,
        'insert into users (firm_id, email, full_name, password_hash) values ($1, $2, $3, $4) returning id',
        [firm!.id, p.email, p.full_name, p.password_hash],
      );
      await db.query('delete from pending_registrations where email = $1', [p.email]);
      await recordEvent(db, 'register', true, this.#pepper.email(p.email), user!.id, client);
      return openSession(db, user!.id, firm!.id, client);
    });
    if (!tokens) throw badCode();
    return tokens;
  }

  async login(email: string, password: string, client: ClientInfo): Promise<Tokens> {
    const attempt = await this.#database.auth((db) => reserveAttempt(db, 'login', this.#pepper.email(email), client));
    if (!attempt) throw tooMany('15 dakika');
    const user = await this.#database.auth((db) =>
      one<{ id: string; firm_id: string; password_hash: string }>(db, 'select id, firm_id, password_hash from users where email = $1', [email]),
    );
    const ok = await verifyPassword(password, user?.password_hash);
    const tokens = await this.#database.auth(async (db) => {
      await finishAttempt(db, attempt, ok, user?.id ?? null);
      return ok ? openSession(db, user!.id, user!.firm_id, client) : null;
    });
    if (!tokens) throw new ApiError(401, 'giris_hatali', 'E-posta veya parola hatalı.');
    return tokens;
  }

  async forgotPassword(email: string, client: ClientInfo): Promise<{ resetId: string }> {
    const id = crypto.randomUUID();
    const code = newCode();
    const found = await this.#database.auth(async (db) => {
      const attempt = await reserveAttempt(db, 'code_request', this.#pepper.email(email), client);
      if (!attempt) return null;
      const user = await one<{ id: string }>(db, 'select id from users where email = $1', [email]);
      await finishAttempt(db, attempt, true, user?.id ?? null);
      await db.query(`delete from password_resets where expires_at < now() - interval '1 day'`);
      await db.query(
        `insert into password_resets (id, user_id, code_hash, expires_at) values ($1, $2, $3, now() + make_interval(mins => $4))`,
        [id, user?.id ?? null, this.#pepper.code(id, code), CODE_MINUTES],
      );
      return user !== undefined;
    });
    if (found === null) throw tooMany('Bir saat');
    if (found) {
      this.#mail(email, 'parola sıfırlama kodunuz',
        `Parola sıfırlama kodunuz: ${code}\nKod ${CODE_MINUTES} dakika geçerlidir. Bu isteği siz yapmadıysanız bu e-postayı yok sayın.`);
    }
    return { resetId: id };
  }

  async resetPassword(resetId: string, code: string, newPassword: string, client: ClientInfo): Promise<void> {
    const passwordHash = await hashPassword(newPassword);
    const done = await this.#database.auth(async (db) => {
      const r = await one<{ user_id: string | null; code_hash: string }>(
        db,
        `update password_resets set attempts = attempts + 1
         where id = $1 and used_at is null and expires_at > now() and attempts < $2 returning user_id, code_hash`,
        [resetId, MAX_CODE_ATTEMPTS],
      );
      if (!r || !this.#pepper.codeMatches(resetId, code, r.code_hash) || !r.user_id) return null;
      const user = await one<{ email: string }>(db, 'select email from users where id = $1 for update', [r.user_id]);
      // Kod doğruyken zayıf parola denendi: işlem geri alınır, kod yanmaz
      assertPasswordAllowed(newPassword, user!.email);
      await db.query('update users set password_hash = $2, password_changed_at = now() where id = $1', [r.user_id, passwordHash]);
      await db.query('update password_resets set used_at = now() where user_id = $1 and used_at is null', [r.user_id]);
      await closeAll(db, r.user_id, 'password_reset');
      await recordEvent(db, 'password_reset', true, this.#pepper.email(user!.email), r.user_id, client);
      return user!.email;
    });
    if (!done) throw badCode();
    this.#mail(done, 'parolanız değişti', 'Parolanız sıfırlandı ve bütün cihazlardaki oturumlar kapatıldı. Bu işlemi siz yapmadıysanız hemen "Parolamı unuttum" ile yeni parola belirleyin.');
  }

  async changePassword(session: SessionContext, current: string, next: string, client: ClientInfo): Promise<void> {
    const user = await this.#database.auth((db) =>
      one<{ email: string; password_hash: string }>(db, 'select email, password_hash from users where id = $1', [session.userId]),
    );
    assertPasswordAllowed(next, user!.email);
    // Açık kalmış telefonu eline geçiren de parolayı deneyerek bulamasın: giriş sınırı burada da geçerli
    const attempt = await this.#database.auth((db) => reserveAttempt(db, 'login', this.#pepper.email(user!.email), client));
    if (!attempt) throw tooMany('15 dakika');
    const ok = await verifyPassword(current, user!.password_hash);
    const passwordHash = ok ? await hashPassword(next) : '';
    await this.#database.auth(async (db) => {
      await finishAttempt(db, attempt, ok, session.userId);
      if (!ok) return;
      await db.query('update users set password_hash = $2, password_changed_at = now() where id = $1', [session.userId, passwordHash]);
      await db.query('update password_resets set used_at = now() where user_id = $1 and used_at is null', [session.userId]);
      await closeAll(db, session.userId, 'password_change', session.sessionId);
    });
    if (!ok) throw new ApiError(400, 'parola_hatali', 'Şu anki parolanız hatalı.');
    this.#mail(user!.email, 'parolanız değişti', 'Parolanız uygulamadan değiştirildi. Bu işlemi siz yapmadıysanız hemen "Parolamı unuttum" ile yeni parola belirleyin.');
  }
}
