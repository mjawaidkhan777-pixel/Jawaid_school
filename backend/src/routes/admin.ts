import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { withTx } from '../db/pool.js';
import { hashSecret } from '../lib/password.js';
import { audit } from '../lib/events.js';
import { badRequest, notFound } from '../lib/errors.js';
import { policyFromRow, getPolicyFor } from '../domain/billing.js';
import { ensureWallet } from '../domain/wallet.js';

const date = z.string().regex(/^\d{4}-\d{2}-\d{2}$/, 'expected YYYY-MM-DD');
const money = z.number().int().nonnegative(); // minor units

const NewUser = z.object({
  email: z.email().transform((e) => e.toLowerCase()),
  fullName: z.string().min(1),
  phone: z.string().optional(),
  role: z.enum(['admin', 'accountant', 'teacher', 'parent', 'canteen', 'gate']),
  password: z.string().min(8),
});

const NewFamily = z.object({
  familyCode: z.string().min(1),
  guardianName: z.string().min(1),
  guardianNationalId: z.string().min(5),
  guardianPhone: z.string().optional(),
  guardianUserIds: z.array(z.uuid()).default([]),
});

const NewStudent = z.object({
  familyId: z.uuid(),
  classId: z.uuid(),
  admissionNo: z.string().min(1),
  firstName: z.string().min(1),
  lastName: z.string().min(1),
  dateOfBirth: date,
  admittedOn: date.optional(),
  allergies: z.array(z.string()).default([]),
});

const SiblingPolicyInput = z.object({
  enabled: z.boolean().default(true),
  valueType: z.enum(['percent', 'fixed']).default('percent'),
  defaultValue: z.number().nonnegative().default(15),
  positionValues: z.array(z.number().nonnegative()).max(10).default([]),
  fullFeeRule: z.enum(['eldest_by_age', 'highest_fee']).default('eldest_by_age'),
  stackingRule: z.enum(['cap', 'greater']).default('cap'),
  maxCombinedPercent: z.number().min(0).max(100).default(50),
  roundingUnitMinor: z.number().int().min(1).default(100),
  /** Defaults to the first day of next month, so bills already issued never change. */
  effectiveFrom: date.optional(),
  reason: z.string().optional(),
}).refine((p) => p.valueType !== 'percent' || (p.defaultValue <= 100 && p.positionValues.every((v) => v <= 100)), {
  message: 'percent values must be between 0 and 100',
});

