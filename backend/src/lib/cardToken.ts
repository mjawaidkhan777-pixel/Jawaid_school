/**
 * QR student-card tokens.
 *
 * Format:  SC1.<cardId>.<signature>
 *   cardId     UUID of the id_cards row
 *   signature  base64url Ed25519 signature over "SC1.<cardId>"
 *
 * Ed25519 (asymmetric) is used on purpose: scanners at the gate, canteen or on the bus
 * only receive the PUBLIC key, so they can verify cards offline but can never mint one.
 * A lost card is handled by revoking it in the database (status = 'revoked');
 * online scanners reject it immediately and offline scanners get a revocation list on sync.
 */
import { createPrivateKey, createPublicKey, generateKeyPairSync, sign, verify, KeyObject } from 'node:crypto';

const PREFIX = 'SC1';
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export interface CardKeys {
  privateKey: KeyObject;
  publicKey: KeyObject;
}

export function generateCardKeys(): { privatePem: string; publicPem: string } {
  const { privateKey, publicKey } = generateKeyPairSync('ed25519');
  return {
    privatePem: privateKey.export({ type: 'pkcs8', format: 'pem' }).toString(),
    publicPem: publicKey.export({ type: 'spki', format: 'pem' }).toString(),
  };
}

export function loadCardKeys(privatePem: string): CardKeys {
  const privateKey = createPrivateKey(privatePem);
  return { privateKey, publicKey: createPublicKey(privateKey) };
}

export function signCardToken(cardId: string, keys: CardKeys): string {
  if (!UUID_RE.test(cardId)) throw new Error('invalid card id');
  const payload = `${PREFIX}.${cardId}`;
  const sig = sign(null, Buffer.from(payload), keys.privateKey).toString('base64url');
  return `${payload}.${sig}`;
}

/** Returns the card id if the signature is valid, otherwise null. Does NOT check revocation. */
export function verifyCardToken(token: string, publicKey: KeyObject): string | null {
  const parts = token.trim().split('.');
  if (parts.length !== 3 || parts[0] !== PREFIX || !UUID_RE.test(parts[1])) return null;
  const payload = `${parts[0]}.${parts[1]}`;
  try {
    const ok = verify(null, Buffer.from(payload), publicKey, Buffer.from(parts[2], 'base64url'));
    return ok ? parts[1].toLowerCase() : null;
  } catch {
    return null;
  }
}
