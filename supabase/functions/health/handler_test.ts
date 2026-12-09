import { assertEquals } from 'jsr:@std/assert@1';
import { handle } from './handler.ts';

Deno.test('GET returns ok', async () => {
  const res = handle(new Request('http://x/health'));
  assertEquals(res.status, 200);
  assertEquals((await res.json()).status, 'ok');
});

Deno.test('POST is rejected', () => {
  assertEquals(handle(new Request('http://x/health', { method: 'POST' })).status, 405);
});

Deno.test('unknown origin falls back to first allowed origin', () => {
  const res = handle(
    new Request('http://x/health', { headers: { Origin: 'https://evil.example' } }),
  );
  assertEquals(res.headers.get('Access-Control-Allow-Origin'), 'http://localhost:5000');
});
