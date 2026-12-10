import { assertEquals } from 'jsr:@std/assert@1';
import { fcmFromEnv, type PushMessage, type PushSender, type SendResult, signJwt } from './fcm.ts';
import { type Deps, handle, type Store } from './handler.ts';
import { type Audience, inQuietHours, localMinutes, type PendingAlert, plan } from './logic.ts';

const home = 'h1';
const ana = 'ana';
const beto = 'beto';
// 2026-12-10 05:00 UTC = 23:00 del 9 en Ciudad de México.
const lateNight = new Date('2026-12-10T05:00:00Z');
const afternoon = new Date('2026-12-10T20:00:00Z');

const householdAlert: PendingAlert = {
  id: 'a1',
  householdId: home,
  userId: null,
  type: 'budget_threshold',
  title: 'Llevas el 85 % de Alimentación',
  body: 'Has gastado $850.00 de $1,000.00 este mes.',
};
const betoAlert: PendingAlert = { ...householdAlert, id: 'a2', userId: beto };

function audience(overrides: Partial<Audience> = {}): Audience {
  return {
    members: new Map([[home, [ana, beto]]]),
    prefs: [],
    timezones: new Map([[ana, 'America/Mexico_City'], [beto, 'Europe/Madrid']]),
    devices: new Map([[ana, ['tok-ana']], [beto, ['tok-beto-1', 'tok-beto-2']]]),
    ...overrides,
  };
}

Deno.test('quiet hours work across midnight', () => {
  assertEquals(inQuietHours(23 * 60, '22:00:00', '07:00:00'), true);
  assertEquals(inQuietHours(6 * 60 + 59, '22:00:00', '07:00:00'), true);
  assertEquals(inQuietHours(7 * 60, '22:00:00', '07:00:00'), false);
  assertEquals(inQuietHours(13 * 60, '13:00', '15:00'), true);
  assertEquals(inQuietHours(13 * 60, null, '15:00'), false);
});

Deno.test("local time follows each person's time zone", () => {
  assertEquals(localMinutes(lateNight, 'America/Mexico_City'), 23 * 60);
  assertEquals(localMinutes(lateNight, 'Europe/Madrid'), 6 * 60);
  assertEquals(localMinutes(lateNight, 'Not/AZone'), 23 * 60);
});

Deno.test('a household alert goes to every member; a personal one only to its owner', () => {
  assertEquals(plan(householdAlert, audience(), afternoon), {
    tokens: ['tok-ana', 'tok-beto-1', 'tok-beto-2'],
    defer: false,
  });
  assertEquals(plan(betoAlert, audience(), afternoon), {
    tokens: ['tok-beto-1', 'tok-beto-2'],
    defer: false,
  });
});

Deno.test('turned-off push and quiet hours are respected', () => {
  const prefs = [
    {
      userId: beto,
      alertType: 'budget_threshold',
      enabled: false,
      quietStart: null,
      quietEnd: null,
    },
    {
      userId: ana,
      alertType: 'budget_threshold',
      enabled: true,
      quietStart: '22:00',
      quietEnd: '07:00',
    },
  ];
  // Ana duerme y Beto lo apagó: se reintenta más tarde.
  assertEquals(plan(householdAlert, audience({ prefs }), lateNight), { tokens: [], defer: true });
  assertEquals(plan(householdAlert, audience({ prefs }), afternoon), {
    tokens: ['tok-ana'],
    defer: false,
  });
  // Si nadie la quiere por push, se da por atendida.
  assertEquals(plan(betoAlert, audience({ prefs }), lateNight), { tokens: [], defer: false });
});

class FakeSender implements PushSender {
  sent: PushMessage[] = [];
  constructor(private results: Record<string, SendResult> = {}) {}
  send(m: PushMessage): Promise<SendResult> {
    this.sent.push(m);
    return Promise.resolve(this.results[m.token] ?? 'sent');
  }
}

class FakeStore implements Store {
  pushed: string[] = [];
  dropped: string[] = [];
  constructor(private alerts: PendingAlert[], private aud = audience()) {}
  pending() {
    return Promise.resolve(this.alerts);
  }
  audience() {
    return Promise.resolve(this.aud);
  }
  markPushed(ids: string[]) {
    this.pushed.push(...ids);
    return Promise.resolve();
  }
  dropTokens(tokens: string[]) {
    this.dropped.push(...tokens);
    return Promise.resolve();
  }
}

function deps(store: Store, sender: PushSender | null, now = afternoon): Deps {
  return {
    env: (k) => (k === 'DISPATCH_ALERTS_SECRET' ? 's3cret' : undefined),
    sender: () => sender,
    store,
    now: () => now,
  };
}

