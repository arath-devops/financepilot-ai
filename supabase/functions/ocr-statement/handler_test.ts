import { assertEquals, assertRejects } from 'jsr:@std/assert@1';
import {
  analyzeLayout,
  type AnalyzeResult,
  looksLikeMovements,
  movementsGrid,
  tableToGrid,
  toBase64,
} from './azure.ts';
import { handle } from './handler.ts';

const cells = (rows: string[][]) =>
  rows.flatMap((row, r) => row.map((content, c) => ({ rowIndex: r, columnIndex: c, content })));

const page1 = [
  ['Fecha', 'Descripción', 'Cargos', 'Abonos'],
  ['02/ENE', 'OXXO  SUC\n1234', '85.50', ''],
  ['03/ENE', 'SPEI RECIBIDO', '', '1,000.00'],
];
const page2 = [
  ['Fecha', 'Descripción', 'Cargos', 'Abonos'],
  ['15/ENE', 'NETFLIX', '199.00', ''],
];
const summary = [
  ['Saldo anterior', '1,000.00'],
  ['Saldo final', '1,715.50'],
];

const result: AnalyzeResult = {
  pages: [{}, {}],
  tables: [
    { rowCount: 3, columnCount: 4, cells: cells(page1) },
    { rowCount: 2, columnCount: 2, cells: cells(summary) },
    { rowCount: 2, columnCount: 4, cells: cells(page2) },
  ],
};

Deno.test('tableToGrid limpia espacios y saltos', () => {
  assertEquals(tableToGrid(result.tables![0])[1][1], 'OXXO SUC 1234');
});

Deno.test('looksLikeMovements distingue movimientos de resúmenes', () => {
  assertEquals(looksLikeMovements(page1), true);
  assertEquals(looksLikeMovements(summary), false);
});

Deno.test('movementsGrid une páginas y quita encabezados repetidos', () => {
  assertEquals(movementsGrid(result), [
    ['Fecha', 'Descripción', 'Cargos', 'Abonos'],
    ['02/ENE', 'OXXO SUC 1234', '85.50', ''],
    ['03/ENE', 'SPEI RECIBIDO', '', '1,000.00'],
    ['15/ENE', 'NETFLIX', '199.00', ''],
  ]);
  assertEquals(movementsGrid({}), []);
});

Deno.test('toBase64 codifica binarios', () => {
  assertEquals(toBase64(new Uint8Array([0, 255, 104, 105])), 'AP9oaQ==');
});

Deno.test('analyzeLayout envía y consulta hasta terminar', async () => {
  const calls: string[] = [];
  let polls = 0;
  const f = ((url: string, init?: RequestInit) => {
    calls.push(`${init?.method ?? 'GET'} ${url}`);
    if (init?.method === 'POST') {
      return Promise.resolve(
        new Response(null, { status: 202, headers: { 'Operation-Location': 'https://az/op/1' } }),
      );
    }
    polls++;
    return Promise.resolve(
      Response.json(
        polls < 2 ? { status: 'running' } : { status: 'succeeded', analyzeResult: result },
      ),
    );
  }) as typeof fetch;
  const out = await analyzeLayout(
    f,
    { endpoint: 'https://az/', key: 'k' },
    new Uint8Array([1]),
    () => Promise.resolve(),
  );
  assertEquals(out.tables?.length, 3);
  assertEquals(
    calls[0],
    'POST https://az/documentintelligence/documentModels/prebuilt-layout:analyze?api-version=2024-11-30&pages=1-30',
  );
  assertEquals(calls.length, 3);
});

Deno.test('analyzeLayout falla si Azure falla', async () => {
  const f = (() => Promise.resolve(new Response('no', { status: 401 }))) as typeof fetch;
  await assertRejects(() =>
    analyzeLayout(f, { endpoint: 'https://az', key: 'k' }, new Uint8Array())
  );
});

const okDeps = {
  env: (k: string) =>
    ({ AZURE_DI_ENDPOINT: 'https://az', AZURE_DI_KEY: 'k' } as Record<string, string>)[k],
  download: () => Promise.resolve(new Uint8Array([1, 2])),
  analyze: () => Promise.resolve(result),
};
const validPath = '11111111-1111-1111-1111-111111111111/123-estado.pdf';
const post = (body: unknown, auth = true) =>
  new Request('http://x', {
    method: 'POST',
    headers: auth ? { Authorization: 'Bearer t' } : {},
    body: JSON.stringify(body),
  });

Deno.test('handle devuelve la tabla de movimientos', async () => {
  const res = await handle(post({ storage_path: validPath }), okDeps);
  assertEquals(res.status, 200);
  const body = await res.json();
  assertEquals(body.pages, 2);
  assertEquals(body.rows.length, 4);
});

Deno.test('handle valida sesión, configuración y ruta', async () => {
  assertEquals((await handle(post({ storage_path: validPath }, false), okDeps)).status, 401);
  assertEquals(
    (await handle(post({ storage_path: validPath }), { ...okDeps, env: () => undefined })).status,
    503,
  );
  assertEquals((await handle(post({ storage_path: '../etc/passwd' }), okDeps)).status, 400);
  assertEquals(
    (await handle(post({ storage_path: validPath }), {
      ...okDeps,
      download: () => Promise.resolve(null),
    })).status,
    404,
  );
  assertEquals(
    (await handle(post({ storage_path: validPath }), {
      ...okDeps,
      analyze: () => Promise.reject(new Error('x')),
    }))
      .status,
    502,
  );
});
