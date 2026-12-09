/**
 * Fuentes de tipo de cambio. Funciones puras: reciben JSON y devuelven filas
 * listas para public.fx_rates, para poder probarlas sin red.
 */

export type Currency = 'MXN' | 'USD' | 'EUR';

export interface FxRow {
  rate_date: string; // YYYY-MM-DD
  base: Currency;
  quote: Currency;
  rate: number;
  source: string;
}

/** Respuesta de https://api.frankfurter.dev/v1/latest?base=EUR&symbols=MXN,USD */
export interface FrankfurterResponse {
  base: string;
  date: string;
  rates: Record<string, number>;
}

/**
 * Frankfurter (BCE) publica tasas con base EUR. Derivamos los tres pares:
 * USD/MXN, EUR/MXN y EUR/USD.
 */
export function parseFrankfurter(body: FrankfurterResponse): FxRow[] {
  if (body.base !== 'EUR') throw new Error('frankfurter: base inesperada ' + body.base);
  const mxn = body.rates['MXN'];
  const usd = body.rates['USD'];
  if (!isPositive(mxn) || !isPositive(usd)) throw new Error('frankfurter: faltan tasas MXN/USD');
  const date = assertDate(body.date);
  return [
    row(date, 'USD', 'MXN', mxn / usd, 'frankfurter'),
    row(date, 'EUR', 'MXN', mxn, 'frankfurter'),
    row(date, 'EUR', 'USD', usd, 'frankfurter'),
  ];
}

/** Serie SIE de Banxico: SF43718 = USD/MXN FIX, SF46410 = EUR/MXN. */
export const BANXICO_SERIES = { usdMxn: 'SF43718', eurMxn: 'SF46410' } as const;

export interface BanxicoResponse {
  bmx: { series: { idSerie: string; datos?: { fecha: string; dato: string }[] }[] };
}

export function parseBanxico(body: BanxicoResponse): FxRow[] {
  const latest = (id: string) => {
    const serie = body.bmx.series.find((s) => s.idSerie === id);
    const dato = serie?.datos?.at(-1);
    if (!dato) throw new Error('banxico: serie sin datos ' + id);
    const value = Number(dato.dato.replace(/,/g, ''));
    if (!isPositive(value)) throw new Error('banxico: dato inválido ' + dato.dato);
    return { date: banxicoDate(dato.fecha), value };
  };
  const usd = latest(BANXICO_SERIES.usdMxn);
  const eur = latest(BANXICO_SERIES.eurMxn);
  const rows = [
    row(usd.date, 'USD', 'MXN', usd.value, 'banxico'),
    row(eur.date, 'EUR', 'MXN', eur.value, 'banxico'),
  ];
  if (usd.date === eur.date) {
    rows.push(row(eur.date, 'EUR', 'USD', eur.value / usd.value, 'banxico'));
  }
  return rows;
}

/** Banxico usa dd/mm/yyyy. */
export function banxicoDate(fecha: string): string {
  const m = /^(\d{2})\/(\d{2})\/(\d{4})$/.exec(fecha);
  if (!m) throw new Error('banxico: fecha inválida ' + fecha);
  return assertDate(`${m[3]}-${m[2]}-${m[1]}`);
}

function row(date: string, base: Currency, quote: Currency, rate: number, source: string): FxRow {
  return { rate_date: date, base, quote, rate: Math.round(rate * 1e8) / 1e8, source };
}

function isPositive(n: unknown): n is number {
  return typeof n === 'number' && Number.isFinite(n) && n > 0;
}

function assertDate(d: string): string {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(d) || Number.isNaN(Date.parse(d))) {
    throw new Error('fecha inválida ' + d);
  }
  return d;
}
