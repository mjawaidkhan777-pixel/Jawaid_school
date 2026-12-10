import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { withTx, type Db, type Tx } from '../db/pool.js';
import { audit, notifyUser } from '../lib/events.js';
import { badRequest, conflict, forbidden, notFound } from '../lib/errors.js';
import { freeTeachers, isAway, lessonsNeedingCover, planCover, type DayData } from '../domain/cover.js';

const isoDate = z.string().regex(/^\d{4}-\d{2}-\d{2}$/, 'Use YYYY-MM-DD');
const position = z.coerce.number().int().min(1).max(20);
const MAX_DAYS = 60;

interface AbsenceRow {
  id: string;
  teacherId: string;
  teacherName: string;
  startsOn: string;
  endsOn: string;
  periods: number[] | null;
  reason: string | null;
  selfReported: boolean;
}

/** "2026-12-15" -> "Tue 15 Dec" */
function shortDate(iso: string): string {
  const d = new Date(`${iso}T00:00:00Z`);
  return d.toLocaleDateString('en-GB', { weekday: 'short', day: 'numeric', month: 'short', timeZone: 'UTC' });
}

/**
 * Cover for absent teachers. The office (or the teacher, from the Staff app) marks a teacher away;
 * the office then sees every lesson that needs cover with the teachers who are free, picks one or
 * fills them all fairly, and each cover teacher is told.
 */
