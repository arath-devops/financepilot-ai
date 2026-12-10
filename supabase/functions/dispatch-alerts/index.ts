import { createClient } from 'npm:@supabase/supabase-js@2';
import { fcmFromEnv } from './fcm.ts';
import { handle } from './handler.ts';
import type { Audience } from './logic.ts';

const supabase = createClient(
  Deno.env.get('SUPABASE_URL')!,
  Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
  { auth: { persistSession: false } },
);

function group<T>(rows: T[], key: (r: T) => string, value: (r: T) => string) {
  const map = new Map<string, string[]>();
  for (const r of rows) map.set(key(r), [...(map.get(key(r)) ?? []), value(r)]);
  return map;
}

Deno.serve((req) =>
  handle(req, {
    env: (k) => Deno.env.get(k),
    sender: () => fcmFromEnv((k) => Deno.env.get(k), fetch),
    now: () => new Date(),
    store: {
      pending: async (limit) => {
        const { data, error } = await supabase.from('alerts')
          .select('id, household_id, user_id, type, title, body')
          .is('pushed_at', null)
          .gte('created_at', new Date(Date.now() - 24 * 3600 * 1000).toISOString())
          .order('created_at')
          .limit(limit);
        if (error) throw error;
        return (data ?? []).map((r) => ({
          id: r.id,
          householdId: r.household_id,
          userId: r.user_id,
          type: r.type,
          title: r.title,
          body: r.body,
        }));
      },
      audience: async (householdIds, userIds): Promise<Audience> => {
        const members = await supabase.from('household_members')
          .select('household_id, user_id').in('household_id', householdIds);
        if (members.error) throw members.error;
        const people = [...new Set([...userIds, ...(members.data ?? []).map((m) => m.user_id)])];
        const [prefs, profiles, devices] = await Promise.all([
          supabase.from('notification_preferences')
            .select('user_id, alert_type, enabled, quiet_hours_start, quiet_hours_end')
            .eq('channel', 'push').in('user_id', people),
          supabase.from('profiles').select('id, timezone').in('id', people),
          supabase.from('user_devices').select('user_id, fcm_token').in('user_id', people),
        ]);
        if (prefs.error) throw prefs.error;
        if (profiles.error) throw profiles.error;
        if (devices.error) throw devices.error;
        return {
          members: group(members.data ?? [], (m) => m.household_id, (m) => m.user_id),
          prefs: (prefs.data ?? []).map((p) => ({
            userId: p.user_id,
            alertType: p.alert_type,
            enabled: p.enabled,
            quietStart: p.quiet_hours_start,
            quietEnd: p.quiet_hours_end,
          })),
          timezones: new Map((profiles.data ?? []).map((p) => [p.id, p.timezone])),
          devices: group(devices.data ?? [], (d) => d.user_id, (d) => d.fcm_token),
        };
      },
      markPushed: async (ids) => {
        const { error } = await supabase.from('alerts')
          .update({ pushed_at: new Date().toISOString() }).in('id', ids);
        if (error) throw error;
      },
      dropTokens: async (tokens) => {
        const { error } = await supabase.from('user_devices').delete().in('fcm_token', tokens);
        if (error) throw error;
      },
    },
  })
);
