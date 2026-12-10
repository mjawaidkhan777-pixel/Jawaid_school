import { createHmac, timingSafeEqual } from 'node:crypto';

/**
 * Short-lived signed links (e.g. "open this report card PDF"), for apps that hand a URL to the
 * phone's browser or PDF viewer, which cannot send the sign-in token.
 *
 * Signed with a key derived from the JWT secret and a purpose, so a link token is never accepted
 * as a sign-in token and a token made for one purpose is refused for another.
 */
const b64 = (b: Buffer | string) => Buffer.from(b).toString('base64url');

function key(secret: string, purpose: string) {
  return createHmac('sha256', secret).update(`link:${purpose}`).digest();
}

export function signLink(secret: string, purpose: string, data: Record<string, unknown>, ttlSeconds: number): string {
  const body = b64(JSON.stringify({ ...data, exp: Math.floor(Date.now() / 1000) + ttlSeconds }));
  const sig = b64(createHmac('sha256', key(secret, purpose)).update(body).digest());
  return `${body}.${sig}`;
}

/** The data in a link token, or null if it is forged, for another purpose, or expired. */
export function verifyLink<T extends Record<string, unknown>>(secret: string, purpose: string, token: string): T | null {
  const [body, sig] = token.split('.');
  if (!body || !sig) return null;
  const want = createHmac('sha256', key(secret, purpose)).update(body).digest();
  const got = Buffer.from(sig, 'base64url');
  if (got.length !== want.length || !timingSafeEqual(got, want)) return null;
  try {
    const data = JSON.parse(Buffer.from(body, 'base64url').toString()) as T & { exp: number };
    return data.exp > Date.now() / 1000 ? data : null;
  } catch {
    return null;
  }
}
