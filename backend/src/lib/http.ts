import type { Request } from 'express';
import { z } from 'zod';

export const uuid = z.uuid({ error: 'Kayıt numarası geçersiz.' });
export const idParam = (req: Request, name = 'id'): string => uuid.parse(req.params[name]);

/** Baştaki ve sondaki boşluklar atılır, boş metin yok sayılır. */
export const optionalText = (max: number, label: string) =>
  z.string().trim().max(max, `${label} en çok ${max} karakter olabilir.`).nullish().transform((v) => v || null);
export const requiredText = (max: number, label: string) =>
  z.string({ error: `${label} gerekli.` }).trim().min(1, `${label} gerekli.`).max(max, `${label} en çok ${max} karakter olabilir.`);

export const isoDate = z.iso.date({ error: 'Tarih geçersiz.' }).refine((d) => d >= '2000-01-01' && d < '2100-01-01', 'Tarih geçersiz.');

/** Giriş kaydında görünen IP ve cihaz adı (OTR-1). */
export const clientInfo = (req: Request): { ip: string | null; device: string } => ({
  ip: req.ip ?? null,
  device: (req.get('x-device-name') ?? '').replace(/[\x00-\x1f]/g, '').trim().slice(0, 80) || 'Bilinmeyen cihaz',
});
export type ClientInfo = ReturnType<typeof clientInfo>;
