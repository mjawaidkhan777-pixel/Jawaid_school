import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { createPaymentBatch } from '../domain/billing.js';
import { hashSecret, verifySecret } from '../lib/password.js';
import { badRequest, notFound } from '../lib/errors.js';
import { audit } from '../lib/events.js';
import { voucherQrPayload } from './billing.js';
import { langFromHeader } from '../lib/urdu.js';

export default async function parentRoutes(app: FastifyInstance) {
  const parent = { preHandler: app.requireRole('parent') };

  /** The parent's family. A guardian is normally linked to exactly one family. */
  async function familyOf(userId: string): Promise<string> {
    const { rows } = await app.db.query<{ family_id: string }>(
      'SELECT family_id FROM family_guardians WHERE user_id = $1 ORDER BY family_id LIMIT 1',
      [userId],
    );
    if (!rows[0]) throw notFound('Family');
    return rows[0].family_id;
  }

  app.get('/me/children', parent, async (req) => {
    const { rows } = await app.db.query(
      `SELECT s.id, s.first_name, s.last_name, s.admission_no, s.status, s.allergies, s.photo_url, c.name AS class_name,
              w.balance_minor AS wallet_balance_minor, w.daily_limit_minor,
              (SELECT ic.id FROM id_cards ic WHERE ic.student_id = s.id AND ic.status = 'active') AS active_card_id,
              last_scan.kind AS last_scan_kind, last_scan.scanned_at AS last_scan_at
         FROM family_guardians fg
         JOIN students s ON s.family_id = fg.family_id
         JOIN schools sc ON sc.id = s.school_id
         LEFT JOIN classes c ON c.id = s.class_id
         LEFT JOIN wallets w ON w.student_id = s.id
         LEFT JOIN LATERAL (
           SELECT kind, scanned_at FROM scan_events se
            WHERE se.student_id = s.id
              AND (se.scanned_at AT TIME ZONE sc.timezone)::date = (now() AT TIME ZONE sc.timezone)::date
            ORDER BY scanned_at DESC LIMIT 1
         ) last_scan ON true
        WHERE fg.user_id = $1 AND s.status = 'active'
        ORDER BY s.date_of_birth`,
      [req.user.sub],
    );
    return rows;
  });

  /** All vouchers for the parent's family, grouped so the family can pay them together. */
  app.get('/me/invoices', parent, async (req) => {
    const { status } = z.object({ status: z.enum(['unpaid', 'partial', 'paid']).optional() }).parse(req.query);
    const { rows } = await app.db.query(
      `SELECT i.id, i.voucher_no, i.period, i.status, i.due_date, i.total_minor, i.paid_minor, i.sibling_position,
              i.student_id, s.first_name || ' ' || s.last_name AS student_name,
              (SELECT COALESCE(-SUM(amount_minor), 0) FROM invoice_lines l WHERE l.invoice_id = i.id AND l.kind = 'sibling_discount') AS sibling_discount_minor
         FROM family_guardians fg
         JOIN invoices i ON i.family_id = fg.family_id
         JOIN students s ON s.id = i.student_id
        WHERE fg.user_id = $1 AND i.status <> 'void' AND ($2::invoice_status IS NULL OR i.status = $2)
        ORDER BY i.period DESC, i.sibling_position`,
      [req.user.sub, status ?? null],
    );
    const open = rows.filter((r) => r.status === 'unpaid' || r.status === 'partial');
    const outstanding = open.reduce((t, r) => t + (r.total_minor - r.paid_minor), 0);
    const nextDue = open.map((r) => r.due_date as string).sort()[0] ?? null;
    return { outstandingMinor: outstanding, nextDueDate: nextDue, invoices: rows };
  });

  /**
   * "Pay all": one payment reference for every unpaid voucher of the family (or the ones chosen).
   * The app opens the gateway's checkout with this reference; the gateway webhook settles it.
   */
  app.post('/me/payments', parent, async (req, reply) => {
    const { invoiceIds } = z.object({ invoiceIds: z.array(z.uuid()).min(1).max(50).optional() }).parse(req.body ?? {});
    const familyId = await familyOf(req.user.sub);
    const batch = await createPaymentBatch(app.db, { schoolId: req.user.schoolId, familyId, userId: req.user.sub, invoiceIds });
    return reply.status(201).send({
      ...batch,
      checkoutUrl: voucherQrPayload(batch.reference, batch.amountMinor),
      demoPayments: process.env.ALLOW_DEMO_PAYMENTS === 'true',
    });
  });

  app.get('/me/payments/:reference', parent, async (req) => {
    const { reference } = z.object({ reference: z.string().regex(/^(BAT|TOP)-[0-9A-F]{12}$/) }).parse(req.params);
    const familyId = await familyOf(req.user.sub);
    const { rows } = reference.startsWith('BAT-')
      ? await app.db.query(
          'SELECT reference, amount_minor, status, unallocated_minor FROM payment_batches WHERE reference = $1 AND family_id = $2',
          [reference, familyId],
        )
      : await app.db.query(
          `SELECT t.reference, t.amount_minor, t.status FROM wallet_topups t JOIN students s ON s.id = t.student_id
            WHERE t.reference = $1 AND s.family_id = $2`,
          [reference, familyId],
        );
    if (!rows[0]) throw notFound('Payment');
    return rows[0];
  });

  /** Items the canteen sells, so parents can choose what to block. */
  app.get('/me/canteen-items', parent, async (req) => {
    const { rows } = await app.db.query(
      'SELECT id, name, category, price_minor, allergens FROM pos_items WHERE school_id = $1 AND is_active ORDER BY category, name',
      [req.user.schoolId],
    );
    return rows;
  });

  app.get('/me/notifications', parent, async (req) => {
    const { rows } = await app.db.query(
      `SELECT n.id, n.category,
              CASE WHEN COALESCE($2, u.language) = 'ur' THEN COALESCE(n.title_ur, n.title) ELSE n.title END AS title,
              CASE WHEN COALESCE($2, u.language) = 'ur' THEN COALESCE(n.body_ur, n.body) ELSE n.body END AS body,
              n.data, n.created_at, n.read_at
         FROM notifications n JOIN users u ON u.id = n.user_id
        WHERE n.user_id = $1 ORDER BY n.created_at DESC LIMIT 100`,
      // The app says which language it is showing; otherwise the parent's saved choice.
      [req.user.sub, req.headers['accept-language'] ? langFromHeader(req.headers['accept-language']) : null],
    );
    return rows;
  });

  app.post('/me/notifications/read', parent, async (req) => {
    const { ids } = z.object({ ids: z.array(z.uuid()).min(1).optional(), all: z.boolean().optional() }).parse(req.body);
    const r = await app.db.query(
      `UPDATE notifications SET read_at = now()
        WHERE user_id = $1 AND read_at IS NULL AND ($2::uuid[] IS NULL OR id = ANY($2::uuid[]))`,
      [req.user.sub, ids ?? null],
    );
    return { updated: r.rowCount };
  });

  /** Registers this phone for push notifications (FCM / APNs token). */
  app.post('/me/devices', { preHandler: app.requireRole() }, async (req, reply) => {
    const b = z.object({ token: z.string().min(10).max(4096), platform: z.enum(['android', 'ios', 'web']) }).parse(req.body);
    await app.db.query(
      `INSERT INTO device_tokens (school_id, user_id, token, platform) VALUES ($1,$2,$3,$4)
       ON CONFLICT (token) DO UPDATE SET user_id = EXCLUDED.user_id, school_id = EXCLUDED.school_id,
                                         platform = EXCLUDED.platform, last_seen_at = now()`,
      [req.user.schoolId, req.user.sub, b.token, b.platform],
    );
    return reply.status(204).send();
  });

  /** Removes the phone on logout so a shared phone stops receiving this parent's alerts. */
  app.delete('/me/devices/:token', { preHandler: app.requireRole() }, async (req, reply) => {
    const { token } = z.object({ token: z.string().min(10) }).parse(req.params);
    await app.db.query('DELETE FROM device_tokens WHERE token = $1 AND user_id = $2', [token, req.user.sub]);
    return reply.status(204).send();
  });

  app.post('/me/password', { preHandler: app.requireRole() }, async (req, reply) => {
    const b = z.object({ currentPassword: z.string().min(1), newPassword: z.string().min(8).max(200) }).parse(req.body);
    const { rows } = await app.db.query<{ password_hash: string }>('SELECT password_hash FROM users WHERE id = $1', [req.user.sub]);
    if (!rows[0] || !(await verifySecret(b.currentPassword, rows[0].password_hash))) {
      throw badRequest('wrong_password', 'Current password is incorrect');
    }
    if (b.currentPassword === b.newPassword) throw badRequest('same_password', 'Choose a different password');
    await app.db.query('UPDATE users SET password_hash = $2 WHERE id = $1', [req.user.sub, await hashSecret(b.newPassword)]);
    await audit(app.db, { schoolId: req.user.schoolId, actorId: req.user.sub, action: 'user.password_change', entity: 'users', entityId: req.user.sub });
    return reply.status(204).send();
  });
}
