import fs from 'node:fs';

/** Ürün adı tek yerde durur: app/assets/marka.json. Sunucu tek başına kurulursa APP_NAME kullanılır. */
export function brandName(): string {
  if (process.env.APP_NAME) return process.env.APP_NAME;
  const file = new URL('../../../app/assets/marka.json', import.meta.url);
  return (JSON.parse(fs.readFileSync(file, 'utf8')) as { ad: string }).ad;
}
