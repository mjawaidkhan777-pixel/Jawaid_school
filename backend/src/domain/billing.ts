import { randomBytes } from 'node:crypto';
import type { Db, Tx } from '../db/pool.js';
import { withTx } from '../db/pool.js';
import { notFound, badRequest } from '../lib/errors.js';
import { audit, notifyFamily, formatMoney, formatDate } from '../lib/events.js';
import { urDate, urMonth } from '../lib/urdu.js';
import {
  computeFamilyBill,
  DEFAULT_POLICY,
  type FamilyBill,
  type SiblingInput,
  type SiblingPolicy,
} from './siblingDiscount.js';
import { creditWallet } from './wallet.js';

type Q = Db | Tx;

export function assertPeriod(period: string): string {
  if (!/^\d{4}-(0[1-9]|1[0-2])-01$/.test(period)) {
    throw badRequest('invalid_period', 'period must be the first day of a month, e.g. 2027-01-01');
  }
  return period;
}

interface PolicyRow {
  id: string;
  enabled: boolean;
  value_type: 'percent' | 'fixed';
  default_value: number;
  position_values: number[];
  full_fee_rule: SiblingPolicy['fullFeeRule'];
  stacking_rule: SiblingPolicy['stackingRule'];
  max_combined_percent: number;
  rounding_unit_minor: number;
  effective_from: string;
}

export function policyFromRow(r: PolicyRow): SiblingPolicy & { id: string; effectiveFrom: string } {
  return {
    id: r.id,
    effectiveFrom: r.effective_from,
    enabled: r.enabled,
    valueType: r.value_type,
    defaultValue: r.default_value,
    positionValues: (r.position_values ?? []).map(Number),
    fullFeeRule: r.full_fee_rule,
    stackingRule: r.stacking_rule,
    maxCombinedPercent: r.max_combined_percent,
    roundingUnitMinor: r.rounding_unit_minor,
  };
}

/** The policy in force for a billing period: latest version with effective_from <= period. */
export async function getPolicyFor(
  q: Q,
  schoolId: string,
  period: string,
): Promise<SiblingPolicy & { id?: string; effectiveFrom?: string }> {
  const { rows } = await q.query<PolicyRow>(
    `SELECT * FROM sibling_discount_policies
      WHERE school_id = $1 AND effective_from <= $2
      ORDER BY effective_from DESC LIMIT 1`,
    [schoolId, period],
  );
  return rows[0] ? policyFromRow(rows[0]) : { ...DEFAULT_POLICY };
}

/** Loads a family's students with their monthly charges and scholarships for the period. */
export async function loadFamilyForBilling(
  q: Q,
  schoolId: string,
  familyId: string,
  period: string,
): Promise<{ siblings: SiblingInput[]; override: number | null; familyCode: string }> {
  const fam = await q.query<{ sibling_discount_override: number | null; family_code: string }>(
    'SELECT sibling_discount_override, family_code FROM families WHERE id = $1 AND school_id = $2',
    [familyId, schoolId],
  );
  if (!fam.rows[0]) throw notFound('Family');

  const students = await q.query<{
    id: string;
    first_name: string;
    last_name: string;
    date_of_birth: string;
    admission_no: string;
    status: SiblingInput['status'];
    class_id: string | null;
  }>(
    `SELECT id, first_name, last_name, date_of_birth, admission_no, status, class_id
       FROM students WHERE family_id = $1 AND school_id = $2`,
    [familyId, schoolId],
  );

  const charges = await q.query<{
    student_id: string;
    fee_type_id: string;
    fee_name: string;
    amount_minor: number;
    sibling_discount_applies: boolean;
  }>(
    `SELECT s.id AS student_id, ft.id AS fee_type_id, ft.name AS fee_name,
            fs.amount_minor, ft.sibling_discount_applies
       FROM students s
       JOIN fee_structures fs ON fs.class_id = s.class_id AND fs.frequency = 'monthly'
       JOIN fee_types ft ON ft.id = fs.fee_type_id
      WHERE s.family_id = $1 AND s.school_id = $2
      ORDER BY ft.code`,
    [familyId, schoolId],
  );

  // Scholarships valid at any point in the billing month.
  const schol = await q.query<{ student_id: string; fee_type_id: string | null; percent: number }>(
    `SELECT sc.student_id, sc.fee_type_id, sc.percent
       FROM scholarships sc JOIN students s ON s.id = sc.student_id
      WHERE s.family_id = $1 AND sc.school_id = $2
        AND sc.valid_from <= ($3::date + interval '1 month' - interval '1 day')
        AND (sc.valid_to IS NULL OR sc.valid_to >= $3::date)`,
    [familyId, schoolId, period],
  );

  const scholarshipPct = (studentId: string, feeTypeId: string) =>
    Math.min(
      100,
      schol.rows
        .filter((r) => r.student_id === studentId && (r.fee_type_id === null || r.fee_type_id === feeTypeId))
        .reduce((max, r) => Math.max(max, r.percent), 0),
    );

  const siblings: SiblingInput[] = students.rows.map((s) => ({
    studentId: s.id,
    name: `${s.first_name} ${s.last_name}`,
    dateOfBirth: s.date_of_birth,
    admissionNo: s.admission_no,
    status: s.status,
    charges: charges.rows
      .filter((c) => c.student_id === s.id)
      .map((c) => ({
        feeTypeId: c.fee_type_id,
        feeTypeName: c.fee_name,
        amountMinor: c.amount_minor,
        siblingDiscountApplies: c.sibling_discount_applies,
        scholarshipPercent: scholarshipPct(s.id, c.fee_type_id) || undefined,
      })),
  }));

  return { siblings, override: fam.rows[0].sibling_discount_override, familyCode: fam.rows[0].family_code };
}