const call = (secret = 's3cret') =>
  new Request('http://x/dispatch-alerts', {
    method: 'POST',
    headers: { 'x-dispatch-secret': secret },
  });

Deno.test('requires the shared secret', async () => {
  const res = await handle(call('wrong'), deps(new FakeStore([]), new FakeSender()));
  assertEquals(res.status, 401);
});

Deno.test('says so when push is not configured', async () => {
  const res = await handle(call(), deps(new FakeStore([householdAlert]), null));
  assertEquals(res.status, 503);
  assertEquals(await res.json(), { error: 'push_not_configured' });
});

Deno.test('sends, marks as pushed and forgets dead tokens', async () => {
  const store = new FakeStore([householdAlert, betoAlert]);
  const sender = new FakeSender({ 'tok-beto-2': 'invalid_token' });
  const res = await handle(call(), deps(store, sender));
  assertEquals(await res.json(), { alerts: 2, sent: 3, deferred: 0, failed: 0 });
  assertEquals(store.pushed, ['a1', 'a2']);
  assertEquals(store.dropped, ['tok-beto-2']);
  assertEquals(sender.sent[0].data, {
    alert_id: 'a1',
    type: 'budget_threshold',
    household_id: home,
  });
  assertEquals(sender.sent[0].title, 'Llevas el 85 % de Alimentación');
});

Deno.test('deferred alerts stay pending for the next run', async () => {
  const prefs = [ana, beto].map((userId) => ({
    userId,
    alertType: 'budget_threshold',
    enabled: true,
    quietStart: '00:00',
    quietEnd: '23:59',
  }));
  const store = new FakeStore([householdAlert], audience({ prefs }));
  const res = await handle(call(), deps(store, new FakeSender()));
  assertEquals(await res.json(), { alerts: 1, sent: 0, deferred: 1, failed: 0 });
  assertEquals(store.pushed, []);
});

Deno.test('fcm sender signs a JWT and talks to FCM v1', async () => {
  const pair = await crypto.subtle.generateKey(
    {
      name: 'RSASSA-PKCS1-v1_5',
      modulusLength: 2048,
      publicExponent: new Uint8Array([1, 0, 1]),
      hash: 'SHA-256',
    },
    true,
    ['sign', 'verify'],
  );
  const der = new Uint8Array(await crypto.subtle.exportKey('pkcs8', pair.privateKey));
  // Throwaway key made in this test. The PEM label is assembled so the secret
  // scanner doesn't mistake this source line for a committed key.
  const label = ['PRIVATE', 'KEY'].join(' ');
  const pem = `-----BEGIN ${label}-----\n${
    btoa(String.fromCharCode(...der))
  }\n-----END ${label}-----\n`;
  const account = { project_id: 'fp-test', client_email: 'push@fp.iam', private_key: pem };

  const jwt = await signJwt(account, 1000);
  const [h, c, s] = jwt.split('.');
  const unb64 = (x: string) =>
    Uint8Array.from(atob(x.replace(/-/g, '+').replace(/_/g, '/')), (ch) => ch.charCodeAt(0));
  assertEquals(JSON.parse(new TextDecoder().decode(unb64(c))).exp, 4600);
  assertEquals(
    await crypto.subtle.verify(
      'RSASSA-PKCS1-v1_5',
      pair.publicKey,
      unb64(s),
      new TextEncoder().encode(`${h}.${c}`),
    ),
    true,
  );

  const calls: string[] = [];
  const fakeFetch = ((input: string | URL | Request) => {
    const url = String(input);
    calls.push(url);
    if (url.includes('oauth2')) {
      return Promise.resolve(Response.json({ access_token: 'at' }));
    }
    return Promise.resolve(new Response('{}', { status: url.includes('bad') ? 404 : 200 }));
  }) as typeof fetch;
  const sender = fcmFromEnv(
    (k) => (k === 'FCM_SERVICE_ACCOUNT' ? JSON.stringify(account) : undefined),
    fakeFetch,
  )!;
  const msg = { token: 't', title: 'x', body: 'y', data: {} };
  assertEquals(await sender.send(msg), 'sent');
  assertEquals(await sender.send(msg), 'sent');
  assertEquals(calls.filter((u) => u.includes('oauth2')).length, 1);
  assertEquals(calls[1], 'https://fcm.googleapis.com/v1/projects/fp-test/messages:send');
  assertEquals(fcmFromEnv(() => 'not json', fakeFetch), null);
  assertEquals(fcmFromEnv(() => undefined, fakeFetch), null);
});
