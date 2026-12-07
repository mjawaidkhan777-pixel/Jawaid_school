import { describe, expect, it } from 'vitest';
import { randomUUID } from 'node:crypto';
import { generateCardKeys, loadCardKeys, signCardToken, verifyCardToken } from '../src/lib/cardToken.js';

const keys = loadCardKeys(generateCardKeys().privatePem);
const other = loadCardKeys(generateCardKeys().privatePem);

describe('QR card tokens', () => {
  it('round-trips a valid card', () => {
    const id = randomUUID();
    const token = signCardToken(id, keys);
    expect(token.startsWith(`SC1.${id}.`)).toBe(true);
    expect(verifyCardToken(token, keys.publicKey)).toBe(id);
  });

  it('rejects a token whose card id was changed', () => {
    const token = signCardToken(randomUUID(), keys);
    const [p, , sig] = token.split('.');
    expect(verifyCardToken(`${p}.${randomUUID()}.${sig}`, keys.publicKey)).toBeNull();
  });

  it('rejects a card signed by a different key (forged card)', () => {
    expect(verifyCardToken(signCardToken(randomUUID(), other), keys.publicKey)).toBeNull();
  });

  it('rejects garbage and a plain roll number', () => {
    expect(verifyCardToken('A-1001', keys.publicKey)).toBeNull();
    expect(verifyCardToken('SC1.not-a-uuid.abc', keys.publicKey)).toBeNull();
    expect(verifyCardToken('', keys.publicKey)).toBeNull();
  });

  it('fits comfortably in a QR code', () => {
    expect(signCardToken(randomUUID(), keys).length).toBeLessThan(140);
  });
});