export default async function adminRoutes(app: FastifyInstance) {
  const admin = { preHandler: app.requireRole('admin') };
  const adminOrAccounts = { preHandler: app.requireRole('admin', 'accountant') };

  // ---------------------------------------------------------- users
  app.post('/users', admin, async (req, reply) => {
    const b = NewUser.parse(req.body);
    const { rows } = await app.db.query(
      `INSERT INTO users (school_id, email, full_name, phone, role, password_hash)
       VALUES ($1,$2,$3,$4,$5,$6) RETURNING id, email, full_name, role`,
      [req.user.schoolId, b.email, b.fullName, b.phone ?? null, b.role, await hashSecret(b.password)],
    );
    await audit(app.db, { schoolId: req.user.schoolId, actorId: req.user.sub, action: 'user.create', entity: 'users', entityId: rows[0].id, after: { email: b.email, role: b.role } });
    return reply.status(201).send(rows[0]);
  });

  // ---------------------------------------------------------- classes & fees
  app.post('/classes', admin, async (req, reply) => {
    const b = z.object({ name: z.string().min(1), level: z.number().int() }).parse(req.body);
    const { rows } = await app.db.query(
      'INSERT INTO classes (school_id, name, level) VALUES ($1,$2,$3) RETURNING *',
      [req.user.schoolId, b.name, b.level],
    );
    return reply.status(201).send(rows[0]);
  });

  app.get('/classes', { preHandler: app.requireRole('admin', 'accountant', 'teacher') }, async (req) => {
    const { rows } = await app.db.query('SELECT * FROM classes WHERE school_id = $1 ORDER BY level, name', [req.user.schoolId]);
    return rows;
  });

  app.post('/fee-types', admin, async (req, reply) => {
    const b = z.object({ code: z.string().min(1), name: z.string().min(1), siblingDiscountApplies: z.boolean().default(false) }).parse(req.body);
    const { rows } = await app.db.query(
      'INSERT INTO fee_types (school_id, code, name, sibling_discount_applies) VALUES ($1,$2,$3,$4) RETURNING *',
      [req.user.schoolId, b.code, b.name, b.siblingDiscountApplies],
    );
    return reply.status(201).send(rows[0]);
  });

  app.patch('/fee-types/:id', admin, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const b = z.object({ name: z.string().min(1).optional(), siblingDiscountApplies: z.boolean().optional() }).parse(req.body);
    const { rows } = await app.db.query(
      `UPDATE fee_types SET name = COALESCE($3, name), sibling_discount_applies = COALESCE($4, sibling_discount_applies)
        WHERE id = $1 AND school_id = $2 RETURNING *`,
      [id, req.user.schoolId, b.name ?? null, b.siblingDiscountApplies ?? null],
    );
    if (!rows[0]) throw notFound('Fee type');
    await audit(app.db, { schoolId: req.user.schoolId, actorId: req.user.sub, action: 'fee_type.update', entity: 'fee_types', entityId: id, after: b });
    return rows[0];
  });

  app.get('/fee-types', adminOrAccounts, async (req) => {
    const { rows } = await app.db.query('SELECT * FROM fee_types WHERE school_id = $1 ORDER BY code', [req.user.schoolId]);
    return rows;
  });

  app.put('/fee-structures', admin, async (req) => {
    const b = z.object({
      classId: z.uuid(),
      feeTypeId: z.uuid(),
      amountMinor: money,
      frequency: z.enum(['monthly', 'one_time']).default('monthly'),
    }).parse(req.body);
    const { rows } = await app.db.query(
      `INSERT INTO fee_structures (school_id, class_id, fee_type_id, amount_minor, frequency)
       SELECT $1, c.id, ft.id, $4, $5 FROM classes c, fee_types ft
        WHERE c.id = $2 AND c.school_id = $1 AND ft.id = $3 AND ft.school_id = $1
       ON CONFLICT (class_id, fee_type_id) DO UPDATE SET amount_minor = EXCLUDED.amount_minor, frequency = EXCLUDED.frequency
       RETURNING *`,
      [req.user.schoolId, b.classId, b.feeTypeId, b.amountMinor, b.frequency],
    );
    if (!rows[0]) throw notFound('Class or fee type');
    await audit(app.db, { schoolId: req.user.schoolId, actorId: req.user.sub, action: 'fee_structure.upsert', entity: 'fee_structures', entityId: rows[0].id, after: b });
    return rows[0];
  });

  // ---------------------------------------------------------- families & students
  app.post('/families', adminOrAccounts, async (req, reply) => {
    const b = NewFamily.parse(req.body);
    const family = await withTx(app.db, async (tx) => {
      const { rows } = await tx.query(
        `INSERT INTO families (school_id, family_code, guardian_name, guardian_national_id, guardian_phone)
         VALUES ($1,$2,$3,$4,$5) RETURNING *`,
        [req.user.schoolId, b.familyCode, b.guardianName, b.guardianNationalId, b.guardianPhone ?? null],
      );
      for (const userId of b.guardianUserIds) {
        const ok = await tx.query(
          `INSERT INTO family_guardians (family_id, user_id)
           SELECT $1, id FROM users WHERE id = $2 AND school_id = $3 AND role = 'parent'`,
          [rows[0].id, userId, req.user.schoolId],
        );
        if (!ok.rowCount) throw badRequest('invalid_guardian', `User ${userId} is not a parent account in this school`);
      }
      return rows[0];
    });
    return reply.status(201).send(family);
  });

  /** Suggests an existing family when a new admission's guardian ID matches (sibling linking). */
  app.get('/families/lookup', adminOrAccounts, async (req) => {
    const { nationalId } = z.object({ nationalId: z.string().min(5) }).parse(req.query);
    const { rows } = await app.db.query(
      `SELECT f.id, f.family_code, f.guardian_name,
              COALESCE(json_agg(json_build_object('id', s.id, 'name', s.first_name || ' ' || s.last_name, 'status', s.status))
                       FILTER (WHERE s.id IS NOT NULL), '[]') AS students
         FROM families f LEFT JOIN students s ON s.family_id = f.id
        WHERE f.school_id = $1 AND regexp_replace(f.guardian_national_id, '\\D', '', 'g') = regexp_replace($2, '\\D', '', 'g')
        GROUP BY f.id`,
      [req.user.schoolId, nationalId],
    );
    return rows[0] ?? null;
  });

  app.get('/families', adminOrAccounts, async (req) => {
    const { q } = z.object({ q: z.string().optional() }).parse(req.query);
    const { rows } = await app.db.query(
      `SELECT f.id, f.family_code, f.guardian_name, f.guardian_national_id, f.guardian_phone, f.sibling_discount_override,
              COUNT(s.id) FILTER (WHERE s.status = 'active')::int AS active_children
         FROM families f LEFT JOIN students s ON s.family_id = f.id
        WHERE f.school_id = $1
          AND ($2::text IS NULL OR f.family_code ILIKE '%' || $2 || '%' OR f.guardian_name ILIKE '%' || $2 || '%'
               OR f.guardian_national_id ILIKE '%' || $2 || '%'
               OR EXISTS (SELECT 1 FROM students x WHERE x.family_id = f.id
                           AND (x.first_name || ' ' || x.last_name ILIKE '%' || $2 || '%' OR x.admission_no ILIKE '%' || $2 || '%')))
        GROUP BY f.id ORDER BY f.family_code LIMIT 500`,
      [req.user.schoolId, q?.trim() || null],
    );
    return rows;
  });

  app.get('/students', { preHandler: app.requireRole('admin', 'accountant', 'teacher') }, async (req) => {
    const q = z.object({
      q: z.string().optional(),
      classId: z.uuid().optional(),
      status: z.enum(['active', 'left', 'graduated']).optional(),
    }).parse(req.query);
    const { rows } = await app.db.query(
      `SELECT s.id, s.admission_no, s.first_name, s.last_name, s.date_of_birth, s.status, s.allergies, s.photo_url,
              c.id AS class_id, c.name AS class_name, f.id AS family_id, f.family_code,
              (SELECT ic.id FROM id_cards ic WHERE ic.student_id = s.id AND ic.status = 'active') AS active_card_id,
              w.balance_minor AS wallet_balance_minor
         FROM students s
         JOIN families f ON f.id = s.family_id
         LEFT JOIN classes c ON c.id = s.class_id
         LEFT JOIN wallets w ON w.student_id = s.id
        WHERE s.school_id = $1
          AND ($2::text IS NULL OR s.first_name || ' ' || s.last_name ILIKE '%' || $2 || '%' OR s.admission_no ILIKE '%' || $2 || '%')
          AND ($3::uuid IS NULL OR s.class_id = $3)
          AND ($4::student_status IS NULL OR s.status = $4)
        ORDER BY c.level NULLS LAST, s.last_name, s.first_name LIMIT 1000`,
      [req.user.schoolId, q.q?.trim() || null, q.classId ?? null, q.status ?? null],
    );
    return rows;
  });

  app.get('/students/:id', { preHandler: app.requireRole('admin', 'accountant', 'teacher') }, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const { rows } = await app.db.query(
      `SELECT s.*, c.name AS class_name, f.family_code, sc.name AS school_name,
              (SELECT ic.id FROM id_cards ic WHERE ic.student_id = s.id AND ic.status = 'active') AS active_card_id,
              (SELECT ic.issued_at FROM id_cards ic WHERE ic.student_id = s.id AND ic.status = 'active') AS card_issued_at
         FROM students s JOIN families f ON f.id = s.family_id JOIN schools sc ON sc.id = s.school_id
         LEFT JOIN classes c ON c.id = s.class_id
        WHERE s.id = $1 AND s.school_id = $2`,
      [id, req.user.schoolId],
    );
    if (!rows[0]) throw notFound('Student');
    return rows[0];
  });

  app.get('/fee-structures', adminOrAccounts, async (req) => {
    const { rows } = await app.db.query(
      `SELECT fs.id, fs.class_id, fs.fee_type_id, fs.amount_minor, fs.frequency
         FROM fee_structures fs WHERE fs.school_id = $1`,
      [req.user.schoolId],
    );
    return rows;
  });

  /** Headline numbers for the admin dashboard. */
  app.get('/dashboard/summary', adminOrAccounts, async (req) => {
    const school = await app.db.query<{ timezone: string; name: string; currency: string }>(
      'SELECT name, timezone, currency FROM schools WHERE id = $1',
      [req.user.schoolId],
    );
    const tz = school.rows[0].timezone;
    const { rows } = await app.db.query(
      `SELECT
         (SELECT COUNT(*)::int FROM students WHERE school_id = $1 AND status = 'active') AS active_students,
         (SELECT COUNT(*)::int FROM families WHERE school_id = $1) AS families,
         (SELECT COALESCE(SUM(total_minor - paid_minor), 0) FROM invoices
           WHERE school_id = $1 AND status IN ('unpaid', 'partial')) AS outstanding_minor,
         (SELECT COUNT(*)::int FROM invoices
           WHERE school_id = $1 AND status IN ('unpaid', 'partial') AND due_date < (now() AT TIME ZONE $2)::date) AS overdue_invoices,
         (SELECT COALESCE(SUM(amount_minor), 0) FROM payments
           WHERE school_id = $1 AND invoice_id IS NOT NULL
             AND date_trunc('month', paid_at AT TIME ZONE $2) = date_trunc('month', now() AT TIME ZONE $2)) AS collected_this_month_minor,
         (SELECT COALESCE(-SUM(amount_minor), 0) FROM invoice_lines l JOIN invoices i ON i.id = l.invoice_id
           WHERE i.school_id = $1 AND l.kind = 'sibling_discount' AND i.status <> 'void'
             AND i.period = date_trunc('month', now() AT TIME ZONE $2)::date) AS sibling_discount_this_month_minor,
         (SELECT COUNT(DISTINCT student_id)::int FROM scan_events
           WHERE school_id = $1 AND kind = 'gate_in' AND (scanned_at AT TIME ZONE $2)::date = (now() AT TIME ZONE $2)::date) AS present_today,
         (SELECT COALESCE(-SUM(amount_minor), 0) FROM wallet_transactions
           WHERE school_id = $1 AND type = 'purchase' AND (occurred_at AT TIME ZONE $2)::date = (now() AT TIME ZONE $2)::date) AS canteen_sales_today_minor,
         (SELECT COUNT(*)::int FROM wallet_transactions WHERE school_id = $1 AND flagged IS NOT NULL
           AND occurred_at > now() - interval '7 days') AS flagged_purchases_week`,
      [req.user.schoolId, tz],
    );
    return { school: school.rows[0], ...rows[0] };
  });

  app.get('/families/:id', adminOrAccounts, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const f = await app.db.query('SELECT * FROM families WHERE id = $1 AND school_id = $2', [id, req.user.schoolId]);
    if (!f.rows[0]) throw notFound('Family');
    const s = await app.db.query(
      `SELECT s.*, c.name AS class_name FROM students s LEFT JOIN classes c ON c.id = s.class_id
        WHERE s.family_id = $1 ORDER BY s.date_of_birth`,
      [id],
    );
    return { ...f.rows[0], students: s.rows };
  });

  /** Per-family sibling discount override (staff children, hardship). null clears it. */
  app.put('/families/:id/sibling-discount', admin, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const b = z.object({ value: z.number().nonnegative().nullable(), reason: z.string().min(3) }).parse(req.body);
    return withTx(app.db, async (tx) => {
      const before = await tx.query(
        'SELECT sibling_discount_override, sibling_discount_override_reason FROM families WHERE id = $1 AND school_id = $2 FOR UPDATE',
        [id, req.user.schoolId],
      );
      if (!before.rows[0]) throw notFound('Family');
      const { rows } = await tx.query(
        `UPDATE families SET sibling_discount_override = $2, sibling_discount_override_reason = $3
          WHERE id = $1 RETURNING id, sibling_discount_override, sibling_discount_override_reason`,
        [id, b.value, b.value === null ? null : b.reason],
      );
      await audit(tx, {
        schoolId: req.user.schoolId, actorId: req.user.sub, action: 'family.sibling_discount_override',
        entity: 'families', entityId: id, before: before.rows[0], after: rows[0], reason: b.reason,
      });
      return rows[0];
    });
  });

  app.post('/students', adminOrAccounts, async (req, reply) => {
    const b = NewStudent.parse(req.body);
    const student = await withTx(app.db, async (tx) => {
      const { rows } = await tx.query(
        `INSERT INTO students (school_id, family_id, class_id, admission_no, first_name, last_name, date_of_birth, admitted_on, allergies)
         SELECT $1, f.id, c.id, $4, $5, $6, $7, COALESCE($8::date, CURRENT_DATE), $9
           FROM families f, classes c
          WHERE f.id = $2 AND f.school_id = $1 AND c.id = $3 AND c.school_id = $1
         RETURNING *`,
        [req.user.schoolId, b.familyId, b.classId, b.admissionNo, b.firstName, b.lastName, b.dateOfBirth, b.admittedOn ?? null, b.allergies],
      );
      if (!rows[0]) throw notFound('Family or class');
      await ensureWallet(tx, req.user.schoolId, rows[0].id);
      return rows[0];
    });
    return reply.status(201).send(student);
  });

  app.patch('/students/:id', adminOrAccounts, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const b = z.object({
      classId: z.uuid().optional(),
      status: z.enum(['active', 'left', 'graduated']).optional(),
      allergies: z.array(z.string()).optional(),
    }).parse(req.body);
    const { rows } = await app.db.query(
      `UPDATE students SET class_id = COALESCE($3, class_id), status = COALESCE($4::student_status, status),
              allergies = COALESCE($5, allergies)
        WHERE id = $1 AND school_id = $2 RETURNING *`,
      [id, req.user.schoolId, b.classId ?? null, b.status ?? null, b.allergies ?? null],
    );
    if (!rows[0]) throw notFound('Student');
    await audit(app.db, { schoolId: req.user.schoolId, actorId: req.user.sub, action: 'student.update', entity: 'students', entityId: id, after: b });
    return rows[0];
  });

  app.post('/scholarships', admin, async (req, reply) => {
    const b = z.object({
      studentId: z.uuid(),
      feeTypeId: z.uuid().nullable().default(null),
      percent: z.number().gt(0).max(100),
      reason: z.string().min(3),
      validFrom: date,
      validTo: date.nullable().default(null),
    }).parse(req.body);
    const { rows } = await app.db.query(
      `INSERT INTO scholarships (school_id, student_id, fee_type_id, percent, reason, valid_from, valid_to)
       SELECT $1, s.id, $3, $4, $5, $6, $7 FROM students s WHERE s.id = $2 AND s.school_id = $1
       RETURNING *`,
      [req.user.schoolId, b.studentId, b.feeTypeId, b.percent, b.reason, b.validFrom, b.validTo],
    );
    if (!rows[0]) throw notFound('Student');
    await audit(app.db, { schoolId: req.user.schoolId, actorId: req.user.sub, action: 'scholarship.create', entity: 'scholarships', entityId: rows[0].id, after: b, reason: b.reason });
    return reply.status(201).send(rows[0]);
  });

  // ---------------------------------------------------------- sibling discount policy
  app.get('/settings/sibling-discount', adminOrAccounts, async (req) => {
    const today = new Date().toISOString().slice(0, 10);
    const current = await getPolicyFor(app.db, req.user.schoolId, today);
    const { rows } = await app.db.query(
      'SELECT * FROM sibling_discount_policies WHERE school_id = $1 ORDER BY effective_from DESC',
      [req.user.schoolId],
    );
    return { current, history: rows.map(policyFromRow) };
  });

  app.put('/settings/sibling-discount', admin, async (req) => {
    const b = SiblingPolicyInput.parse(req.body);
    const effectiveFrom = b.effectiveFrom ?? firstOfNextMonth();
    if (!/-01$/.test(effectiveFrom)) throw badRequest('invalid_effective_from', 'effectiveFrom must be the first day of a month');

    return withTx(app.db, async (tx) => {
      const before = await getPolicyFor(tx, req.user.schoolId, effectiveFrom);
      const { rows } = await tx.query(
        `INSERT INTO sibling_discount_policies
           (school_id, effective_from, enabled, value_type, default_value, position_values, full_fee_rule,
            stacking_rule, max_combined_percent, rounding_unit_minor, created_by)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)
         ON CONFLICT (school_id, effective_from) DO UPDATE SET
           enabled = EXCLUDED.enabled, value_type = EXCLUDED.value_type, default_value = EXCLUDED.default_value,
           position_values = EXCLUDED.position_values, full_fee_rule = EXCLUDED.full_fee_rule,
           stacking_rule = EXCLUDED.stacking_rule, max_combined_percent = EXCLUDED.max_combined_percent,
           rounding_unit_minor = EXCLUDED.rounding_unit_minor, created_by = EXCLUDED.created_by, created_at = now()
         RETURNING *`,
        [req.user.schoolId, effectiveFrom, b.enabled, b.valueType, b.defaultValue, b.positionValues, b.fullFeeRule,
         b.stackingRule, b.maxCombinedPercent, b.roundingUnitMinor, req.user.sub],
      );
      const after = policyFromRow(rows[0]);
      await audit(tx, {
        schoolId: req.user.schoolId, actorId: req.user.sub, action: 'sibling_policy.set',
        entity: 'sibling_discount_policies', entityId: after.id, before, after, reason: b.reason,
      });
      return after;
    });
  });

  // ---------------------------------------------------------- canteen catalogue
  app.post('/pos/items', admin, async (req, reply) => {
    const b = z.object({
      name: z.string().min(1),
      category: z.string().min(1),
      priceMinor: money,
      allergens: z.array(z.string()).default([]),
    }).parse(req.body);
    const { rows } = await app.db.query(
      'INSERT INTO pos_items (school_id, name, category, price_minor, allergens) VALUES ($1,$2,$3,$4,$5) RETURNING *',
      [req.user.schoolId, b.name, b.category, b.priceMinor, b.allergens],
    );
    return reply.status(201).send(rows[0]);
  });

  app.get('/audit-log', admin, async (req) => {
    const { entity } = z.object({ entity: z.string().optional() }).parse(req.query);
    const { rows } = await app.db.query(
      `SELECT a.*, u.full_name AS actor_name FROM audit_log a LEFT JOIN users u ON u.id = a.actor_id
        WHERE a.school_id = $1 AND ($2::text IS NULL OR a.entity = $2)
        ORDER BY a.id DESC LIMIT 200`,
      [req.user.schoolId, entity ?? null],
    );
    return rows;
  });
}

function firstOfNextMonth(): string {
  const d = new Date();
  const next = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth() + 1, 1));
  return next.toISOString().slice(0, 10);
}