export async function previewFamilyBill(
  q: Q,
  schoolId: string,
  familyId: string,
  period: string,
): Promise<FamilyBill & { policy: SiblingPolicy }> {
  assertPeriod(period);
  const policy = await getPolicyFor(q, schoolId, period);
  const { siblings, override } = await loadFamilyForBilling(q, schoolId, familyId, period);
  return { ...computeFamilyBill(siblings, policy, override), policy };
}

export interface GenerateResult {
  created: number;
  skippedExisting: number;
  families: number;
}

/**
 * Generates monthly invoices for every family (or one family). Idempotent: a student who
 * already has an invoice for the period is skipped. Each family is its own transaction,
 * so the discount snapshot (position, policy, amounts) is stored with the invoice.
 */
export async function generateInvoices(
  db: Db,
  opts: { schoolId: string; period: string; dueDate: string; actorId?: string; familyId?: string },
): Promise<GenerateResult> {
  assertPeriod(opts.period);
  const school = await db.query<{ currency: string }>('SELECT currency FROM schools WHERE id = $1', [opts.schoolId]);
  if (!school.rows[0]) throw notFound('School');
  const currency = school.rows[0].currency;

  const fams = await db.query<{ id: string }>(
    `SELECT DISTINCT f.id FROM families f JOIN students s ON s.family_id = f.id AND s.status = 'active'
      WHERE f.school_id = $1 AND ($2::uuid IS NULL OR f.id = $2)`,
    [opts.schoolId, opts.familyId ?? null],
  );

  const result: GenerateResult = { created: 0, skippedExisting: 0, families: 0 };
  const policy = await getPolicyFor(db, opts.schoolId, opts.period);
  const monthLabel = new Date(`${opts.period}T00:00:00Z`).toLocaleString('en-US', {
    month: 'long',
    year: 'numeric',
    timeZone: 'UTC',
  });

  for (const { id: familyId } of fams.rows) {
    await withTx(db, async (tx) => {
      // Serialize billing per family so concurrent runs cannot double-bill.
      await tx.query('SELECT id FROM families WHERE id = $1 FOR UPDATE', [familyId]);
      const { siblings, override } = await loadFamilyForBilling(tx, opts.schoolId, familyId, opts.period);
      const bill = computeFamilyBill(siblings, policy, override);
      let createdForFamily = 0;
      let familyTotal = 0;

      for (const sb of bill.students) {
        const exists = await tx.query('SELECT 1 FROM invoices WHERE student_id = $1 AND period = $2', [
          sb.studentId,
          opts.period,
        ]);
        if (exists.rowCount) {
          result.skippedExisting++;
          continue;
        }
        const voucherNo = await nextVoucherNo(tx, opts.period);
        const inv = await tx.query<{ id: string }>(
          `INSERT INTO invoices (school_id, family_id, student_id, period, voucher_no, due_date,
                                 total_minor, sibling_position, policy_id, status)
           VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10) RETURNING id`,
          [
            opts.schoolId,
            familyId,
            sb.studentId,
            opts.period,
            voucherNo,
            opts.dueDate,
            sb.totalMinor,
            sb.siblingPosition,
            policy.id ?? null,
            sb.totalMinor === 0 ? 'paid' : 'unpaid',
          ],
        );
        for (const line of sb.lines) {
          await tx.query(
            `INSERT INTO invoice_lines (invoice_id, kind, fee_type_id, description, amount_minor)
             VALUES ($1,$2,$3,$4,$5)`,
            [inv.rows[0].id, line.kind, line.feeTypeId, line.description, line.amountMinor],
          );
        }
        result.created++;
        createdForFamily++;
        familyTotal += sb.totalMinor;
      }

      if (createdForFamily > 0) {
        result.families++;
        const saved = bill.savedMinor;
        await notifyFamily(tx, familyId, {
          category: 'fees',
          title: `Fee vouchers for ${monthLabel}`,
          body:
            `${createdForFamily} ${createdForFamily === 1 ? 'voucher' : 'vouchers'} ready, total ${formatMoney(familyTotal, currency)}, due ${formatDate(opts.dueDate)}.` +
            (saved > 0 ? ` Sibling discount saves you ${formatMoney(saved, currency)}.` : ''),
          ur: {
            title: `${urMonth(opts.period)} کے فیس واؤچر`,
            body:
              `${createdForFamily} واؤچر تیار ہیں، کل ${formatMoney(familyTotal, currency)}، آخری تاریخ ${urDate(opts.dueDate)}۔` +
              (saved > 0 ? ` بہن بھائی رعایت سے آپ کی بچت ${formatMoney(saved, currency)}۔` : ''),
          },
          data: { period: opts.period },
        });
      }
    });
  }

  await audit(db, {
    schoolId: opts.schoolId,
    actorId: opts.actorId,
    action: 'billing.generate',
    entity: 'invoices',
    after: { period: opts.period, ...result },
  });
  return result;
}

