import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import QRCode from 'qrcode';
import { generateInvoices, getInvoice, previewFamilyBill } from '../domain/billing.js';
import { audit } from '../lib/events.js';
import { conflict } from '../lib/errors.js';

const date = z.string().regex(/^\d{4}-\d{2}-\d{2}$/);

/**
 * Text encoded in the QR on a fee voucher. Scanning it with a phone opens the school's
 * pay page for that voucher, which hands off to the payment gateway (Raast, 1Bill,
 * JazzCash, Easypaisa, card). When a bank-issued Raast merchant QR (EMVCo format) is
 * available, generate that payload here instead.
 */
export function voucherQrPayload(voucherNo: string, amountMinor: number): string {
  const base = process.env.PUBLIC_PAY_URL ?? 'https://pay.example-school.app';
  return `${base}/v/${voucherNo}?a=${amountMinor}`;
}

export default async function billingRoutes(app: FastifyInstance) {
  const accounts = { preHandler: app.requireRole('admin', 'accountant') };

  /** Shows what a family will be billed, including the sibling discount, without saving anything. */
  app.get('/billing/preview', accounts, async (req) => {
    const q = z.object({ familyId: z.uuid(), period: date }).parse(req.query);
    return previewFamilyBill(app.db, req.user.schoolId, q.familyId, q.period);
  });

  app.post('/billing/generate', accounts, async (req) => {
    const b = z.object({ period: date, dueDate: date, familyId: z.uuid().optional() }).parse(req.body);
    return generateInvoices(app.db, { schoolId: req.user.schoolId, actorId: req.user.sub, ...b });
  });

  app.get('/invoices', accounts, async (req) => {
    const q = z.object({
      period: date.optional(),
      status: z.enum(['unpaid', 'partial', 'paid', 'void']).optional(),
      familyId: z.uuid().optional(),
    }).parse(req.query);
    const { rows } = await app.db.query(
      `SELECT i.id, i.voucher_no, i.period, i.status, i.due_date, i.total_minor, i.paid_minor, i.sibling_position,
              s.first_name || ' ' || s.last_name AS student_name, f.family_code
         FROM invoices i JOIN students s ON s.id = i.student_id JOIN families f ON f.id = i.family_id
        WHERE i.school_id = $1 AND ($2::date IS NULL OR i.period = $2) AND ($3::invoice_status IS NULL OR i.status = $3)
          AND ($4::uuid IS NULL OR i.family_id = $4)
        ORDER BY f.family_code, i.sibling_position LIMIT 1000`,
      [req.user.schoolId, q.period ?? null, q.status ?? null, q.familyId ?? null],
    );
    return rows;
  });

  app.get('/invoices/:id', { preHandler: app.requireRole('admin', 'accountant', 'parent') }, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const inv = await getInvoice(app.db, req.user.schoolId, id);
    if (req.user.role === 'parent') await app.assertStudentAccess(req.user, inv.student_id);
    return { ...inv, qrPayload: voucherQrPayload(inv.voucher_no, inv.total_minor - inv.paid_minor) };
  });

  app.get('/invoices/:id/qr.png', { preHandler: app.requireRole('admin', 'accountant', 'parent') }, async (req, reply) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const inv = await getInvoice(app.db, req.user.schoolId, id);
    if (req.user.role === 'parent') await app.assertStudentAccess(req.user, inv.student_id);
    const png = await QRCode.toBuffer(voucherQrPayload(inv.voucher_no, inv.total_minor - inv.paid_minor), {
      errorCorrectionLevel: 'M',
      width: 300,
    });
    return reply.type('image/png').send(png);
  });

  app.post('/invoices/:id/void', { preHandler: app.requireRole('admin') }, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const { reason } = z.object({ reason: z.string().min(3) }).parse(req.body);
    const { rows } = await app.db.query(
      `UPDATE invoices SET status = 'void' WHERE id = $1 AND school_id = $2 AND paid_minor = 0 RETURNING id, status`,
      [id, req.user.schoolId],
    );
    if (!rows[0]) throw conflict('cannot_void', 'Invoice not found or already has payments');
    await audit(app.db, { schoolId: req.user.schoolId, actorId: req.user.sub, action: 'invoice.void', entity: 'invoices', entityId: id, reason });
    return rows[0];
  });
}
