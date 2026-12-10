import { assertEquals, assertRejects } from 'jsr:@std/assert@1';
import {
  estimateCost,
  FallbackProvider,
  LlmError,
  type LlmProvider,
  maskPii,
  OpenAiProvider,
  providersFromEnv,
} from './llm.ts';

const req = { name: 'x', system: 's', user: 'u', schema: { type: 'object' } };

Deno.test('OpenAI provider sends a strict schema and reads the output text', async () => {
  let sent: Record<string, unknown> = {};
  const fakeFetch = ((_url: string, init: RequestInit) => {
    sent = JSON.parse(init.body as string);
    return Promise.resolve(
      new Response(JSON.stringify({
        output: [
          { type: 'reasoning' },
          { type: 'message', content: [{ type: 'output_text', text: '{"ok":true}' }] },
        ],
        usage: { input_tokens: 1000, output_tokens: 200 },
      })),
    );
  }) as typeof fetch;
  let t = 0;
  const p = new OpenAiProvider('k', 'gpt-6-luna', fakeFetch, () => (t += 50));
  const r = await p.structured(req);
  assertEquals(r.data, { ok: true });
  assertEquals(r.usage.inputTokens, 1000);
  assertEquals(r.usage.costUsd, 0.0002);
  assertEquals(r.usage.latencyMs, 50);
  assertEquals((sent.text as { format: { strict: boolean } }).format.strict, true);
  assertEquals(sent.store, false);
});

Deno.test('OpenAI errors keep the usage for the log', async () => {
  const fakeFetch = (() =>
    Promise.resolve(
      new Response(JSON.stringify({ error: { message: 'quota' }, usage: { input_tokens: 5 } }), {
        status: 429,
      }),
    )) as typeof fetch;
  const p = new OpenAiProvider('k', 'gpt-6-luna', fakeFetch);
  const e = await assertRejects(() => p.structured(req), LlmError);
  assertEquals(e.usage?.inputTokens, 5);
});

Deno.test('fallback tries the next provider', async () => {
  const failing: LlmProvider = {
    name: 'a',
    structured: () => Promise.reject(new LlmError('down')),
  };
  const ok: LlmProvider = {
    name: 'b',
    structured: () =>
      Promise.resolve({
        data: 1,
        usage: {
          provider: 'b',
          model: 'm',
          inputTokens: 0,
          outputTokens: 0,
          costUsd: 0,
          latencyMs: 0,
        },
      }),
  };
  const failures: string[] = [];
  const p = new FallbackProvider([failing, ok], (_e, prov) => failures.push(prov.name));
  assertEquals((await p.structured(req)).data, 1);
  assertEquals(failures, ['a']);
  assertEquals(p.name, 'a>b');
});

Deno.test('providers come from the secrets', () => {
  assertEquals(providersFromEnv(() => undefined), null);
  const p = providersFromEnv((k) => ({ OPENAI_API_KEY: 'k' } as Record<string, string>)[k]);
  assertEquals((p as OpenAiProvider).model, 'gpt-6-luna');
  assertEquals(estimateCost('unknown', 10, 10), 0);
});

Deno.test('personal data is masked before leaving', () => {
  assertEquals(maskPii('SPEI A CTA 012180001234567891 REF 77'), 'SPEI A CTA # REF 77');
  assertEquals(maskPii('PAGO RFC GOMA800101AB1'), 'PAGO RFC [RFC]');
  assertEquals(maskPii('ana@test.mx OXXO 1234'), '[correo] OXXO 1234');
  assertEquals(maskPii('TARJETA 4152 3100 1234 5678'), 'TARJETA #');
});
