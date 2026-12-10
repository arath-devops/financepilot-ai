import { createClient } from 'npm:@supabase/supabase-js@2';
import { providersFromEnv } from '../_shared/ai/llm.ts';
import { handle } from './handler.ts';

const url = Deno.env.get('SUPABASE_URL')!;

Deno.serve((req) =>
  handle(req, {
    llm: () => providersFromEnv((k) => Deno.env.get(k)),
    db: (authorization) => {
      const client = createClient(url, Deno.env.get('SUPABASE_ANON_KEY')!, {
        global: { headers: { Authorization: authorization } },
        auth: { persistSession: false },
      });
      return {
        userId: async () => (await client.auth.getUser()).data.user?.id ?? null,
        pending: async (householdId, limit) => {
          const { data, error } = await client.from('transactions')
            .select('id, description_raw, direction, amount, currency')
            .eq('household_id', householdId)
            .is('category_id', null)
            .is('category_source', null)
            .is('transfer_group', null)
            .order('posted_at', { ascending: false })
            .limit(limit);
          if (error) throw error;
          return (data ?? []).map((r) => ({
            id: r.id,
            description: r.description_raw,
            direction: r.direction,
            amount: Number(r.amount),
            currency: r.currency,
          }));
        },
        categories: async (householdId) => {
          const { data, error } = await client.from('categories')
            .select('slug, name, kind')
            .or(`household_id.is.null,household_id.eq.${householdId}`)
            .order('sort_order');
          if (error) throw error;
          return data ?? [];
        },
        apply: async (householdId, items) => {
          const { data, error } = await client.rpc('apply_ai_categories', {
            p_household: householdId,
            p_items: items,
          });
          if (error) throw error;
          return data;
        },
      };
    },
    logUsage: async ({ userId, householdId, usage, success }) => {
      const admin = createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
        auth: { persistSession: false },
      });
      const { error } = await admin.from('ai_usage').insert({
        user_id: userId,
        household_id: householdId,
        feature: 'categorize',
        provider: usage?.provider ?? 'unknown',
        model: usage?.model ?? 'unknown',
        input_tokens: usage?.inputTokens ?? 0,
        output_tokens: usage?.outputTokens ?? 0,
        cost_usd: usage?.costUsd ?? 0,
        latency_ms: usage?.latencyMs,
        success,
      });
      if (error) console.error('ai_usage insert failed', error);
    },
  })
);
