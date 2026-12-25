import crypto from 'node:crypto';
import { ApiError } from '../errors.ts';

// OWASP'ın scrypt önerilerinden biri. Ayar özetin içine yazılır, sonradan yükseltilebilir.
const N = 2 ** 15;
const R = 8;
const P = 3;
const KEY_LENGTH = 32;

const derive = (password: string, salt: Buffer, n: number, r: number, p: number): Promise<Buffer> =>
  new Promise((resolve, reject) => {
    crypto.scrypt(password.normalize('NFKC'), salt, KEY_LENGTH, { N: n, r, p, maxmem: 256 * n * r }, (err, key) =>
      err ? reject(err) : resolve(key),
    );
  });

export async function hashPassword(password: string): Promise<string> {
  const salt = crypto.randomBytes(16);
  const key = await derive(password, salt, N, R, P);
  return ['scrypt', N, R, P, salt.toString('base64url'), key.toString('base64url')].join('$');
}

const dummyHash = hashPassword(crypto.randomBytes(16).toString('hex'));

/** Hesap yoksa da aynı işi yapar: yanıt süresi hesabın varlığını belli etmez. */
export async function verifyPassword(password: string, stored: string | undefined): Promise<boolean> {
  const [, n, r, p, salt, key] = (stored ?? (await dummyHash)).split('$');
  const expected = Buffer.from(key!, 'base64url');
  const actual = await derive(password, Buffer.from(salt!, 'base64url'), Number(n), Number(r), Number(p));
  return crypto.timingSafeEqual(actual, expected) && stored !== undefined;
}

const COMMON = new Set([
  '12345678', '123456789', '1234567890', '12341234', '11223344', '87654321', '123123123', 'password', 'password1',
  'passw0rd', 'qwerty123', 'qwertyui', 'qwertyuiop', '1q2w3e4r', 'abc12345', 'abcd1234', 'iloveyou', 'parola123',
  'parola1234', 'sifre123', 'sifre1234', 'şifre123', 'şifre1234', 'galatasaray', 'fenerbahce', 'fenerbahçe',
  'besiktas', 'beşiktaş', 'besiktas1903', 'galatasaray1905', 'fenerbahce1907', 'trabzonspor', 'istanbul', 'istanbul34',
  'turkiye1923', 'türkiye1923', 'admin123', 'asdfghjk', 'asdfghjkl', 'zxcvbnm1',
]);

export function assertPasswordAllowed(password: string, email: string): void {
  const lower = password.toLowerCase();
  const weak = COMMON.has(lower) || new Set(lower).size < 4 || lower === email || lower === email.split('@')[0];
  if (weak) throw new ApiError(400, 'zayif_parola', 'Bu parola kolay tahmin edilir. Başka bir parola seçin.');
}
