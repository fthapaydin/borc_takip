export interface Config {
  port: number;
  production: boolean;
  databaseUrl: string;
  tokenPepper: string;
  trustProxy: number;
  corsOrigins: string[];
  limits: { perMinute: number; authPer15Min: number };
}

/** Üretimde eksik ayarla açılmaz (GUV-5). */
export function configFromEnv(env: NodeJS.ProcessEnv): Config {
  const get = (name: string): string => env[name]?.trim() ?? '';
  const production = get('NODE_ENV') === 'production';
  const databaseUrl = get('DATABASE_URL');
  const tokenPepper = get('TOKEN_PEPPER');
  if (!databaseUrl) throw new Error('DATABASE_URL tanımlı değil.');
  if (tokenPepper.length < 32) throw new Error('TOKEN_PEPPER en az 32 karakter olmalı.');
  if (production && env.NODE_TLS_REJECT_UNAUTHORIZED === '0') {
    throw new Error('NODE_TLS_REJECT_UNAUTHORIZED=0 üretimde kullanılamaz: bağlantılar doğrulanmaz.');
  }
  return {
    port: Number(get('PORT') || 4100),
    production,
    databaseUrl,
    tokenPepper,
    trustProxy: Number(get('TRUST_PROXY') || 0),
    corsOrigins: get('CORS_ORIGINS').split(',').map((s) => s.trim()).filter(Boolean),
    limits: { perMinute: 300, authPer15Min: 60 },
  };
}
