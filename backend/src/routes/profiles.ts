import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { withTx } from '../db/pool.js';
import { audit } from '../lib/events.js';
import { forbidden, notFound } from '../lib/errors.js';
import type { AuthUser } from '../app.js';

const BLOOD_GROUPS = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'] as const;
const phone = z.string().trim().regex(/^\+?[0-9][0-9 -]{6,18}$/, 'Use a phone number like 0300 1234567 or +92 300 1234567');
const text = (max: number) => z.string().trim().max(max).nullable().transform((v) => (v ? v : null));
const isoDate = z.string().regex(/^\d{4}-\d{2}-\d{2}$/, 'Use YYYY-MM-DD');

const MAX_CONTACTS = 6;

/**
 * Student profiles.
 * - Personal details (name, date of birth, B-Form, address…): the office.
 * - Health and emergency contacts: the office and the child's parents, who know them best.
 * - Teachers read the profiles of the children they teach, so allergies, conditions and
 *   emergency numbers are at hand in class.
 * Every change is in the audit log with who made it.
 */
export default async function profileRoutes(app: FastifyInstance) {
  const anyone = { preHandler: app.requireRole('parent', 'teacher', 'admin', 'accountant') };
  const office = { preHandler: app.requireRole('admin', 'accountant') };
  const keepers = { preHandler: app.requireRole('parent', 'admin', 'accountant') };

  /** Checks the person may see this child; returns the family. */
  async function access(user: AuthUser, studentId: string): Promise<{ familyId: string }> {
    if (user.role === 'teacher') {
      const { rows } = await app.db.query<{ family_id: string; teaches: boolean }>(
        `SELECT s.family_id, EXISTS (SELECT 1 FROM class_teachers ct WHERE ct.class_id = s.class_id AND ct.user_id = $3) AS teaches
           FROM students s WHERE s.id = $1 AND s.school_id = $2`,
        [studentId, user.schoolId, user.sub],
      );
      if (!rows[0]) throw notFound('Student');
      if (!rows[0].teaches) throw forbidden('You do not teach this student');
      return { familyId: rows[0].family_id };
    }
    return app.assertStudentAccess(user, studentId);
  }

  async function profile(user: AuthUser, id: string) {
    const { rows } = await app.db.query(
      `SELECT s.id, s.first_name, s.last_name, s.admission_no, s.date_of_birth::text AS date_of_birth,
              s.admitted_on::text AS admitted_on, s.status, s.photo_url, s.gender, s.blood_group, s.b_form_no,
              s.home_address, s.previous_school, s.allergies, s.medical_conditions, s.medications,
              s.doctor_name, s.doctor_phone, s.profile_updated_at, u.full_name AS updated_by, u.role AS updated_by_role,
              c.name AS class_name, f.id AS family_id, f.family_code, f.guardian_name, f.guardian_phone
         FROM students s
         JOIN families f ON f.id = s.family_id
         LEFT JOIN classes c ON c.id = s.class_id
         LEFT JOIN users u ON u.id = s.profile_updated_by
        WHERE s.id = $1 AND s.school_id = $2`,
      [id, user.schoolId],
    );
    const s = rows[0];
    if (!s) throw notFound('Student');
    const [guardians, contacts] = await Promise.all([
      app.db.query(
        `SELECT u.full_name AS name, fg.relation, u.phone, u.email FROM family_guardians fg
           JOIN users u ON u.id = fg.user_id AND u.is_active WHERE fg.family_id = $1 ORDER BY u.full_name`,
        [s.family_id],
      ),
      app.db.query(
        'SELECT id, name, relation, phone, can_collect FROM emergency_contacts WHERE family_id = $1 ORDER BY position',
        [s.family_id],
      ),
    ]);
    const isOffice = user.role === 'admin' || user.role === 'accountant';
    return {
      student: {
        id: s.id,
        firstName: s.first_name,
        lastName: s.last_name,
        admissionNo: s.admission_no,
        className: s.class_name,
        dateOfBirth: s.date_of_birth,
        admittedOn: s.admitted_on,
        status: s.status,
        photoUrl: s.photo_url,
        gender: s.gender,
        bFormNo: s.b_form_no,
        homeAddress: s.home_address,
        previousSchool: s.previous_school,
      },
      health: {
        allergies: s.allergies,
        bloodGroup: s.blood_group,
        conditions: s.medical_conditions,
        medications: s.medications,
        doctorName: s.doctor_name,
        doctorPhone: s.doctor_phone,
      },
      family: {
        id: s.family_id,
        familyCode: s.family_code,
        guardianName: s.guardian_name,
        guardianPhone: s.guardian_phone,
        guardians: guardians.rows,
      },
      contacts: contacts.rows.map((c) => ({ id: c.id, name: c.name, relation: c.relation, phone: c.phone, canCollect: c.can_collect })),
      updated: s.profile_updated_at ? { at: s.profile_updated_at, by: s.updated_by, byParent: s.updated_by_role === 'parent' } : null,
      canEdit: { details: isOffice, health: isOffice || user.role === 'parent', contacts: isOffice || user.role === 'parent' },
    };
  }

  async function touch(q: { query: typeof app.db.query }, user: AuthUser, id: string) {
    await q.query('UPDATE students SET profile_updated_at = now(), profile_updated_by = $2 WHERE id = $1', [id, user.sub]);
  }

  app.get('/students/:id/profile', anyone, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    await access(req.user, id);
    return profile(req.user, id);
  });

  /** Official details: the office only. */
  app.put('/students/:id/profile/details', office, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const b = z.object({
      firstName: z.string().trim().min(1).max(60),
      lastName: z.string().trim().min(1).max(60),
      dateOfBirth: isoDate,
      gender: z.enum(['male', 'female']).nullable(),
      bFormNo: text(20).refine((v) => v === null || /^\d{5}-?\d{7}-?\d$/.test(v), 'B-Form number has 13 digits, e.g. 35202-1234567-1'),
      homeAddress: text(300),
      previousSchool: text(120),
    }).parse(req.body);
    await withTx(app.db, async (tx) => {
      const before = await tx.query(
        `SELECT first_name, last_name, date_of_birth::text, gender, b_form_no, home_address, previous_school
           FROM students WHERE id = $1 AND school_id = $2 FOR UPDATE`,
        [id, req.user.schoolId],
      );
      if (!before.rows[0]) throw notFound('Student');
      await tx.query(
        `UPDATE students SET first_name = $2, last_name = $3, date_of_birth = $4, gender = $5, b_form_no = $6,
                home_address = $7, previous_school = $8 WHERE id = $1`,
        [id, b.firstName, b.lastName, b.dateOfBirth, b.gender, b.bFormNo, b.homeAddress, b.previousSchool],
      );
      await touch(tx, req.user, id);
      await audit(tx, { schoolId: req.user.schoolId, actorId: req.user.sub, action: 'student.details', entity: 'students', entityId: id, before: before.rows[0], after: b });
    });
    return profile(req.user, id);
  });

  /** Health: the office and the child's parents. */
  app.put('/students/:id/profile/health', keepers, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    await access(req.user, id);
    const b = z.object({
      allergies: z.array(z.string().trim().min(1).max(40)).max(12).transform((a) => [...new Set(a.map((x) => x.toLowerCase()))]),
      bloodGroup: z.enum(BLOOD_GROUPS).nullable(),
      conditions: text(500),
      medications: text(500),
      doctorName: text(80),
      doctorPhone: phone.nullable().or(z.literal('').transform(() => null)),
    }).parse(req.body);
    await withTx(app.db, async (tx) => {
      const before = await tx.query(
        `SELECT allergies, blood_group, medical_conditions, medications, doctor_name, doctor_phone
           FROM students WHERE id = $1 FOR UPDATE`,
        [id],
      );
      await tx.query(
        `UPDATE students SET allergies = $2, blood_group = $3, medical_conditions = $4, medications = $5,
                doctor_name = $6, doctor_phone = $7 WHERE id = $1`,
        [id, b.allergies, b.bloodGroup, b.conditions, b.medications, b.doctorName, b.doctorPhone],
      );
      await touch(tx, req.user, id);
      await audit(tx, { schoolId: req.user.schoolId, actorId: req.user.sub, action: 'student.health', entity: 'students', entityId: id, before: before.rows[0], after: b });
    });
    return profile(req.user, id);
  });

  /** Emergency contacts for the whole family (all the brothers and sisters). */
  app.put('/students/:id/contacts', keepers, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const { familyId } = await access(req.user, id);
    const { contacts } = z.object({
      contacts: z.array(z.object({
        name: z.string().trim().min(2, 'Write the contact\'s name').max(80),
        relation: z.string().trim().min(2, 'Write how they are related, e.g. uncle').max(40),
        phone,
        canCollect: z.boolean().default(false),
      })).max(MAX_CONTACTS, `Add up to ${MAX_CONTACTS} contacts`),
    }).parse(req.body);
    await withTx(app.db, async (tx) => {
      const before = await tx.query('SELECT name, relation, phone, can_collect FROM emergency_contacts WHERE family_id = $1 ORDER BY position', [familyId]);
      await tx.query('DELETE FROM emergency_contacts WHERE family_id = $1', [familyId]);
      for (const [i, c] of contacts.entries()) {
        await tx.query(
          'INSERT INTO emergency_contacts (family_id, name, relation, phone, can_collect, position) VALUES ($1,$2,$3,$4,$5,$6)',
          [familyId, c.name, c.relation, c.phone, c.canCollect, i + 1],
        );
      }
      await tx.query(
        `UPDATE students SET profile_updated_at = now(), profile_updated_by = $2 WHERE family_id = $1`,
        [familyId, req.user.sub],
      );
      await audit(tx, { schoolId: req.user.schoolId, actorId: req.user.sub, action: 'family.contacts', entity: 'families', entityId: familyId, before: before.rows, after: contacts });
    });
    return profile(req.user, id);
  });

  /** A class's health notes at a glance, for the teacher (trips, sports day, a supply teacher). */
  app.get('/classes/:id/health', { preHandler: app.requireRole('teacher', 'admin') }, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const { rows: cls } = await app.db.query<{ teaches: boolean }>(
      `SELECT EXISTS (SELECT 1 FROM class_teachers ct WHERE ct.class_id = c.id AND ct.user_id = $3) AS teaches
         FROM classes c WHERE c.id = $1 AND c.school_id = $2`,
      [id, req.user.schoolId, req.user.sub],
    );
    if (!cls[0]) throw notFound('Class');
    if (req.user.role === 'teacher' && !cls[0].teaches) throw forbidden('You do not teach this class');
    const { rows } = await app.db.query(
      `SELECT s.id, s.first_name || ' ' || s.last_name AS name, s.allergies, s.medical_conditions AS conditions,
              s.medications, s.blood_group,
              (SELECT ec.name || ' (' || ec.relation || ') ' || ec.phone FROM emergency_contacts ec
                WHERE ec.family_id = s.family_id ORDER BY ec.position LIMIT 1) AS first_contact
         FROM students s
        WHERE s.class_id = $1 AND s.status = 'active'
          AND (cardinality(s.allergies) > 0 OR s.medical_conditions IS NOT NULL OR s.medications IS NOT NULL)
        ORDER BY s.first_name, s.last_name`,
      [id],
    );
    return rows.map((r) => ({
      id: r.id, name: r.name, allergies: r.allergies, conditions: r.conditions, medications: r.medications,
      bloodGroup: r.blood_group, firstContact: r.first_contact,
    }));
  });
}
