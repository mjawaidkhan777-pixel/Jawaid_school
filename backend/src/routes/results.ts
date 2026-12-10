import type { FastifyInstance, FastifyReply } from 'fastify';
import { z } from 'zod';
import { withTx } from '../db/pool.js';
import { audit } from '../lib/events.js';
import { badRequest, conflict, forbidden, HttpError, notFound } from '../lib/errors.js';
import { signLink, verifyLink } from '../lib/linkToken.js';
import { reportCardsPdf, type Letterhead } from '../lib/reportCardPdf.js';
import type { AuthUser } from '../app.js';
import { classResults, DEFAULT_PASS_PERCENT, DEFAULT_SCALE, ordinal, scaleProblem, type GradeBand, type Grading, type Mark, type Paper } from '../domain/results.js';

const isoDate = z.string().regex(/^\d{4}-\d{2}-\d{2}$/, 'Use YYYY-MM-DD');
const marksNum = z.number().min(0).max(9999).multipleOf(0.5);

interface ExamRow {
  id: string;
  name: string;
  starts_on: string;
  ends_on: string;
  published_at: string | null;
}

/**
 * Exams and report cards, and the syllabus.
 * Admin: creates exams and publishes results. Teachers: add subject papers, enter marks, write remarks,
 * keep the syllabus up to date. Parents: published report cards and syllabus progress.
 */
