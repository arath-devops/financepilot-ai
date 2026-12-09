import { corsHeaders, json } from '../_shared/http.ts';

export function handle(req: Request): Response {
  const origin = req.headers.get('Origin');
  if (req.method === 'OPTIONS') return new Response(null, { headers: corsHeaders(origin) });
  if (req.method !== 'GET') return json({ error: 'method_not_allowed' }, 405, origin);
  return json(
    { status: 'ok', service: 'financepilot', time: new Date().toISOString() },
    200,
    origin,
  );
}
