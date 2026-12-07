import type { FastifyInstance } from 'fastify';
import { z } from 'zod';

export default async function parentRoutes(app: FastifyInstance) {
  const parent = { preHandler: app.requireRole('parent') };

  app.get('/me/children', parent, async (req) => {
    const { rows } = await app.db.query(
      `SELECT s.id, s.first_name, s.last_name, s.admission_no, s.status, c.name AS class_name,
              w.balance_minor AS wallet_balance_minor,
              (SELECT ic.id FROM id_cards ic WHERE ic.student_id = s.id AND ic.status = 'active') AS active_card_id
         FROM family_guardians fg
         JOIN students s ON s.family_id = fg.family_id
         LEFT JOIN classes c ON c.id = s.class_id
         LEFT JOIN wallets w ON w.student_id = s.id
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
              s.first_name || ' ' || s.last_name AS student_name,
              (SELECT COALESCE(-SUM(amount_minor), 0) FROM invoice_lines l WHERE l.invoice_id = i.id AND l.kind = 'sibling_discount') AS sibling_discount_minor
         FROM family_guardians fg
         JOIN invoices i ON i.family_id = fg.family_id
         JOIN students s ON s.id = i.student_id
        WHERE fg.user_id = $1 AND i.status <> 'void' AND ($2::invoice_status IS NULL OR i.status = $2)
        ORDER BY i.period DESC, i.sibling_position`,
      [req.user.sub, status ?? null],
    );
    const outstanding = rows
      .filter((r) => r.status === 'unpaid' || r.status === 'partial')
      .reduce((t, r) => t + (r.total_minor - r.paid_minor), 0);
    return { outstandingMinor: outstanding, invoices: rows };
  });

  app.get('/me/notifications', parent, async (req) => {
    const { rows } = await app.db.query(
      `SELECT id, category, title, body, data, created_at, read_at FROM notifications
        WHERE user_id = $1 ORDER BY created_at DESC LIMIT 100`,
      [req.user.sub],
    );
    return rows;
  });

  app.post('/me/notifications/read', parent, async (req) => {
    const { ids } = z.object({ ids: z.array(z.uuid()).min(1) }).parse(req.body);
    const r = await app.db.query(
      'UPDATE notifications SET read_at = now() WHERE user_id = $1 AND id = ANY($2::uuid[]) AND read_at IS NULL',
      [req.user.sub, ids],
    );
    return { updated: r.rowCount };
  });
}
