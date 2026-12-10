/**
 * Envío con Firebase Cloud Messaging (API HTTP v1).
 * Se autentica con una cuenta de servicio de Google: firma un JWT RS256 y lo
 * cambia por un token de acceso de una hora.
 */

export interface PushMessage {
  token: string;
  title: string;
  body: string;
  data: Record<string, string>;
}

export type SendResult = 'sent' | 'invalid_token' | 'failed';

export interface PushSender {
  send(message: PushMessage): Promise<SendResult>;
}

interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
}

const scope = 'https://www.googleapis.com/auth/firebase.messaging';
const tokenUrl = 'https://oauth2.googleapis.com/token';

function b64url(data: Uint8Array | string): string {
  const bytes = typeof data === 'string' ? new TextEncoder().encode(data) : data;
  let bin = '';
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

async function importKey(pem: string): Promise<CryptoKey> {
  const body = pem.replace(/-----[^-]+-----/g, '').replace(/\s+/g, '');
  const der = Uint8Array.from(atob(body), (c) => c.charCodeAt(0));
  return await crypto.subtle.importKey(
    'pkcs8',
    der,
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  );
}

export async function signJwt(account: ServiceAccount, nowSeconds: number): Promise<string> {
  const header = b64url(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claims = b64url(JSON.stringify({
    iss: account.client_email,
    scope,
    aud: tokenUrl,
    iat: nowSeconds,
    exp: nowSeconds + 3600,
  }));
  const key = await importKey(account.private_key);
  const signature = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5',
    key,
    new TextEncoder().encode(`${header}.${claims}`),
  );
  return `${header}.${claims}.${b64url(new Uint8Array(signature))}`;
}

/** Lee FCM_SERVICE_ACCOUNT (el JSON de la cuenta de servicio). null si falta o no es válido. */
export function fcmFromEnv(
  env: (k: string) => string | undefined,
  f: typeof fetch,
): PushSender | null {
  const raw = env('FCM_SERVICE_ACCOUNT');
  if (!raw) return null;
  let account: ServiceAccount;
  try {
    account = JSON.parse(raw);
  } catch {
    console.error('FCM_SERVICE_ACCOUNT is not valid JSON');
    return null;
  }
  if (!account.project_id || !account.client_email || !account.private_key) return null;

  let accessToken: Promise<string> | null = null;
  const token = () =>
    accessToken ??= (async () => {
      const assertion = await signJwt(account, Math.floor(Date.now() / 1000));
      const res = await f(tokenUrl, {
        method: 'POST',
        headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
        body: new URLSearchParams({
          grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
          assertion,
        }),
      });
      if (!res.ok) throw new Error('google oauth http ' + res.status);
      return (await res.json() as { access_token: string }).access_token;
    })();

  return {
    async send(message) {
      const res = await f(
        `https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`,
        {
          method: 'POST',
          headers: {
            'Authorization': `Bearer ${await token()}`,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            message: {
              token: message.token,
              notification: { title: message.title, body: message.body },
              data: message.data,
            },
          }),
        },
      );
      if (res.ok) return 'sent';
      // 404 UNREGISTERED: la app se desinstaló o el token caducó.
      if (res.status === 404) return 'invalid_token';
      console.error('fcm send failed', res.status, await res.text());
      return 'failed';
    },
  };
}
