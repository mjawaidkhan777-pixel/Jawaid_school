import type { FastifyInstance } from 'fastify';
import { randomBytes } from 'node:crypto';
import { z } from 'zod';
import { verifyCardToken } from '../lib/cardToken.js';
import { hashSecret } from '../lib/password.js';
import { audit } from '../lib/events.js';
import { HttpError } from '../lib/errors.js';
import { voucherQrPayload } from './billing.js';
import { getWallet, purchase, ensureWallet, PurchaseDeclined } from '../domain/wallet.js';

const money = z.number().int().nonnegative();

const Cart = z.object({
  cardToken: z.string().min(10),
  items: z.array(z.object({ itemId: z.uuid(), qty: z.number().int().min(1).max(50) })).min(1).max(30),
  pin: z.string().regex(/^\d{4,6}$/).optional(),
  clientTxnId: z.string().min(8).max(100),
  deviceId: z.string().max(100).optional(),
});

export default async function walletRoutes(app: FastifyInstance) {
  const parentOrStaff = { preHandler: app.requireRole('parent', 'admin', 'accountant') };
  const pos = { preHandler: app.requireRole('canteen', 'admin') };

  app.get('/wallets/:studentId', parentOrStaff, async (req) => {
    const { studentId } = z.object({ studentId: z.uuid() }).parse(req.params);
    await app.assertStudentAccess(req.user, studentId);
    return getWallet(app.db, req.user.schoolId, studentId);
  });

  /** Parent controls: daily limit, PIN, blocked categories / items. */
  app.put('/wallets/:studentId/controls', { preHandler: app.requireRole('parent', 'admin') }, async (req) => {
    const { studentId } = z.object({ studentId: z.uuid() }).parse(req.params);
    const b = z.object({
      dailyLimitMinor: money.nullable().optional(),
      pin: z.string().regex(/^\d{4,6}$/).nullable().optional(),
      pinThresholdMinor: money.nullable().optional(),
      blockedCategories: z.array(z.string()).optional(),
      blockedItemIds: z.array(z.uuid()).optional(),
    }).parse(req.body);
    await app.assertStudentAccess(req.user, studentId);
    await ensureWallet(app.db, req.user.schoolId, studentId);

    const sets: string[] = [];
    const vals: unknown[] = [studentId];
    const set = (col: string, v: unknown) => {
      vals.push(v);
      sets.push(`${col} = $${vals.length}`);
    };
    if (b.dailyLimitMinor !== undefined) set('daily_limit_minor', b.dailyLimitMinor);
    if (b.pin !== undefined) set('pin_hash', b.pin === null ? null : await hashSecret(b.pin));
    if (b.pinThresholdMinor !== undefined) set('pin_threshold_minor', b.pinThresholdMinor);
    if (b.blockedCategories !== undefined) set('blocked_categories', b.blockedCategories);
    if (b.blockedItemIds !== undefined) set('blocked_item_ids', b.blockedItemIds);
    if (sets.length) {
      await app.db.query(`UPDATE wallets SET ${sets.join(', ')}, updated_at = now() WHERE student_id = $1`, vals);
      await audit(app.db, {
        schoolId: req.user.schoolId, actorId: req.user.sub, action: 'wallet.controls', entity: 'wallets', entityId: studentId,
        after: { ...b, pin: b.pin === undefined ? undefined : b.pin === null ? 'cleared' : 'set' },
      });
    }
    return getWallet(app.db, req.user.schoolId, studentId);
  });

  /**
   * Starts a top-up. Returns a reference the payment gateway carries; the wallet is
   * credited only when the gateway's signed webhook confirms payment.
   */
  app.post('/wallets/:studentId/topups', { preHandler: app.requireRole('parent', 'admin') }, async (req, reply) => {
    const { studentId } = z.object({ studentId: z.uuid() }).parse(req.params);
    const { amountMinor } = z.object({ amountMinor: z.number().int().min(10_000).max(10_000_000) }).parse(req.body); // Rs 100 – Rs 100,000
    await app.assertStudentAccess(req.user, studentId);
    const reference = `TOP-${randomBytes(6).toString('hex').toUpperCase()}`;
    const { rows } = await app.db.query(
      `INSERT INTO wallet_topups (school_id, student_id, reference, amount_minor, requested_by)
       VALUES ($1,$2,$3,$4,$5) RETURNING id, reference, amount_minor, status`,
      [req.user.schoolId, studentId, reference, amountMinor, req.user.sub],
    );
    return reply.status(201).send({
      ...rows[0],
      checkoutUrl: voucherQrPayload(reference, amountMinor),
      demoPayments: process.env.ALLOW_DEMO_PAYMENTS === 'true',
    });
  });

  // ------------------------------------------------------------ canteen POS
  app.get('/pos/items', pos, async (req) => {
    const { rows } = await app.db.query(
      'SELECT id, name, category, price_minor, allergens FROM pos_items WHERE school_id = $1 AND is_active ORDER BY category, name',
      [req.user.schoolId],
    );
    return rows;
  });

  app.post('/pos/purchase', pos, async (req) => {
    const b = Cart.parse(req.body);
    const cardId = verifyCardToken(b.cardToken, app.config.cardKeys.publicKey);
    if (!cardId) throw new PurchaseDeclined('card_invalid', 'Card is not genuine');
    return purchase(app.db, {
      schoolId: req.user.schoolId,
      cardId,
      items: b.items,
      pin: b.pin,
      clientTxnId: b.clientTxnId,
      deviceId: b.deviceId,
    });
  });

  /** Uploads purchases made while the POS had no internet. Each one is processed independently. */
  app.post('/pos/sync', pos, async (req) => {
    const b = z.object({
      purchases: z.array(Cart.omit({ pin: true }).extend({ occurredAt: z.iso.datetime({ offset: true }) })).min(1).max(500),
    }).parse(req.body);
    const results = [];
    for (const p of b.purchases) {
      const cardId = verifyCardToken(p.cardToken, app.config.cardKeys.publicKey);
      if (!cardId) {
        results.push({ clientTxnId: p.clientTxnId, ok: false, error: 'card_invalid' });
        continue;
      }
      if (new Date(p.occurredAt).getTime() > Date.now() + 5 * 60_000) {
        results.push({ clientTxnId: p.clientTxnId, ok: false, error: 'future_timestamp' });
        continue;
      }
      try {
        const r = await purchase(app.db, { schoolId: req.user.schoolId, cardId, items: p.items, clientTxnId: p.clientTxnId, deviceId: p.deviceId, offline: true, occurredAt: p.occurredAt });
        results.push({ clientTxnId: p.clientTxnId, ok: true, ...r });
      } catch (err) {
        if (!(err instanceof HttpError)) throw err;
        results.push({ clientTxnId: p.clientTxnId, ok: false, error: err.code });
      }
    }
    return { results };
  });

}
