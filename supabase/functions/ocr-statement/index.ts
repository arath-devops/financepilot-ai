import { createClient } from 'npm:@supabase/supabase-js@2';
import { analyzeLayout } from './azure.ts';
import { handle } from './handler.ts';

Deno.serve((req) =>
  handle(req, {
    env: (k) => Deno.env.get(k),
    download: async (authorization, path) => {
      const client = createClient(
        Deno.env.get('SUPABASE_URL')!,
        Deno.env.get('SUPABASE_ANON_KEY')!,
        { global: { headers: { Authorization: authorization } }, auth: { persistSession: false } },
      );
      const { data, error } = await client.storage.from('statements').download(path);
      if (error || !data) return null;
      return new Uint8Array(await data.arrayBuffer());
    },
    analyze: (cfg, bytes) => analyzeLayout(fetch, cfg, bytes),
  })
);
