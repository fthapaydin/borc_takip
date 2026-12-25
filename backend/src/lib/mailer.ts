import fs from 'node:fs';
import path from 'node:path';

export interface Mail {
  to: string;
  subject: string;
  text: string;
}
export interface Mailer {
  send(mail: Mail): Promise<void>;
}

/** Yalnızca geliştirme: e-posta gönderilmez, dosyaya ve ekrana yazılır. */
export class LogMailer implements Mailer {
  readonly #file: string;
  constructor(file: string) {
    this.#file = file;
    fs.mkdirSync(path.dirname(file), { recursive: true });
  }
  async send(mail: Mail): Promise<void> {
    fs.appendFileSync(this.#file, `${JSON.stringify({ at: new Date().toISOString(), ...mail })}\n`);
    console.log(`[geliştirme postası] ${mail.to}: ${mail.subject}\n${mail.text}\n`);
  }
}

/** Sağlayıcı seçilince buraya eklenir (spec GUV-5). */
export function productionMailer(provider: string | undefined): Mailer {
  throw new Error(
    provider
      ? `MAIL_PROVIDER "${provider}" henüz desteklenmiyor.`
      : 'MAIL_PROVIDER tanımlı değil: kayıt ve parola kodları gönderilemez.',
  );
}