export default async function resultsRoutes(app: FastifyInstance) {
  const teacher = { preHandler: app.requireRole('admin', 'teacher') };
  const admin = { preHandler: app.requireRole('admin') };
  const anyone = { preHandler: app.requireRole() };

  async function schoolToday(schoolId: string): Promise<string> {
    const { rows } = await app.db.query<{ today: string }>(
      'SELECT ((now() AT TIME ZONE timezone)::date)::text AS today FROM schools WHERE id = $1',
      [schoolId],
    );
    return rows[0].today;
  }

  async function assertClassAccess(user: AuthUser, classId: string) {
    const { rows } = await app.db.query<{ name: string; assigned: boolean; class_teacher: boolean }>(
      `SELECT c.name,
              EXISTS (SELECT 1 FROM class_teachers ct WHERE ct.class_id = c.id AND ct.user_id = $3) AS assigned,
              EXISTS (SELECT 1 FROM class_teachers ct WHERE ct.class_id = c.id AND ct.user_id = $3 AND ct.is_class_teacher) AS class_teacher
         FROM classes c WHERE c.id = $1 AND c.school_id = $2`,
      [classId, user.schoolId, user.sub],
    );
    const c = rows[0];
    if (!c) throw notFound('Class');
    if (user.role !== 'admin' && !c.assigned) throw forbidden('You do not teach this class');
    return { name: c.name, isClassTeacher: user.role === 'admin' || c.class_teacher };
  }

  async function getExam(schoolId: string, examId: string): Promise<ExamRow> {
    const { rows } = await app.db.query<ExamRow>(
      `SELECT id, name, starts_on::text AS starts_on, ends_on::text AS ends_on, published_at
         FROM exams WHERE id = $1 AND school_id = $2`,
      [examId, schoolId],
    );
    if (!rows[0]) throw notFound('Exam');
    return rows[0];
  }

  const examJson = (e: ExamRow) => ({
    id: e.id, name: e.name, startsOn: e.starts_on, endsOn: e.ends_on, publishedAt: e.published_at, published: !!e.published_at,
  });

  /** A paper's exam must still be open: once results are published, marks are locked until the admin unpublishes. */
  async function paperForEdit(user: AuthUser, paperId: string) {
    const { rows } = await app.db.query<{ id: string; class_id: string; exam_id: string; subject: string; max_marks: string; published_at: string | null }>(
      `SELECT p.id, p.class_id, p.exam_id, p.subject, p.max_marks, e.published_at
         FROM exam_papers p JOIN exams e ON e.id = p.exam_id
        WHERE p.id = $1 AND e.school_id = $2`,
      [paperId, user.schoolId],
    );
    const p = rows[0];
    if (!p) throw notFound('Paper');
    await assertClassAccess(user, p.class_id);
    return p;
  }

  const assertOpen = (publishedAt: string | null) => {
    if (publishedAt) throw conflict('exam_published', 'Results are published. Ask the office to unpublish them to make changes.');
  };

  /** The school's grading scale, or the board scale when it has not set one. */
  async function gradingOf(schoolId: string): Promise<Grading & { custom: boolean }> {
    const { rows } = await app.db.query<{ grading_scale: GradeBand[] | null; pass_percent: string }>(
      'SELECT grading_scale, pass_percent FROM schools WHERE id = $1',
      [schoolId],
    );
    const r = rows[0];
    const scale = r?.grading_scale?.length ? [...r.grading_scale].sort((a, b) => b.min - a.min) : DEFAULT_SCALE;
    return { scale, passPercent: r ? Number(r.pass_percent) : DEFAULT_PASS_PERCENT, custom: !!r?.grading_scale?.length };
  }

  /** Every student's result for one class in one exam. */
  async function classSheet(schoolId: string, examId: string, classId: string) {
    const grading = await gradingOf(schoolId);
    const papers = await app.db.query<{ id: string; subject: string; max_marks: string; pass_marks: string | null; held_on: string | null }>(
      `SELECT id, subject, max_marks, pass_marks, held_on::text AS held_on FROM exam_papers
        WHERE exam_id = $1 AND class_id = $2 ORDER BY held_on NULLS LAST, subject`,
      [examId, classId],
    );
    const paperIds = papers.rows.map((p) => p.id);
    // Students in the class now, plus anyone who sat a paper and has since moved.
    const students = await app.db.query<{ id: string; name: string; admission_no: string; photo_url: string | null }>(
      `SELECT s.id, s.first_name || ' ' || s.last_name AS name, s.admission_no, s.photo_url FROM students s
        WHERE (s.class_id = $1 AND s.status = 'active')
           OR s.id IN (SELECT student_id FROM exam_marks WHERE paper_id = ANY($2::uuid[]))
        ORDER BY s.first_name, s.last_name`,
      [classId, paperIds],
    );
    const marks = await app.db.query<{ paper_id: string; student_id: string; obtained: string | null; absent: boolean; remark: string | null }>(
      'SELECT paper_id, student_id, obtained, absent, remark FROM exam_marks WHERE paper_id = ANY($1::uuid[])',
      [paperIds],
    );
    const domainPapers: Paper[] = papers.rows.map((p) => ({
      id: p.id, subject: p.subject, maxMarks: Number(p.max_marks), passMarks: p.pass_marks === null ? null : Number(p.pass_marks),
    }));
    const domainMarks: Mark[] = marks.rows.map((m) => ({
      paperId: m.paper_id, studentId: m.student_id, obtained: m.obtained === null ? null : Number(m.obtained), absent: m.absent,
    }));
    const results = classResults(domainPapers, students.rows.map((s) => s.id), domainMarks, grading.scale, grading.passPercent);
    return { papers: papers.rows, students: students.rows, marks: marks.rows, results, grading };
  }

  // ------------------------------------------------------------ exams (admin)

  app.get('/exams', teacher, async (req) => {
    const { rows } = await app.db.query(
      `SELECT e.id, e.name, e.starts_on::text AS starts_on, e.ends_on::text AS ends_on, e.published_at,
              (SELECT count(*)::int FROM exam_papers p WHERE p.exam_id = e.id) AS papers,
              (SELECT count(*)::int FROM exam_marks m JOIN exam_papers p ON p.id = m.paper_id WHERE p.exam_id = e.id) AS marks_entered
         FROM exams e WHERE e.school_id = $1 ORDER BY e.starts_on DESC`,
      [req.user.schoolId],
    );
    return rows;
  });

  app.post('/exams', admin, async (req, reply) => {
    const b = z.object({ name: z.string().trim().min(2).max(80), startsOn: isoDate, endsOn: isoDate }).parse(req.body);
    if (b.endsOn < b.startsOn) throw badRequest('bad_range', 'The exam cannot end before it starts');
    const { rows } = await app.db.query<{ id: string }>(
      'INSERT INTO exams (school_id, name, starts_on, ends_on) VALUES ($1,$2,$3,$4) RETURNING id',
      [req.user.schoolId, b.name, b.startsOn, b.endsOn],
    );
    await audit(app.db, { schoolId: req.user.schoolId, actorId: req.user.sub, action: 'exam.create', entity: 'exam', entityId: rows[0].id, after: b });
    return reply.status(201).send({ id: rows[0].id });
  });

  /** How far each class has got with marking: papers set and marks entered. */
  app.get('/exams/:id/progress', admin, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const exam = await getExam(req.user.schoolId, id);
    const { rows } = await app.db.query(
      `SELECT c.id, c.name, c.level,
              (SELECT count(*)::int FROM students s WHERE s.class_id = c.id AND s.status = 'active') AS students,
              (SELECT count(*)::int FROM exam_papers p WHERE p.exam_id = $1 AND p.class_id = c.id) AS papers,
              (SELECT count(*)::int FROM exam_marks m JOIN exam_papers p ON p.id = m.paper_id
                WHERE p.exam_id = $1 AND p.class_id = c.id) AS marks_entered,
              (SELECT count(*)::int FROM report_remarks r JOIN students s ON s.id = r.student_id
                WHERE r.exam_id = $1 AND s.class_id = c.id) AS remarks
         FROM classes c WHERE c.school_id = $2 ORDER BY c.level, c.name`,
      [id, req.user.schoolId],
    );
    return {
      exam: examJson(exam),
      classes: rows.map((c: any) => ({ ...c, marks_expected: c.students * c.papers, complete: c.papers > 0 && c.marks_entered >= c.students * c.papers })),
    };
  });

  app.post('/exams/:id/publish', admin, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    return withTx(app.db, async (tx) => {
      const { rows } = await tx.query<ExamRow>(
        `UPDATE exams SET published_at = now(), published_by = $3
          WHERE id = $1 AND school_id = $2 AND published_at IS NULL
          RETURNING id, name, starts_on::text AS starts_on, ends_on::text AS ends_on, published_at`,
        [id, req.user.schoolId, req.user.sub],
      );
      if (!rows[0]) {
        await getExam(req.user.schoolId, id);
        throw conflict('already_published', 'These results are already published');
      }
      // Tell each family once per child who has marks in this exam.
      const notified = await tx.query(
        `INSERT INTO notifications (school_id, user_id, category, title, body, data, title_ur, body_ur)
         SELECT DISTINCT ON (u.id, s.id) u.school_id, u.id, 'results',
                $2 || ' results for ' || s.first_name,
                s.first_name || '''s report card for ' || $2 || ' is ready to view.',
                jsonb_build_object('examId', $1::text, 'studentId', s.id),
                s.first_name || ' کا نتیجہ: ' || $2,
                s.first_name || ' کا رپورٹ کارڈ (' || $2 || ') دیکھنے کے لیے تیار ہے۔'
           FROM exam_marks m
           JOIN exam_papers p ON p.id = m.paper_id AND p.exam_id = $1
           JOIN students s ON s.id = m.student_id AND s.status = 'active'
           JOIN family_guardians fg ON fg.family_id = s.family_id
           JOIN users u ON u.id = fg.user_id AND u.is_active`,
        [id, rows[0].name],
      );
      await audit(tx, { schoolId: req.user.schoolId, actorId: req.user.sub, action: 'exam.publish', entity: 'exam', entityId: id, after: { name: rows[0].name } });
      return { ...examJson(rows[0]), parentsNotified: notified.rowCount ?? 0 };
    });
  });

  app.post('/exams/:id/unpublish', admin, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    await getExam(req.user.schoolId, id);
    await app.db.query('UPDATE exams SET published_at = NULL, published_by = NULL WHERE id = $1', [id]);
    await audit(app.db, { schoolId: req.user.schoolId, actorId: req.user.sub, action: 'exam.unpublish', entity: 'exam', entityId: id, after: {} });
    return { ok: true };
  });

  app.delete('/exams/:id', admin, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const exam = await getExam(req.user.schoolId, id);
    assertOpen(exam.published_at);
    await app.db.query('DELETE FROM exams WHERE id = $1', [id]);
    await audit(app.db, { schoolId: req.user.schoolId, actorId: req.user.sub, action: 'exam.delete', entity: 'exam', entityId: id, after: { name: exam.name } });
    return { ok: true };
  });

  // ------------------------------------------------------------ papers and marks (teachers)

  /** One class in one exam: its subject papers, how many marks are in, and every student's result so far. */
  app.get('/classes/:id/exams/:examId', teacher, async (req) => {
    const { id, examId } = z.object({ id: z.uuid(), examId: z.uuid() }).parse(req.params);
    const cls = await assertClassAccess(req.user, id);
    const exam = await getExam(req.user.schoolId, examId);
    const sheet = await classSheet(req.user.schoolId, examId, id);
    const remarks = await app.db.query<{ student_id: string; remark: string }>(
      'SELECT student_id, remark FROM report_remarks WHERE exam_id = $1 AND student_id = ANY($2::uuid[])',
      [examId, sheet.students.map((s) => s.id)],
    );
    const remarkOf = new Map(remarks.rows.map((r) => [r.student_id, r.remark]));
    const enteredOf = new Map<string, number>();
    for (const m of sheet.marks) enteredOf.set(m.paper_id, (enteredOf.get(m.paper_id) ?? 0) + 1);
    return {
      exam: examJson(exam),
      className: cls.name,
      isClassTeacher: cls.isClassTeacher,
      papers: sheet.papers.map((p) => ({
        id: p.id, subject: p.subject, maxMarks: Number(p.max_marks), passMarks: p.pass_marks === null ? null : Number(p.pass_marks),
        heldOn: p.held_on, entered: enteredOf.get(p.id) ?? 0,
      })),
      students: sheet.students.map((s, i) => {
        const r = sheet.results[i];
        return {
          id: s.id, name: s.name, admissionNo: s.admission_no, photoUrl: s.photo_url,
          obtained: r.obtained, maxMarks: r.maxMarks, percent: r.percent, grade: r.grade, position: r.position,
          passed: r.passed, complete: r.complete, remark: remarkOf.get(s.id) ?? null,
        };
      }),
    };
  });

  app.post('/classes/:id/exams/:examId/papers', teacher, async (req, reply) => {
    const { id, examId } = z.object({ id: z.uuid(), examId: z.uuid() }).parse(req.params);
    const b = z
      .object({
        subject: z.string().trim().min(1).max(60),
        maxMarks: z.number().positive().max(1000),
        passMarks: z.number().min(0).max(1000).optional(),
        heldOn: isoDate.optional(),
      })
      .parse(req.body);
    await assertClassAccess(req.user, id);
    const exam = await getExam(req.user.schoolId, examId);
    assertOpen(exam.published_at);
    if (b.passMarks !== undefined && b.passMarks > b.maxMarks) throw badRequest('bad_pass_marks', 'Pass marks cannot be more than the total');
    try {
      const { rows } = await app.db.query<{ id: string }>(
        `INSERT INTO exam_papers (exam_id, class_id, subject, max_marks, pass_marks, held_on, created_by)
         VALUES ($1,$2,$3,$4,$5,$6,$7) RETURNING id`,
        [examId, id, b.subject, b.maxMarks, b.passMarks ?? null, b.heldOn ?? null, req.user.sub],
      );
      return reply.status(201).send({ id: rows[0].id });
    } catch (e: any) {
      if (e.code === '23505') throw conflict('duplicate_subject', `${b.subject} is already in this exam for the class`);
      throw e;
    }
  });

  app.delete('/papers/:id', teacher, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const p = await paperForEdit(req.user, id);
    assertOpen(p.published_at);
    await app.db.query('DELETE FROM exam_papers WHERE id = $1', [id]);
    await audit(app.db, { schoolId: req.user.schoolId, actorId: req.user.sub, action: 'paper.delete', entity: 'exam_paper', entityId: id, after: { subject: p.subject } });
    return { ok: true };
  });

  app.get('/papers/:id/marks', teacher, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const p = await paperForEdit(req.user, id);
    const { rows } = await app.db.query(
      `SELECT s.id, s.first_name || ' ' || s.last_name AS name, s.admission_no, s.photo_url,
              m.obtained::float AS obtained, coalesce(m.absent, false) AS absent, m.remark
         FROM students s LEFT JOIN exam_marks m ON m.student_id = s.id AND m.paper_id = $1
        WHERE (s.class_id = $2 AND s.status = 'active') OR m.paper_id IS NOT NULL
        ORDER BY s.first_name, s.last_name`,
      [id, p.class_id],
    );
    return {
      paper: { id: p.id, subject: p.subject, maxMarks: Number(p.max_marks), examId: p.exam_id, published: !!p.published_at },
      students: rows,
    };
  });

  /** Saves marks. A student with neither marks nor "absent" is cleared (not marked yet). */
  app.put('/papers/:id/marks', teacher, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const b = z
      .object({
        marks: z
          .array(z.object({ studentId: z.uuid(), obtained: marksNum.nullable(), absent: z.boolean().default(false), remark: z.string().trim().max(200).optional() }))
          .max(200),
      })
      .parse(req.body);
    const p = await paperForEdit(req.user, id);
    assertOpen(p.published_at);
    const max = Number(p.max_marks);
    const over = b.marks.find((m) => !m.absent && m.obtained !== null && m.obtained > max);
    if (over) throw badRequest('over_max', `Marks cannot be more than ${max}`, { studentId: over.studentId });
    return withTx(app.db, async (tx) => {
      const ok = await tx.query<{ id: string }>(
        `SELECT id FROM students WHERE id = ANY($1::uuid[]) AND (class_id = $2
           OR id IN (SELECT student_id FROM exam_marks WHERE paper_id = $3))`,
        [b.marks.map((m) => m.studentId), p.class_id, id],
      );
      if (ok.rowCount !== new Set(b.marks.map((m) => m.studentId)).size) throw badRequest('not_in_class', 'Every student must belong to this class');
      let saved = 0;
      for (const m of b.marks) {
        if (!m.absent && m.obtained === null) {
          await tx.query('DELETE FROM exam_marks WHERE paper_id = $1 AND student_id = $2', [id, m.studentId]);
          continue;
        }
        await tx.query(
          `INSERT INTO exam_marks (paper_id, student_id, obtained, absent, remark, entered_by)
           VALUES ($1,$2,$3,$4,$5,$6)
           ON CONFLICT (paper_id, student_id) DO UPDATE
             SET obtained = EXCLUDED.obtained, absent = EXCLUDED.absent, remark = EXCLUDED.remark,
                 entered_by = EXCLUDED.entered_by, entered_at = now()`,
          [id, m.studentId, m.absent ? null : m.obtained, m.absent, m.remark || null, req.user.sub],
        );
        saved++;
      }
      return { saved };
    });
  });

  /** The class teacher's remark for the report card. An empty remark removes it. */
  app.put('/exams/:id/remarks/:studentId', teacher, async (req) => {
    const { id, studentId } = z.object({ id: z.uuid(), studentId: z.uuid() }).parse(req.params);
    const b = z.object({ remark: z.string().trim().max(500) }).parse(req.body);
    const exam = await getExam(req.user.schoolId, id);
    assertOpen(exam.published_at);
    const s = await app.db.query<{ class_id: string }>('SELECT class_id FROM students WHERE id = $1 AND school_id = $2', [studentId, req.user.schoolId]);
    if (!s.rows[0]) throw notFound('Student');
    const cls = await assertClassAccess(req.user, s.rows[0].class_id);
    if (!cls.isClassTeacher) throw forbidden('Only the class teacher writes report card remarks');
    if (!b.remark) {
      await app.db.query('DELETE FROM report_remarks WHERE exam_id = $1 AND student_id = $2', [id, studentId]);
    } else {
      await app.db.query(
        `INSERT INTO report_remarks (exam_id, student_id, remark, written_by) VALUES ($1,$2,$3,$4)
         ON CONFLICT (exam_id, student_id) DO UPDATE SET remark = EXCLUDED.remark, written_by = EXCLUDED.written_by, written_at = now()`,
        [id, studentId, b.remark, req.user.sub],
      );
    }
    return { ok: true };
  });

  // ------------------------------------------------------------ report cards (parents and staff)

  /** Report cards a child has. Parents only see published exams; staff also see work in progress. */
  app.get('/students/:id/report-cards', anyone, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    await app.assertStudentAccess(req.user, id);
    const exams = await app.db.query<ExamRow & { class_id: string }>(
      `SELECT DISTINCT ON (e.id) e.id, e.name, e.starts_on::text AS starts_on, e.ends_on::text AS ends_on, e.published_at, p.class_id
         FROM exams e JOIN exam_papers p ON p.exam_id = e.id JOIN exam_marks m ON m.paper_id = p.id AND m.student_id = $1
        WHERE e.school_id = $2 AND ($3 OR e.published_at IS NOT NULL)
        ORDER BY e.id`,
      [id, req.user.schoolId, req.user.role !== 'parent'],
    );
    const cards = [];
    for (const e of exams.rows) {
      const sheet = await classSheet(req.user.schoolId, e.id, e.class_id);
      const r = sheet.results.find((x) => x.studentId === id)!;
      const ranked = sheet.results.filter((x) => x.position !== null).length;
      cards.push({
        ...examJson(e), percent: r.percent, grade: r.grade, gradeLabel: r.gradeLabel, passed: r.passed,
        position: r.position, classSize: ranked, subjects: r.subjects.length,
      });
    }
    cards.sort((a, b) => b.endsOn.localeCompare(a.endsOn));
    return cards;
  });

  /** One student's report card for one exam, if [user] may see it. */
  async function reportCard(user: AuthUser, id: string, examId: string) {
    await app.assertStudentAccess(user, id);
    const exam = await getExam(user.schoolId, examId);
    if (user.role === 'parent' && !exam.published_at) throw notFound('Report card');
    const st = await app.db.query<{ name: string; first_name: string; admission_no: string; photo_url: string | null; class_id: string; date_of_birth: string; family_id: string }>(
      `SELECT first_name || ' ' || last_name AS name, first_name, admission_no, photo_url, class_id, date_of_birth::text AS date_of_birth, family_id
         FROM students WHERE id = $1`,
      [id],
    );
    const s = st.rows[0];
    // The class they sat the exam in (they may have moved since).
    const sat = await app.db.query<{ class_id: string }>(
      `SELECT p.class_id FROM exam_marks m JOIN exam_papers p ON p.id = m.paper_id WHERE m.student_id = $1 AND p.exam_id = $2 LIMIT 1`,
      [id, examId],
    );
    const classId = sat.rows[0]?.class_id ?? s.class_id;
    const sheet = await classSheet(user.schoolId, examId, classId);
    const r = sheet.results.find((x) => x.studentId === id);
    if (!r || r.maxMarks === 0) throw notFound('Report card');
    const meta = await app.db.query<{ class_name: string; class_teacher: string | null; remark: string | null; remark_by: string | null; school: string; motto: string | null }>(
      `SELECT c.name AS class_name,
              (SELECT u.full_name FROM class_teachers ct JOIN users u ON u.id = ct.user_id
                WHERE ct.class_id = c.id AND ct.is_class_teacher LIMIT 1) AS class_teacher,
              rr.remark, ru.full_name AS remark_by, sc.name AS school, sc.motto
         FROM classes c JOIN schools sc ON sc.id = c.school_id
         LEFT JOIN report_remarks rr ON rr.exam_id = $2 AND rr.student_id = $3
         LEFT JOIN users ru ON ru.id = rr.written_by
        WHERE c.id = $1`,
      [classId, examId, id],
    );
    // Attendance over the year up to the end of the exam.
    const att = await app.db.query<{ status: string; n: number }>(
      `SELECT status, count(*)::int AS n FROM attendance_records
        WHERE student_id = $1 AND day <= $2::date AND day > ($2::date - interval '365 days') GROUP BY status`,
      [id, exam.ends_on],
    );
    const counts = Object.fromEntries(att.rows.map((a) => [a.status, a.n])) as Record<string, number>;
    const days = att.rows.reduce((t, a) => t + a.n, 0);
    const attended = (counts.present ?? 0) + (counts.late ?? 0);
    const remarkOfMark = new Map(sheet.marks.filter((m) => m.student_id === id && m.remark).map((m) => [m.paper_id, m.remark]));
    const ranked = sheet.results.filter((x) => x.position !== null);
    const m = meta.rows[0];
    return {
      exam: examJson(exam),
      school: { name: m.school, motto: m.motto },
      student: { id, name: s.name, firstName: s.first_name, admissionNo: s.admission_no, photoUrl: s.photo_url, dateOfBirth: s.date_of_birth, className: m.class_name },
      classTeacher: m.class_teacher,
      subjects: r.subjects.map((x) => ({ ...x, remark: remarkOfMark.get(x.paperId) ?? null })),
      total: { obtained: r.obtained, maxMarks: r.maxMarks, percent: r.percent, grade: r.grade, gradeLabel: r.gradeLabel, passed: r.passed, complete: r.complete },
      position: r.position,
      positionText: r.position ? ordinal(r.position) : null,
      classSize: ranked.length,
      classAverage: ranked.length ? Math.round((ranked.reduce((t, x) => t + (x.percent ?? 0), 0) / ranked.length) * 10) / 10 : null,
      remark: m.remark ? { text: m.remark, by: m.remark_by } : null,
      attendance: {
        days, present: counts.present ?? 0, absent: counts.absent ?? 0, late: counts.late ?? 0, leave: counts.leave ?? 0,
        percent: days ? Math.round((attended / days) * 1000) / 10 : null,
      },
      gradingScale: sheet.grading.scale,
      passPercent: sheet.grading.passPercent,
    };
  }

  /** The full report card for one exam. */
  app.get('/students/:id/report-cards/:examId', anyone, async (req) => {
    const { id, examId } = z.object({ id: z.uuid(), examId: z.uuid() }).parse(req.params);
    return reportCard(req.user, id, examId);
  });

  async function letterhead(schoolId: string): Promise<Letterhead> {
    const { rows } = await app.db.query<{ logo: Buffer | null; logo_type: string | null; brand_color: string; phone: string | null; email: string | null; address: string | null }>(
      'SELECT logo, logo_type, brand_color, phone, email, address FROM schools WHERE id = $1',
      [schoolId],
    );
    const s = rows[0];
    return { logo: s.logo, logoType: s.logo_type, brandColor: s.brand_color, phone: s.phone, email: s.email, address: s.address };
  }

  const pdfName = (text: string) => text.replace(/[^\w .,()-]+/g, '').replace(/\s+/g, ' ').trim() || 'report-card';
  const sendPdf = (reply: FastifyReply, pdf: Buffer, name: string, download: boolean) =>
    reply
      .type('application/pdf')
      .header('content-disposition', `${download ? 'attachment' : 'inline'}; filename="${pdfName(name)}.pdf"`)
      .header('cache-control', 'private, no-store')
      .send(pdf);

  /**
   * A link to the report card as a PDF, valid for 10 minutes. The parent app opens it in the phone's
   * PDF viewer (save, share on WhatsApp, print), which cannot send the sign-in token itself.
   */
  app.post('/students/:id/report-cards/:examId/pdf-link', anyone, async (req) => {
    const { id, examId } = z.object({ id: z.uuid(), examId: z.uuid() }).parse(req.params);
    const card = await reportCard(req.user, id, examId); // checks access now
    const token = signLink(app.config.jwtSecret, 'report-card', { u: req.user.sub, s: req.user.schoolId, r: req.user.role, st: id, ex: examId }, 600);
    return { url: `/api/report-cards/pdf?token=${token}`, fileName: `${pdfName(`${card.student.name} - ${card.exam.name} report card`)}.pdf`, expiresInSeconds: 600 };
  });

  /** The PDF behind a link from pdf-link. No sign-in: the link itself is the permission. */
  app.get('/report-cards/pdf', async (req, reply) => {
    const { token, download } = z.object({ token: z.string().max(2000), download: z.string().optional() }).parse(req.query);
    const t = verifyLink<{ u: string; s: string; r: AuthUser['role']; st: string; ex: string }>(app.config.jwtSecret, 'report-card', token);
    if (!t) throw new HttpError(410, 'link_expired', 'This link has expired. Open the report card in the app again.');
    // Access is checked again, so a link stops working if the parent is unlinked or the result unpublished.
    const card = await reportCard({ sub: t.u, schoolId: t.s, role: t.r }, t.st, t.ex);
    const pdf = await reportCardsPdf([card], await letterhead(t.s));
    return sendPdf(reply, pdf, `${card.student.name} - ${card.exam.name} report card`, download === '1');
  });

  /** Every report card of a class in one PDF (one page each), for the office to save or send. */
  app.get('/exams/:examId/classes/:classId/report-cards.pdf', admin, async (req, reply) => {
    const { examId, classId } = z.object({ examId: z.uuid(), classId: z.uuid() }).parse(req.params);
    const exam = await getExam(req.user.schoolId, examId);
    const { rows } = await app.db.query<{ id: string; name: string }>(
      `SELECT DISTINCT s.id, s.first_name || ' ' || s.last_name AS name
         FROM exam_marks m JOIN exam_papers p ON p.id = m.paper_id JOIN students s ON s.id = m.student_id
        WHERE p.exam_id = $1 AND p.class_id = $2 AND s.school_id = $3 ORDER BY name`,
      [examId, classId, req.user.schoolId],
    );
    const cards = [];
    for (const s of rows) {
      try {
        cards.push(await reportCard(req.user, s.id, examId));
      } catch (e) {
        if (!(e instanceof HttpError && e.statusCode === 404)) throw e;
      }
    }
    if (!cards.length) throw notFound('Report cards');
    const pdf = await reportCardsPdf(cards, await letterhead(req.user.schoolId));
    return sendPdf(reply, pdf, `${cards[0].student.className} - ${exam.name} report cards`, true);
  });

  // ------------------------------------------------------------ grading scale

  app.get('/settings/grading', teacher, async (req) => {
    const g = await gradingOf(req.user.schoolId);
    return { scale: g.scale, passPercent: g.passPercent, custom: g.custom, boardScale: DEFAULT_SCALE, boardPassPercent: DEFAULT_PASS_PERCENT };
  });

  /** Sets the school's own scale; `scale: null` goes back to the board scale. Applies to every report card, old ones too. */
  app.put('/settings/grading', admin, async (req) => {
    const b = z
      .object({
        scale: z
          .array(z.object({ grade: z.string().trim().min(1).max(4), min: z.number().min(0).max(100), label: z.string().trim().min(1).max(30) }))
          .nullable(),
        passPercent: z.number().min(0).max(100),
      })
      .parse(req.body);
    if (b.scale) {
      const problem = scaleProblem(b.scale);
      if (problem) throw badRequest('bad_scale', problem);
    }
    const before = await gradingOf(req.user.schoolId);
    const scale = b.scale ? [...b.scale].sort((x, y) => y.min - x.min) : null;
    await app.db.query('UPDATE schools SET grading_scale = $2, pass_percent = $3 WHERE id = $1', [
      req.user.schoolId,
      scale ? JSON.stringify(scale) : null,
      b.passPercent,
    ]);
    await audit(app.db, {
      schoolId: req.user.schoolId, actorId: req.user.sub, action: 'grading.update', entity: 'schools', entityId: req.user.schoolId,
      before: { scale: before.custom ? before.scale : null, passPercent: before.passPercent }, after: { scale, passPercent: b.passPercent },
    });
    const g = await gradingOf(req.user.schoolId);
    return { scale: g.scale, passPercent: g.passPercent, custom: g.custom };
  });

  // ------------------------------------------------------------ syllabus

  app.get('/classes/:id/syllabus', teacher, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    await assertClassAccess(req.user, id);
    return syllabusOf(id);
  });

  app.post('/classes/:id/syllabus', teacher, async (req, reply) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const b = z
      .object({ subject: z.string().trim().min(1).max(60), title: z.string().trim().min(1).max(200), term: z.string().trim().max(40).optional() })
      .parse(req.body);
    await assertClassAccess(req.user, id);
    const { rows } = await app.db.query<{ id: string }>(
      `INSERT INTO syllabus_topics (school_id, class_id, subject, title, term, position, created_by)
       VALUES ($1,$2,$3,$4,$5,
               (SELECT coalesce(max(position), 0) + 1 FROM syllabus_topics WHERE class_id = $2 AND lower(subject) = lower($3)),
               $6)
       RETURNING id`,
      [req.user.schoolId, id, b.subject, b.title, b.term || null, req.user.sub],
    );
    return reply.status(201).send({ id: rows[0].id });
  });

  async function topicForEdit(user: AuthUser, topicId: string) {
    const { rows } = await app.db.query<{ class_id: string }>('SELECT class_id FROM syllabus_topics WHERE id = $1 AND school_id = $2', [topicId, user.schoolId]);
    if (!rows[0]) throw notFound('Topic');
    await assertClassAccess(user, rows[0].class_id);
  }

  app.patch('/syllabus/:id', teacher, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const b = z.object({ done: z.boolean() }).parse(req.body);
    await topicForEdit(req.user, id);
    const today = await schoolToday(req.user.schoolId);
    const { rows } = await app.db.query(
      `UPDATE syllabus_topics SET done_on = CASE WHEN $2 THEN coalesce(done_on, $3::date) END WHERE id = $1 RETURNING done_on::text AS done_on`,
      [id, b.done, today],
    );
    return { id, doneOn: rows[0].done_on };
  });

  app.delete('/syllabus/:id', teacher, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    await topicForEdit(req.user, id);
    await app.db.query('DELETE FROM syllabus_topics WHERE id = $1', [id]);
    return { ok: true };
  });

  /** A child's syllabus: each subject's topics and how much has been covered. */
  app.get('/students/:id/syllabus', anyone, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    await app.assertStudentAccess(req.user, id);
    const s = await app.db.query<{ class_id: string }>('SELECT class_id FROM students WHERE id = $1', [id]);
    return syllabusOf(s.rows[0].class_id);
  });

  async function syllabusOf(classId: string) {
    const { rows } = await app.db.query<{ id: string; subject: string; title: string; term: string | null; done_on: string | null }>(
      `SELECT id, subject, title, term, done_on::text AS done_on FROM syllabus_topics
        WHERE class_id = $1 ORDER BY lower(subject), position, created_at`,
      [classId],
    );
    const subjects = new Map<string, { subject: string; topics: typeof rows }>();
    for (const t of rows) {
      const key = t.subject.toLowerCase();
      if (!subjects.has(key)) subjects.set(key, { subject: t.subject, topics: [] });
      subjects.get(key)!.topics.push(t);
    }
    const list = [...subjects.values()].map((s) => {
      const done = s.topics.filter((t) => t.done_on).length;
      return {
        subject: s.subject,
        total: s.topics.length,
        done,
        percent: s.topics.length ? Math.round((done / s.topics.length) * 100) : 0,
        // The next topic to be taught: the first one not done yet.
        next: s.topics.find((t) => !t.done_on)?.title ?? null,
        topics: s.topics.map((t) => ({ id: t.id, title: t.title, term: t.term, doneOn: t.done_on })),
      };
    });
    const total = rows.length;
    const done = rows.filter((t) => t.done_on).length;
    return { total, done, percent: total ? Math.round((done / total) * 100) : 0, subjects: list };
  }
}