async function nextVoucherNo(tx: Tx, period: string): Promise<string> {
  const { rows } = await tx.query<{ n: number }>("SELECT nextval('voucher_seq') AS n");
  return `${period.slice(0, 4)}${period.slice(5, 7)}${String(rows[0].n).padStart(7, '0')}`;
}

export async function getInvoice(q: Q, schoolId: string, invoiceId: string) {
  const inv = await q.query(
    `SELECT i.*, s.first_name || ' ' || s.last_name AS student_name, s.admission_no,
            f.family_code, sc.currency
       FROM invoices i
       JOIN students s ON s.id = i.student_id
       JOIN families f ON f.id = i.family_id
       JOIN schools sc ON sc.id = i.school_id
      WHERE i.id = $1 AND i.school_id = $2`,
    [invoiceId, schoolId],
  );
  if (!inv.rows[0]) throw notFound('Invoice');
  const lines = await q.query(
    `SELECT kind, fee_type_id, description, amount_minor FROM invoice_lines
      WHERE invoice_id = $1 ORDER BY CASE kind WHEN 'charge' THEN 0 ELSE 1 END, description`,
    [invoiceId],
  );
  return { ...inv.rows[0], lines: lines.rows };
}

// ------------------------------------------------------------------ payments

export interface IncomingPayment {
  reference: string; // voucher number, or TOP-<id> for wallet top-ups
  amountMinor: number;
  method: string;
  externalRef: string;
  paidAt?: string;
  recordedBy?: string;
}

export type PaymentOutcome =
  | { status: 'applied'; kind: 'invoice' | 'topup' | 'batch'; paymentId: string; unallocatedMinor?: number }
  | { status: 'duplicate'; paymentId: string };

/**
 * Applies a payment from a gateway webhook or the accounts office. Idempotent on
 * (method, external_ref): gateways retry callbacks, and a retry must never double-credit.
 */
