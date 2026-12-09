import { createClient } from 'npm:@supabase/supabase-js@2';
import { handle } from './handler.ts';

const supabase = createClient(
  Deno.env.get('SUPABASE_URL')!,
  Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
  { auth: { persistSession: false } },
);

Deno.serve((req) =>
  handle(req, {
    env: (k) => Deno.env.get(k),
    fetch,
    upsert: async (rows) => {
      const { error } = await supabase.from('fx_rates').upsert(rows, {
        onConflict: 'rate_date,base,quote',
      });
      if (error) throw error;
    },
  })
);
