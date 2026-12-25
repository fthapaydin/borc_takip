import crypto from 'node:crypto';

export const newToken = (): string => crypto.randomBytes(32).toString('base64url');
/** Anahtar 256 bit rastgele olduğu için düz özet yeterlidir. */
export const tokenHash = (token: string): string => crypto.createHash('sha256').update(token).digest('base64url');

export const newCode = (): string => crypto.randomInt(0, 1_000_000).toString().padStart(6, '0');

/** 6 haneli kod ve e-posta tahmin edilebilir: özetleri sunucudaki gizli anahtar olmadan denenemez. */
export class Pepper {
  readonly #key: string;
  constructor(key: string) {
    this.#key = key;
  }
  #hmac(text: string): string {
    return crypto.createHmac('sha256', this.#key).update(text).digest('base64url');
  }
  email(email: string): string {
    return this.#hmac(`email:${email}`);
  }
  code(ownerId: string, code: string): string {
    return this.#hmac(`code:${ownerId}:${code}`);
  }
  codeMatches(ownerId: string, code: string, hash: string): boolean {
    return crypto.timingSafeEqual(Buffer.from(this.code(ownerId, code)), Buffer.from(hash));
  }
}