export async function applyPayment(db: Db, schoolId: string, p: IncomingPayment): Promise<PaymentOutcome> {
  if (!Number.isInteger(p.amountMinor) || p.amountMinor <= 0) throw badRequest('invalid_amount', 'amount must be > 0');

  return withTx(db, async (tx) => {
    const existing = await tx.query<{ id: string }>(
      'SELECT id FROM payments WHERE method = $1 AND external_ref = $2',
      [p.method, p.externalRef],
    );
    if (existing.rows[0]) return { status: 'duplicate', paymentId: existing.rows[0].id };

    if (p.reference.startsWith('BAT-')) return applyBatchPayment(tx, schoolId, p);

    if (p.reference.startsWith('TOP-')) {
      const topup = await tx.query<{ id: string; student_id: string; amount_minor: number; status: string }>(
        `SELECT id, student_id, amount_minor, status FROM wallet_topups
          WHERE reference = $1 AND school_id = $2 FOR UPDATE`,
        [p.reference, schoolId],
      );
      const t = topup.rows[0];
      if (!t) throw notFound('Top-up');
      if (t.status === 'completed') throw badRequest('already_completed', 'Top-up already completed');
      if (t.amount_minor !== p.amountMinor) throw badRequest('amount_mismatch', 'Paid amount does not match top-up');

      const pay = await insertPayment(tx, schoolId, p, null, t.id);
      await tx.query(`UPDATE wallet_topups SET status = 'completed', completed_at = now() WHERE id = $1`, [t.id]);
      await creditWallet(tx, schoolId, t.student_id, p.amountMinor, 'topup', { reference: p.reference });
      return { status: 'applied', kind: 'topup', paymentId: pay };
    }

    const inv = await tx.query<{
      id: string;
      family_id: string;
      total_minor: number;
      paid_minor: number;
      status: string;
      voucher_no: string;
      currency: string;
    }>(
      `SELECT i.id, i.family_id, i.total_minor, i.paid_minor, i.status, i.voucher_no, sc.currency
         FROM invoices i JOIN schools sc ON sc.id = i.school_id
        WHERE i.voucher_no = $1 AND i.school_id = $2 FOR UPDATE OF i`,
      [p.reference, schoolId],
    );
    const invoice = inv.rows[0];
    if (!invoice) throw notFound('Voucher');
    if (invoice.status === 'void') throw badRequest('voucher_void', 'Voucher has been cancelled');

    const pay = await insertPayment(tx, schoolId, p, invoice.id, null);
    const paid = invoice.paid_minor + p.amountMinor;
    const status = paid >= invoice.total_minor ? 'paid' : 'partial';
    await tx.query('UPDATE invoices SET paid_minor = $2, status = $3 WHERE id = $1', [invoice.id, paid, status]);
    await notifyFamily(tx, invoice.family_id, {
      category: 'fees',
      title: 'Payment received',
      body: `${formatMoney(p.amountMinor, invoice.currency)} received for voucher ${invoice.voucher_no}. Status: ${status}.`,
      ur: {
        title: 'ادائیگی موصول ہو گئی',
        body: `واؤچر ${invoice.voucher_no} کے لیے ${formatMoney(p.amountMinor, invoice.currency)} موصول ہوئے۔ ${status === 'paid' ? 'واؤچر مکمل ادا ہو گیا۔' : 'واؤچر جزوی ادا ہوا ہے۔'}`,
      },
      data: { invoiceId: invoice.id },
    });
    return { status: 'applied', kind: 'invoice', paymentId: pay };
  });
}

async function insertPayment(
  tx: Tx,
  schoolId: string,
  p: IncomingPayment,
  invoiceId: string | null,
  topupId: string | null,
  batchId: string | null = null,
): Promise<string> {
  const { rows } = await tx.query<{ id: string }>(
    `INSERT INTO payments (school_id, invoice_id, topup_id, batch_id, amount_minor, method, external_ref, paid_at, recorded_by)
     VALUES ($1,$2,$3,$4,$5,$6,$7,COALESCE($8::timestamptz, now()),$9) RETURNING id`,
    [schoolId, invoiceId, topupId, batchId, p.amountMinor, p.method, p.externalRef, p.paidAt ?? null, p.recordedBy ?? null],
  );
  return rows[0].id;
}

// ------------------------------------------------------------------ family "pay all"

/**
 * Creates a single payment reference covering all of a family's unpaid vouchers
 * (or the ones listed). The parent pays it once; the webhook spreads it across the vouchers.
 */
