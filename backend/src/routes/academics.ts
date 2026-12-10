import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { withTx, type Db, type Tx } from '../db/pool.js';
import { audit, formatDate, type Alert } from '../lib/events.js';
import { UR_ATTENDANCE, urDate } from '../lib/urdu.js';
import { badRequest, forbidden, notFound } from '../lib/errors.js';
import type { AuthUser } from '../app.js';

const isoDate = z.string().regex(/^\d{4}-\d{2}-\d{2}$/, 'Use YYYY-MM-DD');
const STATUSES = ['present', 'absent', 'late', 'leave'] as const;
const EVENT_KINDS = ['holiday', 'exam', 'event', 'meeting'] as const;

const STATUS_TEXT: Record<string, string> = { absent: 'absent', late: 'late', leave: 'on leave' };

/**
 * Teachers: daily class register, homework, notices.
 * Parents: their children's homework, attendance month by month, notices, and the school calendar.
 */
export default async function academicsRoutes(app: FastifyInstance) {
  const teacher = { preHandler: app.requireRole('admin', 'teacher') };
  const admin = { preHandler: app.requireRole('admin') };
  const parent = { preHandler: app.requireRole('parent') };
  const anyone = { preHandler: app.requireRole() };

  async function schoolToday(schoolId: string): Promise<string> {
    const { rows } = await app.db.query<{ today: string }>(
      'SELECT ((now() AT TIME ZONE timezone)::date)::text AS today FROM schools WHERE id = $1',
      [schoolId],
    );
    return rows[0].today;
  }

  /** Admins may use every class of their school; teachers only the classes they are assigned to. */
  async function assertClassAccess(user: AuthUser, classId: string) {
    const { rows } = await app.db.query<{ name: string; assigned: boolean }>(
      `SELECT c.name, EXISTS (SELECT 1 FROM class_teachers ct WHERE ct.class_id = c.id AND ct.user_id = $3) AS assigned
         FROM classes c WHERE c.id = $1 AND c.school_id = $2`,
      [classId, user.schoolId, user.sub],
    );
    const c = rows[0];
    if (!c) throw notFound('Class');
    if (user.role !== 'admin' && !c.assigned) throw forbidden('You do not teach this class');
    return { name: c.name };
  }

  /** Writes one notification per guardian of every active student in the class (or the whole school). */
  async function notifyClassFamilies(
    q: Db | Tx,
    schoolId: string,
    classId: string | null,
    n: Alert,
  ) {
    await q.query(
      `INSERT INTO notifications (school_id, user_id, category, title, body, data, title_ur, body_ur)
       SELECT DISTINCT u.school_id, u.id, $3::text, $4::text, $5::text, $6::jsonb, $7::text, $8::text
         FROM students s
         JOIN family_guardians fg ON fg.family_id = s.family_id
         JOIN users u ON u.id = fg.user_id AND u.is_active
        WHERE s.school_id = $1 AND s.status = 'active' AND ($2::uuid IS NULL OR s.class_id = $2)`,
      [schoolId, classId, n.category, n.title, n.body, n.data ? JSON.stringify(n.data) : null, n.ur?.title ?? null, n.ur?.body ?? null],
    );
  }

  // ------------------------------------------------------------ teachers & classes

  app.get('/users', admin, async (req) => {
    const { role } = z.object({ role: z.enum(['admin', 'accountant', 'teacher', 'parent', 'canteen', 'gate']).optional() }).parse(req.query);
    const { rows } = await app.db.query(
      `SELECT id, email, full_name, role, is_active FROM users
        WHERE school_id = $1 AND ($2::user_role IS NULL OR role = $2) ORDER BY full_name`,
      [req.user.schoolId, role ?? null],
    );
    return rows;
  });

  /** Every class with its size and teachers, for the office's "Classes & teachers" page. */
  app.get('/class-teachers', admin, async (req) => {
    const { rows } = await app.db.query(
      `SELECT c.id, c.name, c.level,
              (SELECT count(*)::int FROM students s WHERE s.class_id = c.id AND s.status = 'active') AS students,
              coalesce((SELECT json_agg(json_build_object('id', u.id, 'name', u.full_name, 'email', u.email, 'isClassTeacher', ct.is_class_teacher)
                                  ORDER BY ct.is_class_teacher DESC, u.full_name)
                          FROM class_teachers ct JOIN users u ON u.id = ct.user_id WHERE ct.class_id = c.id), '[]') AS teachers
         FROM classes c WHERE c.school_id = $1 ORDER BY c.level, c.name`,
      [req.user.schoolId],
    );
    return rows;
  });

  app.get('/classes/:id/teachers', admin, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    await assertClassAccess(req.user, id);
    const { rows } = await app.db.query(
      `SELECT u.id, u.full_name, u.email, ct.is_class_teacher FROM class_teachers ct JOIN users u ON u.id = ct.user_id
        WHERE ct.class_id = $1 ORDER BY ct.is_class_teacher DESC, u.full_name`,
      [id],
    );
    return rows;
  });

  /** Replaces the class's teachers. */
  app.put('/classes/:id/teachers', admin, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const b = z
      .object({ teachers: z.array(z.object({ userId: z.uuid(), isClassTeacher: z.boolean().default(false) })).max(30) })
      .parse(req.body);
    await assertClassAccess(req.user, id);
    if (b.teachers.filter((t) => t.isClassTeacher).length > 1) throw badRequest('one_class_teacher', 'A class has one class teacher');
    const ids = b.teachers.map((t) => t.userId);
    const ok = await app.db.query(`SELECT id FROM users WHERE id = ANY($1::uuid[]) AND school_id = $2 AND role IN ('teacher', 'admin')`, [ids, req.user.schoolId]);
    if (ok.rowCount !== new Set(ids).size) throw badRequest('not_teacher', 'Only teachers can be assigned to a class');
    await withTx(app.db, async (tx) => {
      await tx.query('DELETE FROM class_teachers WHERE class_id = $1', [id]);
      for (const t of b.teachers) {
        await tx.query('INSERT INTO class_teachers (class_id, user_id, is_class_teacher) VALUES ($1,$2,$3)', [id, t.userId, t.isClassTeacher]);
      }
      await audit(tx, { schoolId: req.user.schoolId, actorId: req.user.sub, action: 'class.teachers', entity: 'classes', entityId: id, after: b.teachers });
    });
    return { classId: id, teachers: b.teachers.length };
  });

  /** The classes this teacher teaches (admins: every class), with today's register progress. */
  app.get('/teacher/classes', teacher, async (req) => {
    const today = await schoolToday(req.user.schoolId);
    const { rows } = await app.db.query(
      `SELECT c.id, c.name, c.level,
              COALESCE(ct.is_class_teacher, false) AS is_class_teacher,
              (SELECT count(*)::int FROM students s WHERE s.class_id = c.id AND s.status = 'active') AS student_count,
              (SELECT count(*)::int FROM attendance_records a WHERE a.class_id = c.id AND a.day = $3) AS marked_today,
              (SELECT count(*)::int FROM attendance_records a WHERE a.class_id = c.id AND a.day = $3 AND a.status = 'absent') AS absent_today
         FROM classes c
         LEFT JOIN class_teachers ct ON ct.class_id = c.id AND ct.user_id = $2
        WHERE c.school_id = $1 AND ($4 OR ct.user_id IS NOT NULL)
        ORDER BY c.level, c.name`,
      [req.user.schoolId, req.user.sub, today, req.user.role === 'admin'],
    );
    return { today, classes: rows };
  });

  // ------------------------------------------------------------ class register

  /**
   * The register for one day. Days not marked yet are pre-filled from the gate:
   * a child who scanned in is suggested as present, so the teacher only has to check the rest.
   */
  app.get('/classes/:id/attendance', teacher, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const q = z.object({ date: isoDate.optional() }).parse(req.query);
    const cls = await assertClassAccess(req.user, id);
    const day = q.date ?? (await schoolToday(req.user.schoolId));
    const { rows } = await app.db.query(
      `SELECT s.id, s.first_name || ' ' || s.last_name AS name, s.admission_no, s.photo_url,
              a.status, a.note,
              (SELECT min(se.scanned_at) FROM scan_events se
                WHERE se.student_id = s.id AND se.kind = 'gate_in'
                  AND (se.scanned_at AT TIME ZONE sc.timezone)::date = $2::date) AS arrived_at
         FROM students s
         JOIN schools sc ON sc.id = s.school_id
         LEFT JOIN attendance_records a ON a.student_id = s.id AND a.day = $2
        WHERE s.class_id = $1 AND s.status = 'active'
        ORDER BY s.first_name, s.last_name`,
      [id, day],
    );
    const holiday = await app.db.query<{ title: string }>(
      `SELECT title FROM calendar_events WHERE school_id = $1 AND kind = 'holiday' AND $2::date BETWEEN starts_on AND ends_on LIMIT 1`,
      [req.user.schoolId, day],
    );
    return {
      classId: id,
      className: cls.name,
      date: day,
      holiday: holiday.rows[0]?.title ?? null,
      taken: rows.length > 0 && rows.every((r) => r.status),
      students: rows.map((r) => ({ ...r, suggested: r.status ? null : r.arrived_at ? 'present' : null })),
    };
  });

  /** Saves the register. Parents are told when their child is marked absent, late or on leave. */
  app.put('/classes/:id/attendance', teacher, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const b = z
      .object({
        date: isoDate,
        records: z
          .array(z.object({ studentId: z.uuid(), status: z.enum(STATUSES), note: z.string().max(200).optional() }))
          .min(1)
          .max(200),
      })
      .parse(req.body);
    await assertClassAccess(req.user, id);
    const today = await schoolToday(req.user.schoolId);
    if (b.date > today) throw badRequest('future_date', 'You cannot mark attendance for a future day');

    return withTx(app.db, async (tx) => {
      const students = await tx.query<{ id: string; first_name: string; family_id: string; old: string | null }>(
        `SELECT s.id, s.first_name, s.family_id, a.status AS old
           FROM students s LEFT JOIN attendance_records a ON a.student_id = s.id AND a.day = $3
          WHERE s.id = ANY($1::uuid[]) AND s.class_id = $2 AND s.status = 'active'
          FOR UPDATE OF s`,
        [b.records.map((r) => r.studentId), id, b.date],
      );
      const byId = new Map(students.rows.map((s) => [s.id, s]));
      if (byId.size !== new Set(b.records.map((r) => r.studentId)).size) {
        throw badRequest('not_in_class', 'Every student must belong to this class');
      }
      let notified = 0;
      for (const r of b.records) {
        await tx.query(
          `INSERT INTO attendance_records (school_id, student_id, class_id, day, status, note, marked_by)
           VALUES ($1,$2,$3,$4,$5,$6,$7)
           ON CONFLICT (student_id, day) DO UPDATE
             SET status = EXCLUDED.status, note = EXCLUDED.note, class_id = EXCLUDED.class_id,
                 marked_by = EXCLUDED.marked_by, marked_at = now()`,
          [req.user.schoolId, r.studentId, id, b.date, r.status, r.note ?? null, req.user.sub],
        );
        const s = byId.get(r.studentId)!;
        // Only tell parents about a change, so saving the register twice does not alert them twice.
        if (r.status !== 'present' && r.status !== s.old) {
          const when = b.date === today ? 'today' : `on ${formatDate(b.date)}`;
          const whenUr = b.date === today ? 'آج' : `${urDate(b.date)} کو`;
          await tx.query(
            `INSERT INTO notifications (school_id, user_id, category, title, body, data, title_ur, body_ur)
             SELECT u.school_id, u.id, 'attendance', $2, $3, $4, $5, $6
               FROM family_guardians fg JOIN users u ON u.id = fg.user_id
              WHERE fg.family_id = $1 AND u.is_active`,
            [
              s.family_id,
              `${s.first_name} was marked ${STATUS_TEXT[r.status]}`,
              `${s.first_name} was marked ${STATUS_TEXT[r.status]} ${when} in the class register.${r.note ? ` Note: ${r.note}` : ''}`,
              JSON.stringify({ studentId: r.studentId, date: b.date, status: r.status }),
              `${s.first_name} ${whenUr} ${UR_ATTENDANCE[r.status]}`,
              `کلاس رجسٹر میں ${s.first_name} کو ${whenUr} ${UR_ATTENDANCE[r.status]} درج کیا گیا ہے۔${r.note ? ` نوٹ: ${r.note}` : ''}`,
            ],
          );
          notified++;
        }
      }
      return { date: b.date, saved: b.records.length, parentsNotified: notified };
    });
  });

  /** A child's attendance for one month: one entry per marked day, plus holidays and a summary. */
  app.get('/students/:id/attendance', anyone, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const q = z.object({ month: z.string().regex(/^\d{4}-\d{2}$/).optional() }).parse(req.query);
    await app.assertStudentAccess(req.user, id);
    const month = q.month ?? (await schoolToday(req.user.schoolId)).slice(0, 7);
    const from = `${month}-01`;
    const days = await app.db.query<{ day: string; status: string; note: string | null }>(
      `SELECT day::text AS day, status, note FROM attendance_records
        WHERE student_id = $1 AND day >= $2::date AND day < ($2::date + interval '1 month')
        ORDER BY day`,
      [id, from],
    );
    const holidays = await app.db.query(
      `SELECT title, kind, starts_on::text AS starts_on, ends_on::text AS ends_on FROM calendar_events
        WHERE school_id = $1 AND kind = 'holiday' AND starts_on < ($2::date + interval '1 month') AND ends_on >= $2::date
        ORDER BY starts_on`,
      [req.user.schoolId, from],
    );
    // The whole term so far, for the headline percentage.
    const year = await app.db.query<{ status: string; n: number }>(
      `SELECT status, count(*)::int AS n FROM attendance_records
        WHERE student_id = $1 AND day > (CURRENT_DATE - interval '365 days') GROUP BY status`,
      [id],
    );
    const summarize = (counts: Record<string, number>) => {
      const marked = STATUSES.reduce((t, s) => t + (counts[s] ?? 0), 0);
      const attended = (counts.present ?? 0) + (counts.late ?? 0);
      return {
        present: counts.present ?? 0,
        absent: counts.absent ?? 0,
        late: counts.late ?? 0,
        leave: counts.leave ?? 0,
        days: marked,
        percent: marked ? Math.round((attended / marked) * 1000) / 10 : null,
      };
    };
    const monthCounts: Record<string, number> = {};
    for (const d of days.rows) monthCounts[d.status] = (monthCounts[d.status] ?? 0) + 1;
    return {
      month,
      days: days.rows.map((d) => ({ date: d.day, status: d.status, note: d.note })),
      holidays: holidays.rows,
      summary: summarize(monthCounts),
      yearSummary: summarize(Object.fromEntries(year.rows.map((r) => [r.status, r.n]))),
    };
  });

  // ------------------------------------------------------------ homework

  app.get('/classes/:id/homework', teacher, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    await assertClassAccess(req.user, id);
    const { rows } = await app.db.query(
      `SELECT h.id, h.subject, h.title, h.details, h.assigned_on::text AS assigned_on, h.due_on::text AS due_on,
              u.full_name AS teacher_name, h.created_by = $2 AS mine
         FROM homework h LEFT JOIN users u ON u.id = h.created_by
        WHERE h.class_id = $1 AND h.due_on > CURRENT_DATE - 30
        ORDER BY h.due_on < CURRENT_DATE,                                 -- upcoming first
                 CASE WHEN h.due_on >= CURRENT_DATE THEN h.due_on END,    -- soonest first
                 h.due_on DESC, h.created_at DESC`,
      [id, req.user.sub],
    );
    return rows;
  });

  app.post('/classes/:id/homework', teacher, async (req, reply) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const b = z
      .object({
        subject: z.string().trim().min(1).max(60),
        title: z.string().trim().min(1).max(200),
        details: z.string().trim().max(2000).optional(),
        dueOn: isoDate,
      })
      .parse(req.body);
    const cls = await assertClassAccess(req.user, id);
    const today = await schoolToday(req.user.schoolId);
    if (b.dueOn < today) throw badRequest('due_in_past', 'The due date has already passed');
    const row = await withTx(app.db, async (tx) => {
      const { rows } = await tx.query(
        `INSERT INTO homework (school_id, class_id, subject, title, details, assigned_on, due_on, created_by)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8)
         RETURNING id, subject, title, details, assigned_on::text AS assigned_on, due_on::text AS due_on`,
        [req.user.schoolId, id, b.subject, b.title, b.details || null, today, b.dueOn, req.user.sub],
      );
      await notifyClassFamilies(tx, req.user.schoolId, id, {
        category: 'homework',
        title: `New ${b.subject} homework`,
        body: `${cls.name}: ${b.title}. Due ${formatDate(b.dueOn)}.`,
        ur: { title: `${b.subject} کا نیا ہوم ورک`, body: `${cls.name}: ${b.title}۔ آخری تاریخ ${urDate(b.dueOn)}۔` },
        data: { homeworkId: rows[0].id, classId: id },
      });
      return rows[0];
    });
    return reply.status(201).send(row);
  });

  app.delete('/homework/:id', teacher, async (req, reply) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const { rows } = await app.db.query<{ class_id: string; created_by: string | null }>(
      'SELECT class_id, created_by FROM homework WHERE id = $1 AND school_id = $2',
      [id, req.user.schoolId],
    );
    if (!rows[0]) throw notFound('Homework');
    await assertClassAccess(req.user, rows[0].class_id);
    if (req.user.role !== 'admin' && rows[0].created_by !== req.user.sub) throw forbidden('Only the teacher who set it can remove it');
    await app.db.query('DELETE FROM homework WHERE id = $1', [id]);
    return reply.status(204).send();
  });

  /** Homework for the parent's children: everything due from a week ago onwards. */
  app.get('/me/homework', parent, async (req) => {
    const { rows } = await app.db.query(
      `SELECT h.id, h.subject, h.title, h.details, h.assigned_on::text AS assigned_on, h.due_on::text AS due_on,
              c.name AS class_name, u.full_name AS teacher_name,
              array_agg(s.id ORDER BY s.date_of_birth) AS student_ids
         FROM family_guardians fg
         JOIN students s ON s.family_id = fg.family_id AND s.status = 'active'
         JOIN homework h ON h.class_id = s.class_id
         JOIN classes c ON c.id = h.class_id
         LEFT JOIN users u ON u.id = h.created_by
        WHERE fg.user_id = $1 AND h.due_on >= CURRENT_DATE - 7
        GROUP BY h.id, c.name, u.full_name
        ORDER BY h.due_on, h.subject`,
      [req.user.sub],
    );
    return rows;
  });

  // ------------------------------------------------------------ notice board

  app.post('/notices', teacher, async (req, reply) => {
    const b = z
      .object({
        title: z.string().trim().min(1).max(200),
        body: z.string().trim().min(1).max(5000),
        classId: z.uuid().optional(),
        pinned: z.boolean().default(false),
      })
      .parse(req.body);
    if (b.classId) await assertClassAccess(req.user, b.classId);
    else if (req.user.role !== 'admin') throw forbidden('Teachers post notices to their own classes');
    const row = await withTx(app.db, async (tx) => {
      const { rows } = await tx.query(
        `INSERT INTO notices (school_id, class_id, title, body, pinned, created_by) VALUES ($1,$2,$3,$4,$5,$6)
         RETURNING id, class_id, title, body, pinned, created_at`,
        [req.user.schoolId, b.classId ?? null, b.title, b.body, b.pinned && req.user.role === 'admin', req.user.sub],
      );
      await notifyClassFamilies(tx, req.user.schoolId, b.classId ?? null, {
        category: 'notice',
        title: b.title,
        body: b.body.length > 160 ? `${b.body.slice(0, 157)}…` : b.body,
        data: { noticeId: rows[0].id },
      });
      return rows[0];
    });
    return reply.status(201).send(row);
  });

  app.get('/notices', teacher, async (req) => {
    const { rows } = await app.db.query(
      `SELECT n.id, n.class_id, c.name AS class_name, n.title, n.body, n.pinned, n.created_at, u.full_name AS author
         FROM notices n LEFT JOIN classes c ON c.id = n.class_id LEFT JOIN users u ON u.id = n.created_by
        WHERE n.school_id = $1 ORDER BY n.pinned DESC, n.created_at DESC LIMIT 100`,
      [req.user.schoolId],
    );
    return rows;
  });

  /** Pin or unpin a notice (admin): pinned notices stay at the top of the board. */
  app.patch('/notices/:id', admin, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const b = z.object({ pinned: z.boolean() }).parse(req.body);
    const { rows } = await app.db.query('UPDATE notices SET pinned = $3 WHERE id = $1 AND school_id = $2 RETURNING id, pinned', [id, req.user.schoolId, b.pinned]);
    if (!rows[0]) throw notFound('Notice');
    return rows[0];
  });

  app.delete('/notices/:id', teacher, async (req, reply) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const { rows } = await app.db.query<{ created_by: string | null }>('SELECT created_by FROM notices WHERE id = $1 AND school_id = $2', [id, req.user.schoolId]);
    if (!rows[0]) throw notFound('Notice');
    if (req.user.role !== 'admin' && rows[0].created_by !== req.user.sub) throw forbidden();
    await app.db.query('DELETE FROM notices WHERE id = $1', [id]);
    return reply.status(204).send();
  });

  /** Whole-school notices plus those for the parent's children's classes. Pinned first. */
  app.get('/me/notices', parent, async (req) => {
    const { rows } = await app.db.query(
      `SELECT n.id, n.class_id, c.name AS class_name, n.title, n.body, n.pinned, n.created_at, u.full_name AS author
         FROM notices n
         LEFT JOIN classes c ON c.id = n.class_id
         LEFT JOIN users u ON u.id = n.created_by
        WHERE n.school_id = $2
          AND (n.class_id IS NULL OR n.class_id IN (
                SELECT s.class_id FROM family_guardians fg JOIN students s ON s.family_id = fg.family_id
                 WHERE fg.user_id = $1 AND s.status = 'active'))
          AND (n.pinned OR n.created_at > now() - interval '90 days')
        ORDER BY n.pinned DESC, n.created_at DESC LIMIT 50`,
      [req.user.sub, req.user.schoolId],
    );
    return rows;
  });

  // ------------------------------------------------------------ school calendar

  app.get('/calendar', anyone, async (req) => {
    const q = z.object({ from: isoDate.optional(), to: isoDate.optional() }).parse(req.query);
    const from = q.from ?? (await schoolToday(req.user.schoolId));
    const { rows } = await app.db.query(
      `SELECT id, title, kind, starts_on::text AS starts_on, ends_on::text AS ends_on, details FROM calendar_events
        WHERE school_id = $1 AND ends_on >= $2::date AND ($3::date IS NULL OR starts_on <= $3::date)
        ORDER BY starts_on, title LIMIT 200`,
      [req.user.schoolId, from, q.to ?? null],
    );
    return rows;
  });

  app.post('/calendar', admin, async (req, reply) => {
    const b = z
      .object({
        title: z.string().trim().min(1).max(200),
        kind: z.enum(EVENT_KINDS),
        startsOn: isoDate,
        endsOn: isoDate.optional(),
        details: z.string().trim().max(2000).optional(),
      })
      .parse(req.body);
    const ends = b.endsOn ?? b.startsOn;
    if (ends < b.startsOn) throw badRequest('bad_range', 'The end date is before the start date');
    const { rows } = await app.db.query(
      `INSERT INTO calendar_events (school_id, title, kind, starts_on, ends_on, details, created_by) VALUES ($1,$2,$3,$4,$5,$6,$7)
       RETURNING id, title, kind, starts_on::text AS starts_on, ends_on::text AS ends_on, details`,
      [req.user.schoolId, b.title, b.kind, b.startsOn, ends, b.details || null, req.user.sub],
    );
    return reply.status(201).send(rows[0]);
  });

  app.delete('/calendar/:id', admin, async (req, reply) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const r = await app.db.query('DELETE FROM calendar_events WHERE id = $1 AND school_id = $2', [id, req.user.schoolId]);
    if (!r.rowCount) throw notFound('Event');
    return reply.status(204).send();
  });
}
