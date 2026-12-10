import { json, secretsMatch } from '../_shared/http.ts';
import type { PushSender } from './fcm.ts';
import { type Audience, type PendingAlert, plan } from './logic.ts';

/** Acceso a datos con la service role (no hay usuario: lo llama pg_cron). */
export interface Store {
  pending(limit: number): Promise<PendingAlert[]>;
  audience(householdIds: string[], userIds: string[]): Promise<Audience>;
  markPushed(ids: string[]): Promise<void>;
  dropTokens(tokens: string[]): Promise<void>;
}

export interface Deps {
  env: (key: string) => string | undefined;
  sender: () => PushSender | null;
  store: Store;
  now: () => Date;
}

export const batchLimit = 200;

/**
 * Manda por push las alertas nuevas (las de las últimas 24 h que aún no se
 * enviaron). La invoca pg_cron cada 5 minutos con el header x-dispatch-secret.
 * Responde { alerts, sent, deferred, failed }.
 */
export async function handle(req: Request, deps: Deps): Promise<Response> {
  if (req.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);
  const secret = deps.env('DISPATCH_ALERTS_SECRET');
  if (!secret || !secretsMatch(req.headers.get('x-dispatch-secret') ?? '', secret)) {
    return json({ error: 'unauthorized' }, 401);
  }

  const sender = deps.sender();
  if (!sender) return json({ error: 'push_not_configured' }, 503);

  try {
    const alerts = await deps.store.pending(batchLimit);
    if (alerts.length === 0) return json({ alerts: 0, sent: 0, deferred: 0, failed: 0 });

    const audience = await deps.store.audience(
      [...new Set(alerts.map((a) => a.householdId))],
      [...new Set(alerts.flatMap((a) => (a.userId ? [a.userId] : [])))],
    );

    const now = deps.now();
    const done: string[] = [];
    const dead = new Set<string>();
    let sent = 0;
    let deferred = 0;
    let failed = 0;

    for (const alert of alerts) {
      const delivery = plan(alert, audience, now);
      if (delivery.defer) {
        deferred++;
        continue;
      }
      for (const token of delivery.tokens) {
        if (dead.has(token)) continue;
        const result = await sender.send({
          token,
          title: alert.title,
          body: alert.body ?? '',
          data: { alert_id: alert.id, type: alert.type, household_id: alert.householdId },
        });
        if (result === 'sent') sent++;
        else if (result === 'invalid_token') dead.add(token);
        else failed++;
      }
      done.push(alert.id);
    }

    if (done.length > 0) await deps.store.markPushed(done);
    if (dead.size > 0) await deps.store.dropTokens([...dead]);
    return json({ alerts: alerts.length, sent, deferred, failed });
  } catch (e) {
    console.error('dispatch-alerts failed', e);
    return json({ error: 'dispatch_failed' }, 502);
  }
}
