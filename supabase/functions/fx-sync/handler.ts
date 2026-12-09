import { json } from '../_shared/http.ts';
import {
  BANXICO_SERIES,
  type BanxicoResponse,
  type FrankfurterResponse,
  type FxRow,
  parseBanxico,
  parseFrankfurter,
} from './providers.ts';

export interface Deps {
  env: (key: string) => string | undefined;
  fetch: typeof fetch;
  upsert: (rows: FxRow[]) => Promise<void>;
}

/**
 * Descarga tipos de cambio y los guarda en public.fx_rates.
 * La invoca pg_cron con el header x-fx-sync-secret (no lleva JWT de usuario).
 */
export async function handle(req: Request, deps: Deps): Promise<Response> {
  if (req.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);
  const secret = deps.env('FX_SYNC_SECRET');
  if (!secret || !timingSafeEqual(req.headers.get('x-fx-sync-secret') ?? '', secret)) {
    return json({ error: 'unauthorized' }, 401);
  }

  try {
    const token = deps.env('BANXICO_TOKEN');
    const rows = token ? await fromBanxico(deps.fetch, token) : await fromFrankfurter(deps.fetch);
    await deps.upsert(rows);
    return json({ status: 'ok', source: rows[0]?.source, rows: rows.length });
  } catch (e) {
    console.error('fx-sync failed', e);
    return json({ error: 'sync_failed' }, 502);
  }
}

async function fromFrankfurter(f: typeof fetch): Promise<FxRow[]> {
  const res = await f('https://api.frankfurter.dev/v1/latest?base=EUR&symbols=MXN,USD');
  if (!res.ok) throw new Error('frankfurter http ' + res.status);
  return parseFrankfurter(await res.json() as FrankfurterResponse);
}

async function fromBanxico(f: typeof fetch, token: string): Promise<FxRow[]> {
  const ids = `${BANXICO_SERIES.usdMxn},${BANXICO_SERIES.eurMxn}`;
  const res = await f(
    `https://www.banxico.org.mx/SieAPIRest/service/v1/series/${ids}/datos/oportuno`,
    { headers: { 'Bmx-Token': token, Accept: 'application/json' } },
  );
  if (!res.ok) throw new Error('banxico http ' + res.status);
  return parseBanxico(await res.json() as BanxicoResponse);
}

function timingSafeEqual(a: string, b: string): boolean {
  const enc = new TextEncoder();
  const x = enc.encode(a);
  const y = enc.encode(b);
  let diff = x.length ^ y.length;
  for (let i = 0; i < Math.max(x.length, y.length); i++) diff |= (x[i] ?? 0) ^ (y[i] ?? 0);
  return diff === 0;
}
