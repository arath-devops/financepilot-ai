import { corsHeaders, json } from '../_shared/http.ts';
import { type AnalyzeResult, type AzureConfig, movementsGrid } from './azure.ts';

export interface Deps {
  env: (key: string) => string | undefined;
  /** Descarga con la sesión del usuario: la RLS de storage decide si puede leer el archivo. */
  download: (authorization: string, path: string) => Promise<Uint8Array | null>;
  analyze: (cfg: AzureConfig, bytes: Uint8Array) => Promise<AnalyzeResult>;
}

const pathPattern = /^[0-9a-f-]{36}\/[A-Za-z0-9._-]+\.(pdf|png|jpe?g|heic)$/i;

/**
 * POST { "storage_path": "<household_id>/<archivo>.pdf" }
 * Responde { "rows": string[][], "pages": number } con la tabla de movimientos.
 */
export async function handle(req: Request, deps: Deps): Promise<Response> {
  const origin = req.headers.get('Origin');
  if (req.method === 'OPTIONS') return new Response(null, { headers: corsHeaders(origin) });
  if (req.method !== 'POST') return json({ error: 'method_not_allowed' }, 405, origin);

  const authorization = req.headers.get('Authorization');
  if (!authorization) return json({ error: 'unauthorized' }, 401, origin);

  const endpoint = deps.env('AZURE_DI_ENDPOINT');
  const key = deps.env('AZURE_DI_KEY');
  if (!endpoint || !key) return json({ error: 'ocr_not_configured' }, 503, origin);

  let path: unknown;
  try {
    path = (await req.json() as { storage_path?: unknown }).storage_path;
  } catch {
    return json({ error: 'invalid_body' }, 400, origin);
  }
  if (typeof path !== 'string' || !pathPattern.test(path)) {
    return json({ error: 'invalid_path' }, 400, origin);
  }

  const bytes = await deps.download(authorization, path);
  if (!bytes) return json({ error: 'not_found' }, 404, origin);

  try {
    const result = await deps.analyze({ endpoint, key }, bytes);
    return json({ rows: movementsGrid(result), pages: result.pages?.length ?? 0 }, 200, origin);
  } catch (e) {
    console.error('ocr failed', e);
    return json({ error: 'ocr_failed' }, 502, origin);
  }
}
