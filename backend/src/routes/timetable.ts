import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { withTx } from '../db/pool.js';
import { audit, notifyClassFamilies } from '../lib/events.js';
import { badRequest, conflict, forbidden, notFound } from '../lib/errors.js';
import type { AuthUser } from '../app.js';

const DAY_NAMES = ['', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const hhmm = z.string().regex(/^([01]\d|2[0-3]):[0-5]\d$/, 'Use HH:MM, 24-hour');
const weekday = z.coerce.number().int().min(1).max(7);
const position = z.coerce.number().int().min(1).max(20);

interface Bell {
  position: number;
  label: string | null;
  startsAt: string;
  endsAt: string;
  isBreak: boolean;
}
interface Day {
  weekday: number;
  bells: Bell[];
}

/**
 * Timetables. The office sets the bell schedule (day by day, so a short Friday fits) and fills each
 * class's week; a teacher can never be put in two classes at once. Parents see their child's week,
 * teachers see their own.
 */
export default async function timetableRoutes(app: FastifyInstance) {
  const teacher = { preHandler: app.requireRole('admin', 'teacher') };
  const admin = { preHandler: app.requireRole('admin') };
  const anyone = { preHandler: app.requireRole() };

  async function bells(schoolId: string): Promise<Day[]> {
    const { rows } = await app.db.query<Bell & { weekday: number }>(
      `SELECT weekday, position, label, to_char(starts_at, 'HH24:MI') AS "startsAt", to_char(ends_at, 'HH24:MI') AS "endsAt", is_break AS "isBreak"
         FROM timetable_bells WHERE school_id = $1 ORDER BY weekday, position`,
      [schoolId],
    );
    const days: Day[] = [];
    for (const { weekday, ...b } of rows) {
      if (days.at(-1)?.weekday !== weekday) days.push({ weekday, bells: [] });
      days.at(-1)!.bells.push(b);
    }
    return days;
  }

  /** Today's weekday and time at the school, so apps can show "now" and "next" in the school's time zone. */
  async function schoolNow(schoolId: string) {
    const { rows } = await app.db.query<{ weekday: number; time: string; date: string }>(
      `SELECT extract(isodow FROM now() AT TIME ZONE timezone)::int AS weekday,
              to_char(now() AT TIME ZONE timezone, 'HH24:MI') AS time,
              (now() AT TIME ZONE timezone)::date::text AS date
         FROM schools WHERE id = $1`,
      [schoolId],
    );
    return rows[0];
  }

  /** Holidays from the school calendar in the coming week, so apps can say "No school today". */
  async function holidays(schoolId: string, from: string) {
    const { rows } = await app.db.query(
      `SELECT title, starts_on::text AS "startsOn", ends_on::text AS "endsOn" FROM calendar_events
        WHERE school_id = $1 AND kind = 'holiday' AND ends_on >= $2::date AND starts_on <= $2::date + 7 ORDER BY starts_on`,
      [schoolId, from],
    );
    return rows;
  }

  async function classSlots(classId: string) {
    const { rows } = await app.db.query(
      `SELECT t.weekday, t.position, t.subject, t.room, t.teacher_id AS "teacherId", u.full_name AS "teacherName"
         FROM timetable_slots t LEFT JOIN users u ON u.id = t.teacher_id
        WHERE t.class_id = $1 ORDER BY t.weekday, t.position`,
      [classId],
    );
    return rows;
  }

  async function classOf(user: AuthUser, classId: string) {
    const { rows } = await app.db.query<{ id: string; name: string; assigned: boolean }>(
      `SELECT c.id, c.name, EXISTS (SELECT 1 FROM class_teachers ct WHERE ct.class_id = c.id AND ct.user_id = $3) AS assigned
         FROM classes c WHERE c.id = $1 AND c.school_id = $2`,
      [classId, user.schoolId, user.sub],
    );
    if (!rows[0]) throw notFound('Class');
    return rows[0];
  }

  // ------------------------------------------------------------ bell schedule

  app.get('/timetable/bells', anyone, async (req) => ({ days: await bells(req.user.schoolId) }));

  /**
   * Replaces the bell schedule. A weekday left out is not a school day: its lessons are removed.
   * Periods keep their number, so changing a time keeps every class's lessons in place.
   */
  app.put('/timetable/bells', admin, async (req) => {
    const b = z
      .object({
        days: z
          .array(
            z.object({
              weekday,
              bells: z
                .array(z.object({ label: z.string().trim().max(40).nullish(), startsAt: hhmm, endsAt: hhmm, isBreak: z.boolean().default(false) }))
                .min(1)
                .max(20),
            }),
          )
          .max(7),
      })
      .parse(req.body);
    const seen = new Set<number>();
    for (const d of b.days) {
      if (seen.has(d.weekday)) throw badRequest('duplicate_day', `${DAY_NAMES[d.weekday]} is listed twice`);
      seen.add(d.weekday);
      let last = '00:00';
      for (const [i, bell] of d.bells.entries()) {
        const what = `${DAY_NAMES[d.weekday]}, ${bell.label || `period ${i + 1}`}`;
        if (bell.endsAt <= bell.startsAt) throw badRequest('bad_time', `${what}: the end time must be after the start time`);
        if (bell.startsAt < last) throw badRequest('overlap', `${what} starts before the one above it ends`);
        last = bell.endsAt;
      }
    }
    const school = req.user.schoolId;
    await withTx(app.db, async (tx) => {
      await tx.query('DELETE FROM timetable_bells WHERE school_id = $1 AND NOT (weekday = ANY($2::smallint[]))', [school, [...seen]]);
      for (const d of b.days) {
        await tx.query('DELETE FROM timetable_bells WHERE school_id = $1 AND weekday = $2 AND position > $3', [school, d.weekday, d.bells.length]);
        for (const [i, bell] of d.bells.entries()) {
          await tx.query(
            `INSERT INTO timetable_bells (school_id, weekday, position, label, starts_at, ends_at, is_break) VALUES ($1,$2,$3,$4,$5,$6,$7)
             ON CONFLICT (school_id, weekday, position) DO UPDATE
               SET label = EXCLUDED.label, starts_at = EXCLUDED.starts_at, ends_at = EXCLUDED.ends_at, is_break = EXCLUDED.is_break`,
            [school, d.weekday, i + 1, bell.label || null, bell.startsAt, bell.endsAt, bell.isBreak],
          );
        }
        // A period turned into a break cannot hold a lesson.
        await tx.query(
          `DELETE FROM timetable_slots t USING timetable_bells b
            WHERE b.school_id = $1 AND b.weekday = $2 AND b.is_break AND t.school_id = b.school_id AND t.weekday = b.weekday AND t.position = b.position`,
          [school, d.weekday],
        );
      }
      await audit(tx, { schoolId: school, actorId: req.user.sub, action: 'timetable.bells', entity: 'schools', entityId: school, after: b.days });
    });
    return { days: await bells(school) };
  });

  // ------------------------------------------------------------ office: class timetables

  /** Every class with how much of its week is filled in. */
  app.get('/timetable/classes', admin, async (req) => {
    const { rows } = await app.db.query(
      `SELECT c.id, c.name, c.level,
              (SELECT count(*)::int FROM timetable_slots t WHERE t.class_id = c.id) AS filled,
              (SELECT count(*)::int FROM timetable_bells b WHERE b.school_id = c.school_id AND NOT b.is_break) AS periods
         FROM classes c WHERE c.school_id = $1 ORDER BY c.level, c.name`,
      [req.user.schoolId],
    );
    return rows;
  });

  /** Subjects already in use at the school, to suggest while filling a timetable. */
  app.get('/timetable/subjects', admin, async (req) => {
    const { rows } = await app.db.query<{ subject: string }>(
      `SELECT subject FROM (
         SELECT subject FROM timetable_slots WHERE school_id = $1
         UNION SELECT p.subject FROM exam_papers p JOIN exams e ON e.id = p.exam_id WHERE e.school_id = $1
         UNION SELECT subject FROM homework WHERE school_id = $1
       ) s ORDER BY subject`,
      [req.user.schoolId],
    );
    return rows.map((r) => r.subject);
  });

  /**
   * One class's week. The office also gets `busy`: when each teacher is already in another class,
   * so the cell editor can show who is free.
   */
  app.get('/classes/:id/timetable', teacher, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const c = await classOf(req.user, id);
    if (req.user.role !== 'admin' && !c.assigned) throw forbidden('You do not teach this class');
    const out: Record<string, unknown> = { classId: c.id, className: c.name, days: await bells(req.user.schoolId), slots: await classSlots(id) };
    if (req.user.role === 'admin') {
      const busy = await app.db.query(
        `SELECT t.teacher_id AS "teacherId", t.weekday, t.position, c.name AS "className"
           FROM timetable_slots t JOIN classes c ON c.id = t.class_id
          WHERE t.school_id = $1 AND t.class_id <> $2 AND t.teacher_id IS NOT NULL`,
        [req.user.schoolId, id],
      );
      out.busy = busy.rows;
    }
    return out;
  });

  /** Sets one lesson. */
  app.put('/classes/:id/timetable/:weekday/:position', admin, async (req) => {
    const p = z.object({ id: z.uuid(), weekday, position }).parse(req.params);
    const b = z
      .object({
        subject: z.string().trim().min(1, 'Choose a subject').max(60),
        teacherId: z.uuid().nullish(),
        room: z.string().trim().max(40).nullish(),
      })
      .parse(req.body);
    const school = req.user.schoolId;
    const c = await classOf(req.user, p.id);
    const bell = await app.db.query<{ is_break: boolean }>(
      'SELECT is_break FROM timetable_bells WHERE school_id = $1 AND weekday = $2 AND position = $3',
      [school, p.weekday, p.position],
    );
    if (!bell.rows[0]) throw badRequest('no_period', `There is no period ${p.position} on ${DAY_NAMES[p.weekday]}. Set the bell times first.`);
    if (bell.rows[0].is_break) throw badRequest('is_break', 'That period is a break');
    if (b.teacherId) {
      const t = await app.db.query<{ full_name: string }>(
        `SELECT full_name FROM users WHERE id = $1 AND school_id = $2 AND role IN ('teacher', 'admin') AND is_active`,
        [b.teacherId, school],
      );
      if (!t.rows[0]) throw badRequest('not_teacher', 'Choose one of the school\'s teachers');
      const clash = await app.db.query<{ name: string }>(
        `SELECT c.name FROM timetable_slots s JOIN classes c ON c.id = s.class_id
          WHERE s.teacher_id = $1 AND s.weekday = $2 AND s.position = $3 AND s.class_id <> $4`,
        [b.teacherId, p.weekday, p.position, p.id],
      );
      if (clash.rows[0]) {
        throw conflict('teacher_busy', `${t.rows[0].full_name} already teaches ${clash.rows[0].name} on ${DAY_NAMES[p.weekday]} in period ${p.position}`);
      }
    }
    const { rows } = await app.db.query(
      `INSERT INTO timetable_slots (school_id, class_id, weekday, position, subject, teacher_id, room, updated_by)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8)
       ON CONFLICT (class_id, weekday, position) DO UPDATE
         SET subject = EXCLUDED.subject, teacher_id = EXCLUDED.teacher_id, room = EXCLUDED.room,
             updated_by = EXCLUDED.updated_by, updated_at = now()
       RETURNING weekday, position, subject, room, teacher_id AS "teacherId",
                 (SELECT full_name FROM users WHERE id = teacher_id) AS "teacherName"`,
      [school, p.id, p.weekday, p.position, b.subject, b.teacherId ?? null, b.room || null, req.user.sub],
    );
    await audit(app.db, { schoolId: school, actorId: req.user.sub, action: 'timetable.set', entity: 'classes', entityId: c.id, after: { ...p, ...b } });
    return rows[0];
  });

  app.delete('/classes/:id/timetable/:weekday/:position', admin, async (req, reply) => {
    const p = z.object({ id: z.uuid(), weekday, position }).parse(req.params);
    await classOf(req.user, p.id);
    await app.db.query('DELETE FROM timetable_slots WHERE class_id = $1 AND weekday = $2 AND position = $3', [p.id, p.weekday, p.position]);
    return reply.status(204).send();
  });

  /** Copies one day's lessons to other days of the same class (only where those periods are lessons and the teacher is free). */
  app.post('/classes/:id/timetable/copy-day', admin, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const b = z.object({ from: weekday, to: z.array(weekday).min(1).max(6) }).parse(req.body);
    await classOf(req.user, id);
    const school = req.user.schoolId;
    return withTx(app.db, async (tx) => {
      let copied = 0;
      let skipped = 0;
      const src = await tx.query<{ position: number; subject: string; teacher_id: string | null; room: string | null }>(
        'SELECT position, subject, teacher_id, room FROM timetable_slots WHERE class_id = $1 AND weekday = $2',
        [id, b.from],
      );
      for (const day of b.to.filter((d) => d !== b.from)) {
        await tx.query('DELETE FROM timetable_slots WHERE class_id = $1 AND weekday = $2', [id, day]);
        for (const s of src.rows) {
          const r = await tx.query(
            `INSERT INTO timetable_slots (school_id, class_id, weekday, position, subject, teacher_id, room, updated_by)
             SELECT $1, $2, $3, $4, $5,
                    CASE WHEN EXISTS (SELECT 1 FROM timetable_slots o WHERE o.teacher_id = $6 AND o.weekday = $3 AND o.position = $4) THEN NULL ELSE $6::uuid END,
                    $7, $8
               FROM timetable_bells b WHERE b.school_id = $1 AND b.weekday = $3 AND b.position = $4 AND NOT b.is_break`,
            [school, id, day, s.position, s.subject, s.teacher_id, s.room, req.user.sub],
          );
          if (r.rowCount) copied++;
          else skipped++;
        }
      }
      await audit(tx, { schoolId: school, actorId: req.user.sub, action: 'timetable.copy', entity: 'classes', entityId: id, after: b });
      return { copied, skipped };
    });
  });

  /** Tells the class's families that the timetable has changed. */
  app.post('/classes/:id/timetable/notify', admin, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const c = await classOf(req.user, id);
    const sent = await notifyClassFamilies(app.db, req.user.schoolId, id, {
      category: 'timetable',
      title: `New timetable for ${c.name}`,
      body: 'The class timetable has changed. Open the app to see the week.',
      ur: { title: `${c.name} کا نیا ٹائم ٹیبل`, body: 'کلاس کے ٹائم ٹیبل میں تبدیلی ہوئی ہے۔ پورے ہفتے کا شیڈول دیکھنے کے لیے ایپ کھولیں۔' },
      data: { classId: id },
    });
    return { sent };
  });

  // ------------------------------------------------------------ apps

  /** A teacher's own week across all their classes. The office may look at any teacher's week with ?userId=. */
  app.get('/teacher/timetable', teacher, async (req) => {
    const q = z.object({ userId: z.uuid().optional() }).parse(req.query);
    const who = req.user.role === 'admin' && q.userId ? q.userId : req.user.sub;
    const { rows } = await app.db.query(
      `SELECT t.weekday, t.position, t.subject, t.room, c.id AS "classId", c.name AS "className"
         FROM timetable_slots t JOIN classes c ON c.id = t.class_id
        WHERE t.teacher_id = $1 AND t.school_id = $2 ORDER BY t.weekday, t.position`,
      [who, req.user.schoolId],
    );
    const now = await schoolNow(req.user.schoolId);
    // Cover for absent teachers, from last week to next: lessons this teacher covers, who covers theirs, and when they are away.
    const [covers, coveredBy, away] = await Promise.all([
      app.db.query(
        `SELECT lc.date::text AS date, lc.position, c.id AS "classId", c.name AS "className", t.subject, t.room, u.full_name AS "absentTeacherName"
           FROM lesson_covers lc
           JOIN classes c ON c.id = lc.class_id
           JOIN timetable_slots t ON t.class_id = lc.class_id AND t.weekday = extract(isodow FROM lc.date) AND t.position = lc.position
           LEFT JOIN users u ON u.id = lc.absent_teacher_id
          WHERE lc.cover_teacher_id = $1 AND lc.date BETWEEN $2::date - 6 AND $2::date + 7 ORDER BY lc.date, lc.position`,
        [who, now.date],
      ),
      app.db.query(
        `SELECT lc.date::text AS date, lc.position, lc.class_id AS "classId", u.full_name AS "teacherName"
           FROM lesson_covers lc JOIN users u ON u.id = lc.cover_teacher_id
          WHERE lc.absent_teacher_id = $1 AND lc.date BETWEEN $2::date - 6 AND $2::date + 7`,
        [who, now.date],
      ),
      app.db.query(
        `SELECT id, starts_on::text AS "startsOn", ends_on::text AS "endsOn", periods, reason, (created_by = teacher_id) AS "selfReported"
           FROM teacher_absences WHERE teacher_id = $1 AND ends_on >= $2::date - 6 ORDER BY starts_on`,
        [who, now.date],
      ),
    ]);
    return {
      now,
      days: await bells(req.user.schoolId),
      slots: rows,
      holidays: await holidays(req.user.schoolId, now.date),
      covers: covers.rows,
      coveredBy: coveredBy.rows,
      away: away.rows,
    };
  });

  /** A child's class timetable. */
  app.get('/students/:id/timetable', anyone, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    await app.assertStudentAccess(req.user, id);
    const { rows } = await app.db.query<{ class_id: string | null; name: string | null }>(
      'SELECT s.class_id, c.name FROM students s LEFT JOIN classes c ON c.id = s.class_id WHERE s.id = $1',
      [id],
    );
    const classId = rows[0]?.class_id;
    const now = await schoolNow(req.user.schoolId);
    return {
      now,
      className: rows[0]?.name ?? null,
      days: await bells(req.user.schoolId),
      slots: classId ? await classSlots(classId) : [],
      holidays: await holidays(req.user.schoolId, now.date),
      // Who is taking a lesson while its teacher is away, this coming week.
      covers: classId
        ? (
            await app.db.query(
              `SELECT lc.date::text AS date, lc.position, u.full_name AS "teacherName"
                 FROM lesson_covers lc JOIN users u ON u.id = lc.cover_teacher_id
                WHERE lc.class_id = $1 AND lc.date BETWEEN $2::date AND $2::date + 7 ORDER BY lc.date, lc.position`,
              [classId, now.date],
            )
          ).rows
        : [],
    };
  });
}
