import { type JsonSchema, maskPii, type StructuredRequest } from '../_shared/ai/llm.ts';

export interface PendingTx {
  id: string;
  description: string;
  direction: 'income' | 'expense' | 'transfer';
  amount: number;
  currency: string;
}

export interface CategoryOption {
  slug: string;
  name: string;
  kind: 'income' | 'expense' | 'transfer';
}

export interface AiItem {
  id: string;
  slug: string;
  confidence: number;
}

/** Tamaño de lote recomendado en el diseño (sección 9.1). */
export const batchSize = 50;

const schema: JsonSchema = {
  type: 'object',
  properties: {
    items: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          ref: { type: 'integer' },
          category_slug: { type: 'string' },
          confidence: { type: 'number' },
        },
        required: ['ref', 'category_slug', 'confidence'],
        additionalProperties: false,
      },
    },
  },
  required: ['items'],
  additionalProperties: false,
};

/**
 * Arma la petición. Los movimientos van numerados (sin ids internos) y con la
 * descripción enmascarada; el modelo sólo puede elegir slugs de la lista.
 */
export function buildRequest(txs: PendingTx[], categories: CategoryOption[]): StructuredRequest {
  const list = categories.map((c) => `- ${c.slug}: ${c.name} (${c.kind})`).join('\n');
  const rows = txs.map((t, i) =>
    `${i}\t${t.direction}\t${t.amount.toFixed(2)} ${t.currency}\t${maskPii(t.description)}`
  ).join('\n');
  return {
    name: 'categorized_transactions',
    system: [
      'Clasificas movimientos bancarios de hogares en México.',
      'Para cada movimiento elige exactamente un slug de la lista de categorías.',
      'Un ingreso (income) sólo puede ir a una categoría de tipo income o transfer;',
      'un gasto (expense) sólo a una de tipo expense o transfer.',
      'confidence va de 0 a 1: usa menos de 0.6 cuando la descripción no deja claro el comercio.',
      'Responde un elemento por cada movimiento, usando su número en ref.',
      '',
      'Categorías:',
      list,
    ].join('\n'),
    user: `Movimientos (ref, tipo, monto, descripción):\n${rows}`,
    schema,
    maxOutputTokens: 60 * txs.length + 200,
  };
}

/** Valida la respuesta del modelo: refs existentes, slugs válidos y del tipo correcto. */
export function parseResult(
  data: unknown,
  txs: PendingTx[],
  categories: CategoryOption[],
): AiItem[] {
  const bySlug = new Map(categories.map((c) => [c.slug, c]));
  const raw = (data as { items?: unknown })?.items;
  if (!Array.isArray(raw)) return [];
  const seen = new Set<number>();
  const out: AiItem[] = [];
  for (const item of raw) {
    const { ref, category_slug: slug, confidence } = (item ?? {}) as Record<string, unknown>;
    if (typeof ref !== 'number' || !Number.isInteger(ref) || ref < 0 || ref >= txs.length) continue;
    if (seen.has(ref)) continue;
    seen.add(ref);
    const tx = txs[ref];
    const category = typeof slug === 'string' ? bySlug.get(slug) : undefined;
    const fits = category &&
      (category.kind === tx.direction || category.kind === 'transfer');
    const conf = typeof confidence === 'number' && Number.isFinite(confidence)
      ? Math.min(Math.max(confidence, 0), 1)
      : 0;
    // Si propone algo que no existe o no cuadra con el tipo, queda por revisar.
    out.push({ id: tx.id, slug: fits ? category.slug : '', confidence: fits ? conf : 0 });
  }
  return out;
}
