import 'dotenv/config';
import { loadCardKeys, type CardKeys } from './lib/cardToken.js';

function required(name: string): string {
  const v = process.env[name];
  if (!v) throw new Error(`Missing required environment variable ${name}`);
  return v;
}

export interface AppConfig {
  databaseUrl: string;
  jwtSecret: string;
  cardKeys: CardKeys;
  /** Shared secret used to verify payment-gateway webhooks (HMAC-SHA256 of the raw body). */
  paymentWebhookSecret: string;
  port: number;
}

export function loadConfig(): AppConfig {
  return {
    databaseUrl: required('DATABASE_URL'),
    jwtSecret: required('JWT_SECRET'),
    cardKeys: loadCardKeys(Buffer.from(required('CARD_SIGNING_KEY_B64'), 'base64').toString('utf8')),
    paymentWebhookSecret: required('PAYMENT_WEBHOOK_SECRET'),
    port: Number(process.env.PORT ?? 3000),
  };
}
