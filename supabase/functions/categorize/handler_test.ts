import { assertEquals } from 'jsr:@std/assert@1';
import { LlmError, type LlmProvider, type LlmUsage } from '../_shared/ai/llm.ts';
import { type Db, type Deps, handle } from './handler.ts';
import {
  type AiItem,
  buildRequest,
  type CategoryOption,
  parseResult,
  type PendingTx,
} from './logic.ts';

const household = '11111111-2222-3333-4444-555555555555';
const categories: CategoryOption[] = [
  { slug: 'alimentacion', name: 'Alimentación', kind: 'expense' },
  { slug: 'ingresos', name: 'Ingresos', kind: 'income' },
  { slug: 'transferencias', name: 'Transferencias', kind: 'transfer' },
];
const txs: PendingTx[] = [
  {
    id: 't1',
    description: 'TAQUERIA EL PASTOR 001234567',
    direction: 'expense',
    amount: 120,
    currency: 'MXN',
  },
  { id: 't2', description: 'ABONO CLIENTE', direction: 'income', amount: 5000, currency: 'MXN' },
  { id: 't3', description: 'XYZ', direction: 'expense', amount: 10, currency: 'MXN' },
];
const usage: LlmUsage = {
  provider: 'fake',
  model: 'm',
  inputTokens: 10,
  outputTokens: 5,
  costUsd: 0,
  latencyMs: 1,
};

Deno.test('the prompt lists categories and masks account numbers', () => {
  const r = buildRequest(txs, categories);
  assertEquals(r.system.includes('- ingresos: Ingresos (income)'), true);
  assertEquals(r.user.includes('0\texpense\t120.00 MXN\tTAQUERIA EL PASTOR #'), true);
  assertEquals(r.user.includes('t1'), false);
});

Deno.test('results are checked against the batch and the category kind', () => {
  const items = parseResult(
    {
      items: [
        { ref: 0, category_slug: 'alimentacion', confidence: 0.95 },
        { ref: 0, category_slug: 'ingresos', confidence: 1 }, // repetido
        { ref: 1, category_slug: 'alimentacion', confidence: 0.9 }, // tipo equivocado
        { ref: 2, category_slug: 'inventada', confidence: 0.9 },
        { ref: 9, category_slug: 'alimentacion', confidence: 0.9 },
      ],
    },
    txs,
    categories,
  );
  assertEquals(items, [
    { id: 't1', slug: 'alimentacion', confidence: 0.95 },
    { id: 't2', slug: '', confidence: 0 },
    { id: 't3', slug: '', confidence: 0 },
  ]);
  assertEquals(parseResult(null, txs, categories), []);
});

function deps(over: Partial<{ llm: LlmProvider | null; pending: PendingTx[] }> = {}) {
  const applied: AiItem[][] = [];
  const logs: boolean[] = [];
  const db: Db = {
    userId: () => Promise.resolve('u1'),
    pending: () => Promise.resolve(over.pending ?? txs),
    categories: () => Promise.resolve(categories),
    apply: (_h, items) => {
      applied.push(items);
      return Promise.resolve({
        categorized: items.filter((i) => i.slug && i.confidence >= 0.6).length,
        review: items.filter((i) => !i.slug || i.confidence < 0.6).length,
      });
    },
  };
  const llm: LlmProvider = {
    name: 'fake',
    structured: () =>
      Promise.resolve({
        data: { items: [{ ref: 0, category_slug: 'alimentacion', confidence: 0.9 }] },
        usage,
      }),
  };
  const d: Deps = {
    llm: () => (over.llm === undefined ? llm : over.llm),
    db: () => db,
    logUsage: (row) => {
      logs.push(row.success);
      return Promise.resolve();
    },
  };
  return { d, applied, logs };
}

const post = (body: unknown, auth = true) =>
  new Request('http://x/categorize', {
    method: 'POST',
    headers: auth ? { Authorization: 'Bearer jwt' } : {},
    body: JSON.stringify(body),
  });

Deno.test('categorizes a batch and leaves unanswered rows for review', async () => {
  const { d, applied, logs } = deps();
  const res = await handle(post({ household_id: household }), d);
  assertEquals(res.status, 200);
  assertEquals(await res.json(), { processed: 3, categorized: 1, review: 2, more: false });
  assertEquals(applied[0].map((i) => i.id), ['t1', 't2', 't3']);
  assertEquals(logs, [true]);
});

Deno.test('explains missing configuration, auth and bad input', async () => {
  assertEquals((await handle(post({ household_id: household }, false), deps().d)).status, 401);
  const noAi = await handle(post({ household_id: household }), deps({ llm: null }).d);
  assertEquals([noAi.status, (await noAi.json()).error], [503, 'ai_not_configured']);
  assertEquals((await handle(post({ household_id: 'x' }), deps().d)).status, 400);
  const empty = await handle(post({ household_id: household }), deps({ pending: [] }).d);
  assertEquals((await empty.json()).processed, 0);
});

Deno.test('a provider failure is logged and nothing is applied', async () => {
  const failing: LlmProvider = {
    name: 'fake',
    structured: () => Promise.reject(new LlmError('down', usage)),
  };
  const { d, applied, logs } = deps({ llm: failing });
  const res = await handle(post({ household_id: household }), d);
  assertEquals(res.status, 502);
  assertEquals(applied.length, 0);
  assertEquals(logs, [false]);
});