export default async function coverRoutes(app: FastifyInstance) {
  const admin = { preHandler: app.requireRole('admin') };
  const teacher = { preHandler: app.requireRole('admin', 'teacher') };

  async function today(schoolId: string): Promise<string> {
    const { rows } = await app.db.query<{ d: string }>(`SELECT (now() AT TIME ZONE timezone)::date::text AS d FROM schools WHERE id = $1`, [schoolId]);
    return rows[0].d;
  }

  async function absencesOn(q: Db | Tx, schoolId: string, date: string): Promise<AbsenceRow[]> {
    const { rows } = await q.query<AbsenceRow>(
      `SELECT a.id, a.teacher_id AS "teacherId", u.full_name AS "teacherName", a.starts_on::text AS "startsOn", a.ends_on::text AS "endsOn",
              a.periods, a.reason, (a.created_by = a.teacher_id) AS "selfReported"
         FROM teacher_absences a JOIN users u ON u.id = a.teacher_id
        WHERE a.school_id = $1 AND $2::date BETWEEN a.starts_on AND a.ends_on
        ORDER BY u.full_name`,
      [schoolId, date],
    );
    return rows;
  }

  /** Everything about one school day that cover decisions need. */
  async function loadDay(q: Db | Tx, schoolId: string, date: string) {
    const meta = await q.query<{ weekday: number; holiday: string | null }>(
      `SELECT extract(isodow FROM $2::date)::int AS weekday,
              (SELECT title FROM calendar_events WHERE school_id = $1 AND kind = 'holiday' AND $2::date BETWEEN starts_on AND ends_on LIMIT 1) AS holiday`,
      [schoolId, date],
    );
    const { weekday, holiday } = meta.rows[0];
    const [bells, teachers, absences, lessons, covers, week, teaches] = await Promise.all([
      q.query<{ position: number; label: string | null; startsAt: string; endsAt: string; isBreak: boolean }>(
        `SELECT position, label, to_char(starts_at, 'HH24:MI') AS "startsAt", to_char(ends_at, 'HH24:MI') AS "endsAt", is_break AS "isBreak"
           FROM timetable_bells WHERE school_id = $1 AND weekday = $2 ORDER BY position`,
        [schoolId, weekday],
      ),
      q.query<{ id: string; name: string }>(
        `SELECT id, full_name AS name FROM users WHERE school_id = $1 AND role = 'teacher' AND is_active ORDER BY full_name`,
        [schoolId],
      ),
      absencesOn(q, schoolId, date),
      q.query<{ classId: string; className: string; position: number; subject: string; room: string | null; teacherId: string | null; teacherName: string | null }>(
        `SELECT t.class_id AS "classId", c.name AS "className", t.position, t.subject, t.room, t.teacher_id AS "teacherId", u.full_name AS "teacherName"
           FROM timetable_slots t JOIN classes c ON c.id = t.class_id LEFT JOIN users u ON u.id = t.teacher_id
          WHERE t.school_id = $1 AND t.weekday = $2 ORDER BY c.level, c.name`,
        [schoolId, weekday],
      ),
      q.query<{ classId: string; position: number; teacherId: string; teacherName: string; note: string | null }>(
        `SELECT lc.class_id AS "classId", lc.position, lc.cover_teacher_id AS "teacherId", u.full_name AS "teacherName", lc.note
           FROM lesson_covers lc JOIN users u ON u.id = lc.cover_teacher_id WHERE lc.school_id = $1 AND lc.date = $2`,
        [schoolId, date],
      ),
      q.query<{ teacherId: string; n: number }>(
        `SELECT cover_teacher_id AS "teacherId", count(*)::int AS n FROM lesson_covers
          WHERE school_id = $1 AND date BETWEEN date_trunc('week', $2::date)::date AND date_trunc('week', $2::date)::date + 6
          GROUP BY cover_teacher_id`,
        [schoolId, date],
      ),
      q.query<{ teacherId: string; classId: string; subject: string }>(
        `SELECT DISTINCT teacher_id AS "teacherId", class_id AS "classId", lower(trim(subject)) AS subject
           FROM timetable_slots WHERE school_id = $1 AND teacher_id IS NOT NULL`,
        [schoolId],
      ),
    ]);
    const teachMap: DayData['teaches'] = new Map();
    for (const r of teaches.rows) {
      const t = teachMap.get(r.teacherId) ?? { classes: new Set<string>(), subjects: new Set<string>() };
      t.classes.add(r.classId);
      t.subjects.add(r.subject);
      teachMap.set(r.teacherId, t);
    }
    const data: DayData = {
      teachers: teachers.rows,
      absences: absences.map((a) => ({ teacherId: a.teacherId, periods: a.periods })),
      // Nothing needs cover on a holiday.
      lessons: holiday ? [] : lessons.rows,
      covers: covers.rows,
      coversThisWeek: new Map(week.rows.map((r) => [r.teacherId, r.n])),
      teaches: teachMap,
    };
    return { weekday, holiday, bells: bells.rows, absences, lessons: lessons.rows, covers: covers.rows, teachers: teachers.rows, data };
  }

  async function notifyCover(q: Db | Tx, schoolId: string, date: string, cover: { classId: string; position: number; teacherId: string }) {
    const { rows } = await q.query<{ className: string; subject: string; room: string | null; startsAt: string; absent: string | null }>(
      `SELECT c.name AS "className", t.subject, t.room, to_char(b.starts_at, 'HH24:MI') AS "startsAt", u.full_name AS absent
         FROM timetable_slots t
         JOIN classes c ON c.id = t.class_id
         JOIN timetable_bells b ON b.school_id = t.school_id AND b.weekday = t.weekday AND b.position = t.position
         LEFT JOIN users u ON u.id = t.teacher_id
        WHERE t.class_id = $1 AND t.weekday = extract(isodow FROM $2::date) AND t.position = $3`,
      [cover.classId, date, cover.position],
    );
    const l = rows[0];
    if (!l) return;
    const when = `${shortDate(date)}, period ${cover.position} (${l.startsAt})`;
    await notifyUser(q, schoolId, cover.teacherId, {
      category: 'cover',
      title: `Cover: ${l.className}, ${l.subject}`,
      body: `${when}${l.room ? `, ${l.room}` : ''}${l.absent ? `, for ${l.absent}` : ''}. It is in your timetable.`,
      ur: {
        title: `کور: ${l.className}، ${l.subject}`,
        body: `${shortDate(date)}، پیریڈ ${cover.position} (${l.startsAt})${l.absent ? `، ${l.absent} کی جگہ` : ''}۔ یہ آپ کے ٹائم ٹیبل میں ہے۔`,
      },
      data: { date, classId: cover.classId, position: cover.position },
    });
  }

  // ------------------------------------------------------------ the office's cover board

  /** One day: who is away, every lesson that needs cover, and who is free for each. */
  app.get('/cover', admin, async (req) => {
    const q = z.object({ date: isoDate.optional() }).parse(req.query);
    const school = req.user.schoolId;
    const date = q.date ?? (await today(school));
    const day = await loadDay(app.db, school, date);
    const bellAt = (p: number) => day.bells.find((b) => b.position === p);
    const lessons = lessonsNeedingCover(day.data).map((l) => {
      const full = day.lessons.find((x) => x.classId === l.classId && x.position === l.position)!;
      const cover = day.covers.find((c) => c.classId === l.classId && c.position === l.position) ?? null;
      return {
        ...full,
        startsAt: bellAt(l.position)?.startsAt ?? null,
        endsAt: bellAt(l.position)?.endsAt ?? null,
        cover: cover && { teacherId: cover.teacherId, teacherName: cover.teacherName, note: cover.note },
        free: freeTeachers(day.data, l),
      };
    });
    return {
      date,
      today: await today(school),
      weekday: day.weekday,
      holiday: day.holiday,
      schoolDay: day.bells.length > 0,
      absences: day.absences,
      lessons,
      teachers: day.teachers,
      bells: day.bells,
    };
  });

  /** For the dashboard: today's absences and lessons still without cover. */
  app.get('/cover/summary', admin, async (req) => {
    const school = req.user.schoolId;
    const date = await today(school);
    const day = await loadDay(app.db, school, date);
    const need = lessonsNeedingCover(day.data);
    const covered = need.filter((l) => day.covers.some((c) => c.classId === l.classId && c.position === l.position)).length;
    return { date, away: day.absences.length, needCover: need.length, covered };
  });

  // ------------------------------------------------------------ absences

  /**
   * Marks a teacher away. Teachers may report themselves (from today on); the office may mark anyone.
   * Covers this teacher was giving in that time are dropped, so the office can find someone else.
   */
  app.post('/cover/absences', teacher, async (req, reply) => {
    const b = z
      .object({
        teacherId: z.uuid().optional(),
        startsOn: isoDate,
        endsOn: isoDate.optional(),
        periods: z.array(position).min(1).max(20).nullish(),
        reason: z.string().trim().max(200).nullish(),
      })
      .parse(req.body);
    const school = req.user.schoolId;
    const self = req.user.role !== 'admin';
    const teacherId = self ? req.user.sub : b.teacherId;
    if (!teacherId) throw badRequest('no_teacher', 'Choose the teacher who is away');
    const endsOn = b.endsOn ?? b.startsOn;
    if (endsOn < b.startsOn) throw badRequest('bad_dates', 'The last day must be on or after the first day');
    const span = (Date.parse(endsOn) - Date.parse(b.startsOn)) / 86_400_000 + 1;
    if (span > MAX_DAYS) throw badRequest('too_long', `An absence can be at most ${MAX_DAYS} days. Add another for a longer leave.`);
    const now = await today(school);
    if (self && b.startsOn < now) throw badRequest('in_the_past', 'Choose today or a later day');
    const periods = b.periods?.length ? [...new Set(b.periods)].sort((x, y) => x - y) : null;

    const t = await app.db.query<{ full_name: string }>(
      `SELECT full_name FROM users WHERE id = $1 AND school_id = $2 AND role = 'teacher' AND is_active`,
      [teacherId, school],
    );
    if (!t.rows[0]) throw badRequest('not_teacher', "Choose one of the school's teachers");

    return withTx(app.db, async (tx) => {
      const overlap = await tx.query<{ starts_on: string; ends_on: string }>(
        `SELECT starts_on::text, ends_on::text FROM teacher_absences
          WHERE teacher_id = $1 AND starts_on <= $3::date AND ends_on >= $2::date LIMIT 1`,
        [teacherId, b.startsOn, endsOn],
      );
      if (overlap.rows[0]) {
        const o = overlap.rows[0];
        const when = o.starts_on === o.ends_on ? shortDate(o.starts_on) : `${shortDate(o.starts_on)} to ${shortDate(o.ends_on)}`;
        throw conflict('already_away', self ? `You are already marked away on ${when}` : `${t.rows[0].full_name} is already marked away on ${when}`);
      }
      const { rows } = await tx.query<{ id: string }>(
        `INSERT INTO teacher_absences (school_id, teacher_id, starts_on, ends_on, periods, reason, created_by)
         VALUES ($1,$2,$3,$4,$5,$6,$7) RETURNING id`,
        [school, teacherId, b.startsOn, endsOn, periods, b.reason || null, req.user.sub],
      );
      const dropped = await tx.query(
        `DELETE FROM lesson_covers WHERE cover_teacher_id = $1 AND date BETWEEN $2 AND $3 AND ($4::smallint[] IS NULL OR position = ANY($4))`,
        [teacherId, b.startsOn, endsOn, periods],
      );
      // How many of the teacher's lessons fall in this time (school days, not holidays).
      const lessons = await tx.query<{ n: number }>(
        `SELECT count(*)::int AS n
           FROM generate_series($2::date, $3::date, interval '1 day') d
           JOIN timetable_slots t ON t.teacher_id = $1 AND t.weekday = extract(isodow FROM d)
          WHERE ($4::smallint[] IS NULL OR t.position = ANY($4))
            AND NOT EXISTS (SELECT 1 FROM calendar_events e WHERE e.school_id = $5 AND e.kind = 'holiday' AND d::date BETWEEN e.starts_on AND e.ends_on)`,
        [teacherId, b.startsOn, endsOn, periods, school],
      );
      await audit(tx, {
        schoolId: school,
        actorId: req.user.sub,
        action: 'cover.absence',
        entity: 'users',
        entityId: teacherId,
        after: { startsOn: b.startsOn, endsOn, periods, reason: b.reason ?? null },
      });
      reply.status(201);
      return { id: rows[0].id, teacherId, startsOn: b.startsOn, endsOn, periods, lessons: lessons.rows[0].n, droppedCovers: dropped.rowCount ?? 0 };
    });
  });

  /** Removes an absence and the covers arranged for it. A teacher may cancel one they reported themselves. */
  app.delete('/cover/absences/:id', teacher, async (req, reply) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const school = req.user.schoolId;
    const { rows } = await app.db.query<{ teacher_id: string; created_by: string | null; starts_on: string; ends_on: string; periods: number[] | null }>(
      'SELECT teacher_id, created_by, starts_on::text, ends_on::text, periods FROM teacher_absences WHERE id = $1 AND school_id = $2',
      [id, school],
    );
    const a = rows[0];
    if (!a) throw notFound('Absence');
    if (req.user.role !== 'admin') {
      if (a.teacher_id !== req.user.sub || a.created_by !== req.user.sub) throw forbidden('Ask the office to change this absence');
      if (a.ends_on < (await today(school))) throw forbidden('This absence is over');
    }
    await withTx(app.db, async (tx) => {
      const covers = await tx.query<{ date: string; class_id: string; position: number; cover_teacher_id: string }>(
        `DELETE FROM lesson_covers WHERE absent_teacher_id = $1 AND date BETWEEN $2 AND $3 AND ($4::smallint[] IS NULL OR position = ANY($4))
         RETURNING date::text, class_id, position, cover_teacher_id`,
        [a.teacher_id, a.starts_on, a.ends_on, a.periods],
      );
      await tx.query('DELETE FROM teacher_absences WHERE id = $1', [id]);
      for (const c of covers.rows) {
        await notifyUser(tx, school, c.cover_teacher_id, {
          category: 'cover',
          title: 'Cover cancelled',
          body: `You no longer need to cover period ${c.position} on ${shortDate(c.date)}.`,
          ur: { title: 'کور منسوخ', body: `${shortDate(c.date)} کو پیریڈ ${c.position} کا کور اب ضروری نہیں۔` },
          data: { date: c.date, classId: c.class_id, position: c.position },
        });
      }
      await audit(tx, { schoolId: school, actorId: req.user.sub, action: 'cover.absence_removed', entity: 'users', entityId: a.teacher_id, before: a });
    });
    return reply.status(204).send();
  });

  // ------------------------------------------------------------ covers

  /** Gives one lesson to a cover teacher. */
  app.put('/cover/:date/:classId/:position', admin, async (req) => {
    const p = z.object({ date: isoDate, classId: z.uuid(), position }).parse(req.params);
    const b = z.object({ teacherId: z.uuid(), note: z.string().trim().max(200).nullish() }).parse(req.body);
    const school = req.user.schoolId;
    return withTx(app.db, async (tx) => {
      await tx.query('SELECT pg_advisory_xact_lock(hashtext($1))', [`cover:${school}:${p.date}`]);
      const day = await loadDay(tx, school, p.date);
      if (day.holiday) throw badRequest('holiday', `${p.date} is a holiday: ${day.holiday}`);
      const lesson = day.lessons.find((l) => l.classId === p.classId && l.position === p.position);
      if (!lesson) throw notFound('Lesson');
      if (!isAway(day.data.absences, lesson.teacherId, p.position)) {
        throw badRequest('not_needed', `${lesson.teacherName ?? 'The teacher'} is not marked away for this lesson`);
      }
      const name = day.teachers.find((t) => t.id === b.teacherId)?.name;
      if (!name) throw badRequest('not_teacher', "Choose one of the school's teachers");
      const others = day.data.covers.filter((c) => !(c.classId === p.classId && c.position === p.position));
      const free = freeTeachers({ ...day.data, covers: others }, lesson);
      if (!free.some((t) => t.teacherId === b.teacherId)) {
        throw conflict('teacher_busy', `${name} is not free in period ${p.position} on ${shortDate(p.date)}`);
      }
      const before = day.covers.find((c) => c.classId === p.classId && c.position === p.position);
      await tx.query(
        `INSERT INTO lesson_covers (school_id, date, class_id, position, absent_teacher_id, cover_teacher_id, note, created_by)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8)
         ON CONFLICT (class_id, date, position) DO UPDATE
           SET cover_teacher_id = EXCLUDED.cover_teacher_id, absent_teacher_id = EXCLUDED.absent_teacher_id, note = EXCLUDED.note,
               created_by = EXCLUDED.created_by, created_at = now()`,
        [school, p.date, p.classId, p.position, lesson.teacherId, b.teacherId, b.note || null, req.user.sub],
      );
      if (before?.teacherId !== b.teacherId) await notifyCover(tx, school, p.date, { ...p, teacherId: b.teacherId });
      await audit(tx, { schoolId: school, actorId: req.user.sub, action: 'cover.set', entity: 'classes', entityId: p.classId, before, after: { ...p, ...b } });
      return { classId: p.classId, position: p.position, teacherId: b.teacherId, teacherName: name, note: b.note || null };
    });
  });

  app.delete('/cover/:date/:classId/:position', admin, async (req, reply) => {
    const p = z.object({ date: isoDate, classId: z.uuid(), position }).parse(req.params);
    const school = req.user.schoolId;
    await withTx(app.db, async (tx) => {
      const { rows } = await tx.query<{ cover_teacher_id: string }>(
        'DELETE FROM lesson_covers WHERE school_id = $1 AND date = $2 AND class_id = $3 AND position = $4 RETURNING cover_teacher_id',
        [school, p.date, p.classId, p.position],
      );
      if (rows[0]) {
        await notifyUser(tx, school, rows[0].cover_teacher_id, {
          category: 'cover',
          title: 'Cover cancelled',
          body: `You no longer need to cover period ${p.position} on ${shortDate(p.date)}.`,
          ur: { title: 'کور منسوخ', body: `${shortDate(p.date)} کو پیریڈ ${p.position} کا کور اب ضروری نہیں۔` },
          data: p,
        });
        await audit(tx, { schoolId: school, actorId: req.user.sub, action: 'cover.removed', entity: 'classes', entityId: p.classId, before: { ...p, teacherId: rows[0].cover_teacher_id } });
      }
    });
    return reply.status(204).send();
  });

  /** Fills every lesson still without cover on a day, sharing the work fairly. */
  app.post('/cover/fill', admin, async (req) => {
    const b = z.object({ date: isoDate }).parse(req.body);
    const school = req.user.schoolId;
    return withTx(app.db, async (tx) => {
      await tx.query('SELECT pg_advisory_xact_lock(hashtext($1))', [`cover:${school}:${b.date}`]);
      const day = await loadDay(tx, school, b.date);
      const plan = planCover(day.data);
      for (const c of plan.assigned) {
        const lesson = day.lessons.find((l) => l.classId === c.classId && l.position === c.position)!;
        await tx.query(
          `INSERT INTO lesson_covers (school_id, date, class_id, position, absent_teacher_id, cover_teacher_id, created_by)
           VALUES ($1,$2,$3,$4,$5,$6,$7)`,
          [school, b.date, c.classId, c.position, lesson.teacherId, c.teacherId, req.user.sub],
        );
        await notifyCover(tx, school, b.date, c);
      }
      if (plan.assigned.length) {
        await audit(tx, { schoolId: school, actorId: req.user.sub, action: 'cover.fill', entity: 'schools', entityId: school, after: { date: b.date, assigned: plan.assigned } });
      }
      return { assigned: plan.assigned.length, left: plan.left.length };
    });
  });
}
