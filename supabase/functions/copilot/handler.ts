import { LlmError, type LlmProvider, type LlmUsage } from '../_shared/ai/llm.ts';
import { corsHeaders, json } from '../_shared/http.ts';
import { buildRequest, type ChatTurn, historySize, maxMessage, parseAnswer } from './logic.ts';

/** Acceso a datos con la sesión del usuario (la RLS decide qué ve). */
export interface Db {
  userId(): Promise<string | null>;
  /** Últimos mensajes de la conversación, o null si no existe o no es de quien llama. */
  history(conversationId: string, limit: number): Promise<ChatTurn[] | null>;
  /** Resumen financiero del hogar que quien llama puede ver. */
  context(householdId: string): Promise<unknown>;
  /** Guarda pregunta y respuesta; crea la conversación si no hay. Devuelve su id. */
  save(
    householdId: string,
    userId: string,
    conversationId: string | null,
    question: string,
    answer: string,
  ): Promise<string>;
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
 * POST { household_id, message, conversation_id? }
 * Responde una pregunta sobre las finanzas del hogar → { conversation_id, answer }.
 */
export async function handle(req: Request, deps: Deps): Promise<Response> {
  const origin = req.headers.get('Origin');
  if (req.method === 'OPTIONS') return new Response(null, { headers: corsHeaders(origin) });
  if (req.method !== 'POST') return json({ error: 'method_not_allowed' }, 405, origin);

  const authorization = req.headers.get('Authorization');
  if (!authorization) return json({ error: 'unauthorized' }, 401, origin);

  const llm = deps.llm();
  if (!llm) return json({ error: 'ai_not_configured' }, 503, origin);

  let body: Record<string, unknown>;
  try {
    body = await req.json() ?? {};
  } catch {
    return json({ error: 'invalid_body' }, 400, origin);
  }
  const householdId = body.household_id;
  const conversationId = typeof body.conversation_id === 'string' ? body.conversation_id : null;
  const message = typeof body.message === 'string' ? body.message.trim() : '';
  if (typeof householdId !== 'string' || !uuid.test(householdId)) {
    return json({ error: 'invalid_household' }, 400, origin);
  }
  if (body.conversation_id != null && !uuid.test(conversationId ?? '')) {
    return json({ error: 'invalid_conversation' }, 400, origin);
  }
  if (!message || message.length > maxMessage) {
    return json({ error: 'invalid_message' }, 400, origin);
  }

  const db = deps.db(authorization);
  const userId = await db.userId();
  if (!userId) return json({ error: 'unauthorized' }, 401, origin);

  const history = conversationId ? await db.history(conversationId, historySize) : [];
  if (!history) return json({ error: 'conversation_not_found' }, 404, origin);
  const context = await db.context(householdId);

  let result;
  try {
    result = await llm.structured(buildRequest(context, history, message));
  } catch (e) {
    console.error('copilot failed', e);
    await deps.logUsage({
      userId,
      householdId,
      usage: e instanceof LlmError ? e.usage : undefined,
      success: false,
    });
    return json({ error: 'ai_failed' }, 502, origin);
  }
  const answer = parseAnswer(result.data);
  await deps.logUsage({ userId, householdId, usage: result.usage, success: answer !== null });
  if (!answer) return json({ error: 'ai_failed' }, 502, origin);

  const id = await db.save(householdId, userId, conversationId, message, answer);
  return json({ conversation_id: id, answer }, 200, origin);
}
