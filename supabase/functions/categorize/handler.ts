import { LlmError, type LlmProvider, type LlmUsage } from '../_shared/ai/llm.ts';
import { corsHeaders, json } from '../_shared/http.ts';
import {
  type AiItem,
  batchSize,
  buildRequest,
  type CategoryOption,
  parseResult,
  type PendingTx,
} from './logic.ts';

/** Acceso a datos con la sesión del usuario (la RLS decide qué ve). */
export interface Db {
  userId(): Promise<string | null>;
  pending(householdId: string, limit: number): Promise<PendingTx[]>;
  categories(householdId: string): Promise<CategoryOption[]>;
  apply(householdId: string, items: AiItem[]): Promise<{ categorized: number; review: number }>;
}

export interface Deps {
  llm: () => LlmProvider | null;
  db: (authorization: string) => Db;
  logUsage: (row: {
    userId: string;
    householdId: string;
    usage: LlmUsage | undefined;
    success: boolean;
  }) => Promise<void>;
}

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/**
 * POST { "household_id": "<uuid>" }
 * Categoriza con IA hasta 50 movimientos sin categoría que ninguna regla ni
 * palabra clave resolvió. Responde { processed, categorized, review, more }.
 */
export async function handle(req: Request, deps: Deps): Promise<Response> {
  const origin = req.headers.get('Origin');
  if (req.method === 'OPTIONS') return new Response(null, { headers: corsHeaders(origin) });
  if (req.method !== 'POST') return json({ error: 'method_not_allowed' }, 405, origin);

  const authorization = req.headers.get('Authorization');
  if (!authorization) return json({ error: 'unauthorized' }, 401, origin);

  const llm = deps.llm();
  if (!llm) return json({ error: 'ai_not_configured' }, 503, origin);

  let householdId: unknown;
  try {
    householdId = (await req.json() as { household_id?: unknown }).household_id;
  } catch {
    return json({ error: 'invalid_body' }, 400, origin);
  }
  if (typeof householdId !== 'string' || !uuid.test(householdId)) {
    return json({ error: 'invalid_household' }, 400, origin);
  }

  const db = deps.db(authorization);
  const userId = await db.userId();
  if (!userId) return json({ error: 'unauthorized' }, 401, origin);

  const pending = await db.pending(householdId, batchSize);
  if (pending.length === 0) {
    return json({ processed: 0, categorized: 0, review: 0, more: false }, 200, origin);
  }
  const categories = await db.categories(householdId);

  let items: AiItem[];
  try {
    const result = await llm.structured(buildRequest(pending, categories));
    await deps.logUsage({ userId, householdId, usage: result.usage, success: true });
    items = parseResult(result.data, pending, categories);
  } catch (e) {
    console.error('categorize failed', e);
    await deps.logUsage({
      userId,
      householdId,
      usage: e instanceof LlmError ? e.usage : undefined,
      success: false,
    });
    return json({ error: 'ai_failed' }, 502, origin);
  }

  // Lo que el modelo no respondió queda por revisar para no volver a mandarlo.
  const answered = new Set(items.map((i) => i.id));
  for (const tx of pending) {
    if (!answered.has(tx.id)) items.push({ id: tx.id, slug: '', confidence: 0 });
  }
  const applied = await db.apply(householdId, items);
  return json(
    { processed: pending.length, ...applied, more: pending.length === batchSize },
    200,
    origin,
  );
}