export async function createPaymentBatch(
  db: Db,
  opts: { schoolId: string; familyId: string; userId: string; invoiceIds?: string[] },
): Promise<{ id: string; reference: string; amountMinor: number; invoices: { id: string; voucherNo: string; outstandingMinor: number }[] }> {
  const { rows } = await db.query<{ id: string; voucher_no: string; outstanding: number }>(
    `SELECT id, voucher_no, total_minor - paid_minor AS outstanding FROM invoices
      WHERE school_id = $1 AND family_id = $2 AND status IN ('unpaid', 'partial')
        AND ($3::uuid[] IS NULL OR id = ANY($3::uuid[]))
      ORDER BY period, sibling_position`,
    [opts.schoolId, opts.familyId, opts.invoiceIds ?? null],
  );
  if (opts.invoiceIds && rows.length !== new Set(opts.invoiceIds).size) {
    throw badRequest('invalid_invoices', 'Some vouchers are not unpaid vouchers of your family');
  }
  if (rows.length === 0) throw badRequest('nothing_due', 'There are no unpaid vouchers');
  const amount = rows.reduce((t, r) => t + r.outstanding, 0);
  const reference = `BAT-${randomBytes(6).toString('hex').toUpperCase()}`;
  const ins = await db.query<{ id: string }>(
    `INSERT INTO payment_batches (school_id, family_id, reference, amount_minor, invoice_ids, created_by)
     VALUES ($1,$2,$3,$4,$5,$6) RETURNING id`,
    [opts.schoolId, opts.familyId, reference, amount, rows.map((r) => r.id), opts.userId],
  );
  return {
    id: ins.rows[0].id,
    reference,
    amountMinor: amount,
    invoices: rows.map((r) => ({ id: r.id, voucherNo: r.voucher_no, outstandingMinor: r.outstanding })),
  };
}

async function applyBatchPayment(tx: Tx, schoolId: string, p: IncomingPayment): Promise<PaymentOutcome> {
  const b = await tx.query<{ id: string; family_id: string; amount_minor: number; invoice_ids: string[]; status: string; currency: string }>(
    `SELECT pb.id, pb.family_id, pb.amount_minor, pb.invoice_ids, pb.status, sc.currency
       FROM payment_batches pb JOIN schools sc ON sc.id = pb.school_id
      WHERE pb.reference = $1 AND pb.school_id = $2 FOR UPDATE OF pb`,
    [p.reference, schoolId],
  );
  const batch = b.rows[0];
  if (!batch) throw notFound('Payment reference');
  if (batch.status !== 'pending') throw badRequest('already_completed', 'This payment reference was already used');
  if (batch.amount_minor !== p.amountMinor) throw badRequest('amount_mismatch', 'Paid amount does not match');

  const paymentId = await insertPayment(tx, schoolId, p, null, null, batch.id);
  const invs = await tx.query<{ id: string; total_minor: number; paid_minor: number; status: string }>(
    `SELECT id, total_minor, paid_minor, status FROM invoices WHERE id = ANY($1::uuid[])
      ORDER BY period, sibling_position FOR UPDATE`,
    [batch.invoice_ids],
  );
  let remaining = p.amountMinor;
  for (const inv of invs.rows) {
    if (inv.status === 'void') continue;
    const due = Math.max(0, inv.total_minor - inv.paid_minor);
    const pay = Math.min(due, remaining);
    if (pay <= 0) continue;
    const paid = inv.paid_minor + pay;
    await tx.query('UPDATE invoices SET paid_minor = $2, status = $3 WHERE id = $1', [
      inv.id, paid, paid >= inv.total_minor ? 'paid' : 'partial',
    ]);
    await tx.query('INSERT INTO payment_allocations (payment_id, invoice_id, amount_minor) VALUES ($1,$2,$3)', [paymentId, inv.id, pay]);
    remaining -= pay;
  }
  await tx.query(
    `UPDATE payment_batches SET status = 'completed', completed_at = now(), unallocated_minor = $2 WHERE id = $1`,
    [batch.id, remaining],
  );
  await notifyFamily(tx, batch.family_id, {
    category: 'fees',
    title: 'Payment received',
    body:
      `${formatMoney(p.amountMinor, batch.currency)} received for ${invs.rows.length} voucher(s).` +
      (remaining > 0 ? ` ${formatMoney(remaining, batch.currency)} was more than due and will be refunded or carried forward.` : ''),
    ur: {
      title: 'ادائیگی موصول ہو گئی',
      body:
        `${invs.rows.length} واؤچرز کے لیے ${formatMoney(p.amountMinor, batch.currency)} موصول ہوئے۔` +
        (remaining > 0 ? ` ${formatMoney(remaining, batch.currency)} واجب رقم سے زیادہ تھے، یہ واپس کیے جائیں گے یا آگے شامل ہوں گے۔` : ''),
    },
    data: { batchId: batch.id },
  });
  return { status: 'applied', kind: 'batch', paymentId, unallocatedMinor: remaining };
}
