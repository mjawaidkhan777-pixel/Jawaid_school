// Prints fresh secrets for .env. Keep CARD_SIGNING_KEY_B64 secret: anyone holding it can mint ID cards.
import { randomBytes } from 'node:crypto';
import { generateCardKeys } from '../lib/cardToken.js';

const { privatePem } = generateCardKeys();
console.log(`JWT_SECRET=${randomBytes(32).toString('base64url')}`);
console.log(`PAYMENT_WEBHOOK_SECRET=${randomBytes(32).toString('base64url')}`);
console.log(`CARD_SIGNING_KEY_B64=${Buffer.from(privatePem).toString('base64')}`);
