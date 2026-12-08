import type { FastifyInstance } from 'fastify';
import { createHmac, randomBytes, timingSafeEqual } from 'node:crypto';
import { z } from 'zod';
import { applyPayment } from '../domain/billing.js';
import { HttpError, notFound } from '../lib/errors.js';

const Webhook = z.object({
  schoolId: z.uuid(),
  reference: z.string().min(1), // voucher number or TOP-... top-up reference
  amountMinor: z.number().int().positive(),
  externalRef: z.string().min(1), // gateway transaction id
  paidAt: z.iso.datetime({ offset: true }).optional(),
});

export function signWebhook(rawBody: string, secret: string): string {
  return createHmac('sha256', secret).update(rawBody).digest('hex');
}

export default async function paymentRoutes(app: FastifyInstance) {
  /**
   * Payment gateway callback. Each provider adapter (Raast, 1Bill, JazzCash, Easypaisa,
   * Stripe...) normalises its callback into this shape and signs the raw body with
   * HMAC-SHA256 in the X-Signature header.
   */
  app.post('/payments/webhook/:provider', async (req, reply) => {
    const { provider } = z.object({ provider: z.enum(['raast', '1bill', 'jazzcash', 'easypaisa', 'card']) }).parse(req.params);
    const sig = String(req.headers['x-signature'] ?? '');
    const expected = signWebhook(req.rawBody ?? '', app.config.paymentWebhookSecret);
    const ok = sig.length === expected.length && timingSafeEqual(Buffer.from(sig), Buffer.from(expected));
    if (!ok) throw new HttpError(401, 'bad_signature', 'Invalid webhook signature');

    const b = Webhook.parse(req.body);
    const outcome = await applyPayment(app.db, b.schoolId, {
      reference: b.reference,
      amountMinor: b.amountMinor,
      method: provider,
      externalRef: b.externalRef,
      paidAt: b.paidAt,
    });
    return reply.status(outcome.status === 'duplicate' ? 200 : 201).send(outcome);
  });

  /** Cash or cheque received at the accounts office. */
  app.post('/payments/manual', { preHandler: app.requireRole('admin', 'accountant') }, async (req, reply) => {
    const b = z.object({
      voucherNo: z.string().min(1),
      amountMinor: z.number().int().positive(),
      method: z.enum(['cash', 'cheque', 'bank_transfer']),
      receiptNo: z.string().min(1),
    }).parse(req.body);
    const outcome = await applyPayment(app.db, req.user.schoolId, {
      reference: b.voucherNo,
      amountMinor: b.amountMinor,
      method: b.method,
      externalRef: b.receiptNo,
      recordedBy: req.user.sub,
    });
    return reply.status(outcome.status === 'duplicate' ? 200 : 201).send(outcome);
  });

  /**
   * DEMO ONLY (ALLOW_DEMO_PAYMENTS=true): pretends the gateway confirmed a payment, so the
   * parent app can be tried before a real gateway account exists. Never enable in production.
   */
  if (process.env.ALLOW_DEMO_PAYMENTS === 'true') {
    app.post('/dev/simulate-payment', { preHandler: app.requireRole('parent', 'admin') }, async (req, reply) => {
      const { reference } = z.object({ reference: z.string().regex(/^(BAT|TOP)-[0-9A-F]{12}$/) }).parse(req.body);
      const { rows } = await app.db.query<{ amount_minor: number; family_id: string }>(
        reference.startsWith('BAT-')
          ? 'SELECT amount_minor, family_id FROM payment_batches WHERE reference = $1 AND school_id = $2'
          : `SELECT t.amount_minor, s.family_id FROM wallet_topups t JOIN students s ON s.id = t.student_id
              WHERE t.reference = $1 AND t.school_id = $2`,
        [reference, req.user.schoolId],
      );
      if (rows[0] && req.user.role === 'parent') {
        const mine = await app.db.query('SELECT 1 FROM family_guardians WHERE family_id = $1 AND user_id = $2', [rows[0].family_id, req.user.sub]);
        if (!mine.rowCount) throw notFound('Payment reference');
      }
      if (!rows[0]) throw notFound('Payment reference');
      const outcome = await applyPayment(app.db, req.user.schoolId, {
        reference,
        amountMinor: rows[0].amount_minor,
        method: 'card',
        externalRef: `DEMO-${randomBytes(8).toString('hex')}`,
      });
      return reply.status(201).send(outcome);
    });
  }
}
