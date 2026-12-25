import type { ErrorRequestHandler } from 'express';
import { ZodError } from 'zod';

export class ApiError extends Error {
  readonly status: number;
  readonly code: string;
  constructor(status: number, code: string, message: string) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

export const notFound = (): ApiError => new ApiError(404, 'bulunamadi', 'Kayıt bulunamadı.');

/** Veritabanındaki kuralların (migrations/002) kullanıcıya görünen karşılığı. */
const RULES: Record<string, string> = {
  odeme_zaten_iptal: 'Bu ödeme zaten iptal edilmiş.',
  kayit_yok: 'Kayıt bulunamadı.',
  kayit_iptal: 'Bu kayıt iptal edilmiş, değiştirilemez.',
  odeme_kalandan_fazla: 'Ödeme, kalan tutardan fazla olamaz.',
  cari_yok_ya_da_arsivde: 'Seçilen cari bulunamadı ya da arşivde.',
  kaydin_odemesi_var: 'Bu kayda ödeme girilmiş. Önce ödemeleri iptal edin.',
  carinin_acik_kaydi_var: 'Bu carinin kapanmamış kaydı var, arşivlenemez.',
};
const BAD_INPUT = new Set(['22P02', '22007', '22008', '22003', '23502', '23503', '23514', '22001']);

function toApiError(err: unknown): ApiError | null {
  if (err instanceof ApiError) return err;
  if (err instanceof ZodError) {
    return new ApiError(400, 'gecersiz_bilgi', err.issues[0]?.message ?? 'Bilgileri kontrol edin.');
  }
  const { code, message, type } = err as { code?: string; message?: string; type?: string };
  if (code === 'P0001' && message && RULES[message]) return new ApiError(409, message, RULES[message]);
  if (code && BAD_INPUT.has(code)) return new ApiError(400, 'gecersiz_bilgi', 'Bilgilerde hata var. Alanları kontrol edin.');
  if (type === 'entity.parse.failed' || type === 'entity.too.large') {
    return new ApiError(400, 'gecersiz_bilgi', 'İstek okunamadı.');
  }
  return null;
}

export const errorHandler: ErrorRequestHandler = (err, req, res, _next) => {
  const known = toApiError(err);
  if (!known) console.error(`${req.method} ${req.path}:`, err);
  const { status, code, message } = known ?? new ApiError(500, 'sunucu_hatasi', 'İşlem tamamlanamadı. Lütfen tekrar deneyin.');
  res.status(status).json({ error: { code, message } });
};
