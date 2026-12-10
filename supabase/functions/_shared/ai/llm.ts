/**
 * AI Gateway: una sola interfaz para cualquier proveedor de lenguaje.
 * Hoy está OpenAI; Claude y Gemini se agregan implementando `LlmProvider`
 * y registrándolos en `providersFromEnv`, sin tocar a quien lo usa.
 */

export type JsonSchema = Record<string, unknown>;

export interface StructuredRequest {
  /** Nombre corto del esquema (letras, números y guiones bajos). */
  name: string;
  system: string;
  user: string;
  schema: JsonSchema;
  maxOutputTokens?: number;
}

export interface LlmUsage {
  provider: string;
  model: string;
  inputTokens: number;
  outputTokens: number;
  costUsd: number;
  latencyMs: number;
}

export interface StructuredResult {
  data: unknown;
  usage: LlmUsage;
}

export interface LlmProvider {
  readonly name: string;
  structured(req: StructuredRequest): Promise<StructuredResult>;
}

export class LlmError extends Error {
  constructor(message: string, readonly usage?: LlmUsage) {
    super(message);
  }
}

type Fetch = typeof fetch;

/** Precio por millón de tokens (entrada, salida) en USD. */
const prices: Record<string, [number, number]> = {
  'gpt-6-luna': [0.1, 0.5],
  'gpt-6.1-terra': [1, 5],
  'gpt-6.2-sol': [2, 10],
};

export function estimateCost(model: string, input: number, output: number): number {
  const [pin, pout] = prices[model] ?? [0, 0];
  return Number(((input * pin + output * pout) / 1_000_000).toFixed(6));
}

/** OpenAI Responses API con salida estructurada estricta. */
export class OpenAiProvider implements LlmProvider {
  readonly name = 'openai';

  constructor(
    private readonly apiKey: string,
    readonly model: string,
    private readonly fetchFn: Fetch = fetch,
    private readonly now: () => number = Date.now,
  ) {}

  async structured(req: StructuredRequest): Promise<StructuredResult> {
    const started = this.now();
    const res = await this.fetchFn('https://api.openai.com/v1/responses', {
      method: 'POST',
      headers: { Authorization: `Bearer ${this.apiKey}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        model: this.model,
        input: [
          { role: 'system', content: req.system },
          { role: 'user', content: req.user },
        ],
        text: { format: { type: 'json_schema', name: req.name, schema: req.schema, strict: true } },
        max_output_tokens: req.maxOutputTokens ?? 4000,
        store: false,
      }),
    });
    const body = await res.json().catch(() => ({})) as OpenAiResponse;
    const usage: LlmUsage = {
      provider: this.name,
      model: this.model,
      inputTokens: body.usage?.input_tokens ?? 0,
      outputTokens: body.usage?.output_tokens ?? 0,
      costUsd: estimateCost(
        this.model,
        body.usage?.input_tokens ?? 0,
        body.usage?.output_tokens ?? 0,
      ),
      latencyMs: this.now() - started,
    };
    if (!res.ok) {
      throw new LlmError(`openai ${res.status}: ${body.error?.message ?? 'error'}`, usage);
    }
    const text = (body.output ?? [])
      .flatMap((o) => o.type === 'message' ? o.content ?? [] : [])
      .find((c) => c.type === 'output_text')?.text;
    if (!text) throw new LlmError('openai: empty or refused response', usage);
    try {
      return { data: JSON.parse(text), usage };
    } catch {
      throw new LlmError('openai: invalid json', usage);
    }
  }
}

interface OpenAiResponse {
  output?: { type: string; content?: { type: string; text?: string }[] }[];
  usage?: { input_tokens?: number; output_tokens?: number };
  error?: { message?: string };
}

/** Prueba cada proveedor en orden; si uno falla, sigue con el siguiente. */
export class FallbackProvider implements LlmProvider {
  readonly name: string;

  constructor(
    private readonly providers: LlmProvider[],
    private readonly onFailure: (e: unknown, provider: LlmProvider) => void = () => {},
  ) {
    this.name = providers.map((p) => p.name).join('>');
  }

  async structured(req: StructuredRequest): Promise<StructuredResult> {
    let last: unknown = new LlmError('no providers');
    for (const p of this.providers) {
      try {
        return await p.structured(req);
      } catch (e) {
        this.onFailure(e, p);
        last = e;
      }
    }
    throw last;
  }
}

/**
 * Arma la cadena de proveedores según los secretos disponibles.
 * `AI_PROVIDERS` fija el orden (por defecto "openai"). Devuelve null si ninguno está configurado.
 */
export function providersFromEnv(
  env: (key: string) => string | undefined,
  fetchFn: Fetch = fetch,
): LlmProvider | null {
  const order = (env('AI_PROVIDERS') ?? 'openai').split(',').map((s) => s.trim());
  const providers: LlmProvider[] = [];
  for (const name of order) {
    if (name === 'openai' && env('OPENAI_API_KEY')) {
      providers.push(
        new OpenAiProvider(env('OPENAI_API_KEY')!, env('OPENAI_MODEL') ?? 'gpt-6-luna', fetchFn),
      );
    }
  }
  if (providers.length === 0) return null;
  return providers.length === 1 ? providers[0] : new FallbackProvider(providers);
}

/** Quita datos sensibles antes de mandar texto a un proveedor externo. */
export function maskPii(text: string): string {
  return text
    .replace(/\b[A-ZÑ&]{3,4}\d{6}[A-Z0-9]{3}\b/gi, '[RFC]')
    .replace(/\b[A-Z]{4}\d{6}[HM][A-Z]{5}[A-Z0-9]\d\b/gi, '[CURP]')
    .replace(/[\w.+-]+@[\w-]+\.[\w.]+/g, '[correo]')
    .replace(/\d[\d\s-]{4,}\d/g, (m) => (m.replace(/\D/g, '').length >= 6 ? '#' : m));
}
