import { assertEquals, assertThrows } from 'jsr:@std/assert@1';
import { handle } from './handler.ts';
import { banxicoDate, type FxRow, parseBanxico, parseFrankfurter } from './providers.ts';

Deno.test('parseFrankfurter deriva USD/MXN, EUR/MXN y EUR/USD', () => {
  const rows = parseFrankfurter({
    base: 'EUR',
    date: '2026-12-08',
    rates: { MXN: 21.0, USD: 1.05 },
  });
  assertEquals(rows.map((r) => `${r.base}/${r.quote}=${r.rate}`), [
    'USD/MXN=20',
    'EUR/MXN=21',
    'EUR/USD=1.05',
  ]);
  assertEquals(rows[0].rate_date, '2026-12-08');
});

Deno.test('parseFrankfurter rechaza tasas faltantes', () => {
  assertThrows(() => parseFrankfurter({ base: 'EUR', date: '2026-12-08', rates: { MXN: 21 } }));
});

Deno.test('parseBanxico toma el último dato de cada serie', () => {
  const rows = parseBanxico({
    bmx: {
      series: [
        { idSerie: 'SF43718', datos: [{ fecha: '08/12/2026', dato: '19.8765' }] },
        { idSerie: 'SF46410', datos: [{ fecha: '08/12/2026', dato: '20.8703' }] },
      ],
    },
  });
  assertEquals(rows.length, 3);
  assertEquals(rows[0], {
    rate_date: '2026-12-08',
    base: 'USD',
    quote: 'MXN',
    rate: 19.8765,
    source: 'banxico',
  });
  assertEquals(rows[2].base + rows[2].quote, 'EURUSD');
});

Deno.test('banxicoDate valida el formato', () => {
  assertEquals(banxicoDate('01/02/2026'), '2026-02-01');
  assertThrows(() => banxicoDate('2026-02-01'));
});

const frankfurterFetch = (() =>
  Promise.resolve(
    Response.json({ base: 'EUR', date: '2026-12-08', rates: { MXN: 21, USD: 1.05 } }),
  )) as typeof fetch;

function deps(saved: FxRow[][], env: Record<string, string> = { FX_SYNC_SECRET: 's3cret' }) {
  return {
    env: (k: string) => env[k],
    fetch: frankfurterFetch,
    upsert: (rows: FxRow[]) => {
      saved.push(rows);
      return Promise.resolve();
    },
  };
}

Deno.test('handle exige el secreto', async () => {
  const saved: FxRow[][] = [];
  const res = await handle(
    new Request('http://x', { method: 'POST', headers: { 'x-fx-sync-secret': 'nope' } }),
    deps(saved),
  );
  assertEquals(res.status, 401);
  assertEquals(saved.length, 0);
});

Deno.test('handle guarda las tasas', async () => {
  const saved: FxRow[][] = [];
  const res = await handle(
    new Request('http://x', { method: 'POST', headers: { 'x-fx-sync-secret': 's3cret' } }),
    deps(saved),
  );
  assertEquals(res.status, 200);
  assertEquals(saved[0].length, 3);
});

Deno.test('handle responde 502 si la fuente falla', async () => {
  const saved: FxRow[][] = [];
  const d = {
    ...deps(saved),
    fetch: (() => Promise.resolve(new Response('x', { status: 500 }))) as typeof fetch,
  };
  const res = await handle(
    new Request('http://x', { method: 'POST', headers: { 'x-fx-sync-secret': 's3cret' } }),
    d,
  );
  assertEquals(res.status, 502);
});
