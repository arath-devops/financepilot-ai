import { createClient } from 'npm:@supabase/supabase-js@2';
import { providersFromEnv } from '../_shared/ai/llm.ts';
import { handle } from './handler.ts';

const url = Deno.env.get('SUPABASE_URL')!;

function check<T>({ data, error }: { data: T; error: unknown }): T {
  if (error) throw error;
  return data;
}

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
        history: async (conversationId, limit) => {
          const found = check(
            await client.from('chat_conversations').select('id').eq('id', conversationId),
          );
          if (!found?.length) return null;
          const rows = check(
            await client.from('chat_messages').select('role, content')
              .eq('conversation_id', conversationId)
              .in('role', ['user', 'assistant'])
              .order('created_at', { ascending: false })
              .limit(limit),
          ) ?? [];
          return rows.reverse();
        },
        context: async (householdId) => {
          const today = new Date().toISOString().slice(0, 10);
          const monthStart = `${today.slice(0, 8)}01`;
          // shortcut: resumen fijo en el prompt (sin tool calling); si crece, pasar a herramientas.
          const [dash, budgets, subs, debts, goals, score, forecasts] = await Promise.all([
            client.rpc('dashboard', { p_household: householdId, p_from: monthStart, p_to: today }),
            client.rpc('budget_status', { p_household: householdId }),
            client.from('subscriptions')
              .select('name, amount, currency, frequency, annual_cost, next_charge_date')
              .eq('household_id', householdId).eq('status', 'active')
              .order('annual_cost', { ascending: false }).limit(15),
            client.from('debts')
              .select('name, type, currency, balance, annual_rate, minimum_payment, due_day')
              .eq('household_id', householdId).is('paid_off_at', null),
            client.from('v_goals')
              .select('name, currency, target_amount, current_amount, progress, estimated_date')
              .eq('household_id', householdId).is('completed_at', null),
            client.from('financial_scores').select('computed_on, score, components')
              .eq('household_id', householdId).is('user_id', null)
              .order('computed_on', { ascending: false }).limit(1),
            client.from('forecasts').select('horizon_days, series, negative_on')
              .eq('household_id', householdId).eq('scenario', 'probable'),
          ]);
          const d = check(dash) as Record<string, unknown>;
          return {
            today,
            currency: d.currency,
            this_month: d.kpis,
            by_category: d.by_category,
            last_12_months: d.monthly,
            budgets: (check(budgets) as Record<string, unknown>[] ?? []).map((b) => ({
              name: b.name,
              amount: b.amount,
              spent: b.spent,
              remaining: b.remaining,
              status: b.status,
            })),
            subscriptions: check(subs),
            debts: check(debts),
            goals: check(goals),
            score: check(score)?.[0] ?? null,
            forecast: (check(forecasts) ?? []).map((f) => ({
              days: f.horizon_days,
              end_balance: (f.series as { balance: number }[]).at(-1)?.balance ?? null,
              negative_on: f.negative_on,
            })),
          };
        },
        save: async (householdId, userId, conversationId, question, answer) => {
          let id = conversationId;
          if (id) {
            check(
              await client.from('chat_conversations')
                .update({ updated_at: new Date().toISOString() }).eq('id', id),
            );
          } else {
            const title = question.slice(0, 80);
            const row = { household_id: householdId, user_id: userId, title };
            id = check(
              await client.from('chat_conversations').insert(row).select('id').single(),
            )!.id as string;
          }
          check(
            await client.from('chat_messages').insert([
              { conversation_id: id, role: 'user', content: question },
              { conversation_id: id, role: 'assistant', content: answer },
            ]),
          );
          return id;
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
        feature: 'copilot',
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
