/** Una alerta pendiente de enviar por push. */
export interface PendingAlert {
  id: string;
  householdId: string;
  userId: string | null;
  type: string;
  title: string;
  body: string | null;
}

/** Preferencia de push de una persona para un tipo de alerta. */
export interface PushPref {
  userId: string;
  alertType: string;
  enabled: boolean;
  quietStart: string | null; // "22:00:00"
  quietEnd: string | null;
}

export interface Audience {
  members: Map<string, string[]>; // hogar -> personas
  prefs: PushPref[];
  timezones: Map<string, string>; // persona -> zona horaria
  devices: Map<string, string[]>; // persona -> tokens FCM
}

export interface Delivery {
  tokens: string[];
  /** Todos los destinatarios estaban en horas de silencio: reintentar después. */
  defer: boolean;
}

/** Minutos desde medianoche en la zona horaria de la persona. */
export function localMinutes(now: Date, timeZone: string): number {
  let parts: Intl.DateTimeFormatPart[];
  try {
    parts = new Intl.DateTimeFormat('en-GB', {
      timeZone,
      hour: '2-digit',
      minute: '2-digit',
      hourCycle: 'h23',
    }).formatToParts(now);
  } catch {
    return localMinutes(now, 'America/Mexico_City');
  }
  const get = (t: string) => Number(parts.find((p) => p.type === t)?.value ?? 0);
  return get('hour') * 60 + get('minute');
}

function toMinutes(time: string): number {
  const [h, m] = time.split(':').map(Number);
  return h * 60 + (m || 0);
}

/** ¿Está la hora local dentro del rango de silencio? Admite rangos que cruzan la medianoche. */
export function inQuietHours(minutes: number, start: string | null, end: string | null): boolean {
  if (!start || !end) return false;
  const s = toMinutes(start);
  const e = toMinutes(end);
  if (s === e) return false;
  return s < e ? minutes >= s && minutes < e : minutes >= s || minutes < e;
}

/**
 * Decide a qué dispositivos va una alerta. Una alerta personal va sólo a su
 * dueño; una del hogar, a todos los miembros. Sin preferencia guardada el
 * push está activo.
 */
export function plan(alert: PendingAlert, audience: Audience, now: Date): Delivery {
  const people = alert.userId ? [alert.userId] : audience.members.get(alert.householdId) ?? [];
  const tokens: string[] = [];
  let quiet = 0;
  let eligible = 0;
  for (const person of people) {
    const pref = audience.prefs.find((p) => p.userId === person && p.alertType === alert.type);
    if (pref && !pref.enabled) continue;
    eligible++;
    const tz = audience.timezones.get(person) ?? 'America/Mexico_City';
    if (pref && inQuietHours(localMinutes(now, tz), pref.quietStart, pref.quietEnd)) {
      quiet++;
      continue;
    }
    tokens.push(...(audience.devices.get(person) ?? []));
  }
  return { tokens: [...new Set(tokens)], defer: eligible > 0 && quiet === eligible };
}
