import { assertEquals } from 'jsr:@std/assert@1';
import { LlmError, type LlmProvider, type LlmUsage } from '../_shared/ai/llm.ts';
import { type Db, type Deps, handle } from './handler.ts';
import { buildRequest, parseAnswer } from './logic.ts';

const household = '11111111-2222-3333-4444-555555555555';
const conversation = '66666666-7777-8888-9999-000000000000';
const usage: LlmUsage = {
  provider: 'fake',
  model: 'm',
  inputTokens: 10,
  outputTokens: 5,
  costUsd: 0,
  latencyMs: 1,
};

Deno.test('the prompt carries the data, the history and a masked question', () => {
  const r = buildRequest(
    { this_month: { expense: 1234.5 } },
    [{ role: 'user', content: 'hola' }, { role: 'assistant', content: '¡Hola!' }],
    '¿Cuánto gasté con la tarjeta 4152313412345678?',
  );
  assertEquals(r.system.includes('{"this_month":{"expense":1234.5}}'), true);
  assertEquals(r.user.includes('Usuario: hola\nCopiloto: ¡Hola!'), true);
  assertEquals(r.user.endsWith('Pregunta: ¿Cuánto gasté con la tarjeta #?'), true);
  assertEquals(parseAnswer({ answer: '  Gastaste $10.  ' }), 'Gastaste $10.');
  assertEquals(parseAnswer({ answer: ' ' }), null);
  assertEquals(parseAnswer(null), null);
});

function deps(over: { llm?: LlmProvider | null; history?: null } = {}) {
  const saved: (string | null)[][] = [];
  const logs: boolean[] = [];
  const db: Db = {
    userId: () => Promise.resolve('u1'),
    history: () => Promise.resolve(over.history === null ? null : []),
    context: () => Promise.resolve({}),
    save: (_h, _u, conv, q, a) => {
      saved.push([conv, q, a]);
      return Promise.resolve(conv ?? 'new-conv');
    },
  };
  const llm: LlmProvider = {
    name: 'fake',
    structured: () => Promise.resolve({ data: { answer: 'Gastaste $500 MXN.' }, usage }),
  };
  const d: Deps = {
    llm: () => (over.llm === undefined ? llm : over.llm),
    db: () => db,
    logUsage: (row) => {
      logs.push(row.success);
      return Promise.resolve();
    },
  };
  return { d, saved, logs };
}

const post = (body: unknown, auth = true) =>
  new Request('http://x/copilot', {
    method: 'POST',
    headers: auth ? { Authorization: 'Bearer jwt' } : {},
    body: JSON.stringify(body),
  });

Deno.test('answers and saves the question in a new conversation', async () => {
  const { d, saved, logs } = deps();
  const res = await handle(post({ household_id: household, message: ' ¿Cuánto gasté? ' }), d);
  assertEquals(res.status, 200);
  assertEquals(await res.json(), { conversation_id: 'new-conv', answer: 'Gastaste $500 MXN.' });
  assertEquals(saved, [[null, '¿Cuánto gasté?', 'Gastaste $500 MXN.']]);
  assertEquals(logs, [true]);
});

Deno.test('rejects bad input, missing auth, config and foreign conversations', async () => {
  const ok = { household_id: household, message: 'hola' };
  assertEquals((await handle(post(ok, false), deps().d)).status, 401);
  const noAi = await handle(post(ok), deps({ llm: null }).d);
  assertEquals([noAi.status, (await noAi.json()).error], [503, 'ai_not_configured']);
  assertEquals((await handle(post({ ...ok, household_id: 'x' }), deps().d)).status, 400);
  assertEquals((await handle(post({ ...ok, message: '  ' }), deps().d)).status, 400);
  assertEquals((await handle(post({ ...ok, message: 'a'.repeat(2001) }), deps().d)).status, 400);
  assertEquals((await handle(post({ ...ok, conversation_id: 'x' }), deps().d)).status, 400);
  const foreign = await handle(
    post({ ...ok, conversation_id: conversation }),
    deps({ history: null }).d,
  );
  assertEquals(foreign.status, 404);
});

Deno.test('a provider failure is logged and nothing is saved', async () => {
  const failing: LlmProvider = {
    name: 'fake',
    structured: () => Promise.reject(new LlmError('down', usage)),
  };
  const { d, saved, logs } = deps({ llm: failing });
  const res = await handle(post({ household_id: household, message: 'hola' }), d);
  assertEquals(res.status, 502);
  assertEquals(saved.length, 0);
  assertEquals(logs, [false]);
});
