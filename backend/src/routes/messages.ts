import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { withTx, type Db, type Tx } from '../db/pool.js';
import { badRequest, forbidden, notFound } from '../lib/errors.js';
import type { AuthUser } from '../app.js';

const MAX_BODY = 2000;
const THREAD_LIMIT = 300;

interface ConversationRow {
  id: string;
  school_id: string;
  student_id: string;
  student_name: string;
  first_name: string;
  family_id: string;
  class_id: string | null;
  class_name: string | null;
  student_active: boolean;
  teacher_id: string;
  teacher_name: string;
  teacher_active: boolean;
  teaches_now: boolean;
  is_class_teacher: boolean;
}

/**
 * Parent–teacher messages. A conversation is about one child with one teacher; every guardian
 * of the child's family is in it. Teachers can only message families of the classes they teach.
 * Messages cannot be edited or deleted, and the school office can read every conversation
 * (read-only) so the school can safeguard children and staff.
 */
export default async function messageRoutes(app: FastifyInstance) {
  const people = { preHandler: app.requireRole('parent', 'teacher') };
  const readers = { preHandler: app.requireRole('parent', 'teacher', 'admin') };

  async function load(q: Db | Tx, id: string, schoolId: string): Promise<ConversationRow> {
    const { rows } = await q.query<ConversationRow>(
      `SELECT c.id, c.school_id, c.student_id, s.first_name || ' ' || s.last_name AS student_name, s.first_name,
              s.family_id, s.class_id, cl.name AS class_name, s.status = 'active' AS student_active,
              c.teacher_id, t.full_name AS teacher_name, t.is_active AS teacher_active,
              ct.user_id IS NOT NULL AS teaches_now, COALESCE(ct.is_class_teacher, false) AS is_class_teacher
         FROM conversations c
         JOIN students s ON s.id = c.student_id
         JOIN users t ON t.id = c.teacher_id
         LEFT JOIN classes cl ON cl.id = s.class_id
         LEFT JOIN class_teachers ct ON ct.class_id = s.class_id AND ct.user_id = c.teacher_id
        WHERE c.id = $1 AND c.school_id = $2`,
      [id, schoolId],
    );
    if (!rows[0]) throw notFound('Conversation');
    return rows[0];
  }

  /** Who may read it: its teacher, a guardian of the child, or the school office. */
  async function assertReader(user: AuthUser, c: ConversationRow) {
    if (user.role === 'admin') return;
    if (user.role === 'teacher' && c.teacher_id === user.sub) return;
    if (user.role === 'parent') {
      const g = await app.db.query('SELECT 1 FROM family_guardians WHERE family_id = $1 AND user_id = $2', [c.family_id, user.sub]);
      if (g.rowCount) return;
    }
    throw notFound('Conversation');
  }

  /** Why a reply is not possible right now, or null when it is. */
  function replyBlock(user: AuthUser, c: ConversationRow): string | null {
    if (user.role === 'admin') return 'The school office can read conversations but not reply in them.';
    if (!c.student_active) return `${c.first_name} has left the school.`;
    if (!c.teacher_active) return `${c.teacher_name} no longer works at the school.`;
    if (!c.teaches_now) {
      return user.role === 'teacher'
        ? `You no longer teach ${c.first_name}'s class.`
        : `${c.teacher_name} no longer teaches ${c.first_name}'s class.`;
    }
    return null;
  }

  async function markRead(q: Db | Tx, conversationId: string, userId: string) {
    await q.query(
      `INSERT INTO conversation_reads (conversation_id, user_id, last_read_at) VALUES ($1, $2, now())
       ON CONFLICT (conversation_id, user_id) DO UPDATE SET last_read_at = now()`,
      [conversationId, userId],
    );
    await q.query(
      `UPDATE notifications SET read_at = now()
        WHERE user_id = $1 AND category = 'message' AND read_at IS NULL AND data ->> 'conversationId' = $2`,
      [userId, conversationId],
    );
  }

  /** Conversations with at least one message, newest first. Admins see the whole school. */
  async function list(user: AuthUser, filter: { q?: string } = {}) {
    const scope =
      user.role === 'parent'
        ? 'AND s.family_id IN (SELECT family_id FROM family_guardians WHERE user_id = $2)'
        : user.role === 'teacher'
          ? 'AND c.teacher_id = $2'
          : '';
    const { rows } = await app.db.query(
      `SELECT c.id, c.student_id, s.first_name || ' ' || s.last_name AS student_name, cl.name AS class_name,
              c.teacher_id, t.full_name AS teacher_name, COALESCE(ct.is_class_teacher, false) AS is_class_teacher,
              f.guardian_name, lm.body AS last_body, lm.created_at AS last_at, lm.sender_id = $2 AS last_mine,
              ls.role AS last_role, c.last_message_at,
              (SELECT count(*)::int FROM messages m
                WHERE m.conversation_id = c.id AND m.sender_id <> $2
                  AND m.created_at > COALESCE(r.last_read_at, '-infinity'::timestamptz)) AS unread,
              (SELECT count(*)::int FROM messages m WHERE m.conversation_id = c.id) AS message_count
         FROM conversations c
         JOIN students s ON s.id = c.student_id
         JOIN families f ON f.id = s.family_id
         JOIN users t ON t.id = c.teacher_id
         LEFT JOIN classes cl ON cl.id = s.class_id
         LEFT JOIN class_teachers ct ON ct.class_id = s.class_id AND ct.user_id = c.teacher_id
         JOIN LATERAL (SELECT body, created_at, sender_id FROM messages
                        WHERE conversation_id = c.id ORDER BY created_at DESC LIMIT 1) lm ON true
         JOIN users ls ON ls.id = lm.sender_id
         LEFT JOIN conversation_reads r ON r.conversation_id = c.id AND r.user_id = $2
        WHERE c.school_id = $1 ${scope}
          AND ($3::text IS NULL OR s.first_name || ' ' || s.last_name ILIKE $3 OR t.full_name ILIKE $3
               OR f.guardian_name ILIKE $3 OR cl.name ILIKE $3)
        ORDER BY c.last_message_at DESC
        LIMIT 500`,
      [user.schoolId, user.sub, filter.q ? `%${filter.q.replace(/[%_\\]/g, (m) => '\\' + m)}%` : null],
    );
    return rows.map((r) => ({
      id: r.id,
      student: { id: r.student_id, name: r.student_name, className: r.class_name },
      teacher: { id: r.teacher_id, name: r.teacher_name, isClassTeacher: r.is_class_teacher },
      guardianName: r.guardian_name,
      last: { body: r.last_body, at: r.last_at, mine: r.last_mine, fromTeacher: r.last_role === 'teacher' },
      unread: r.unread,
      messageCount: r.message_count,
    }));
  }

  // ------------------------------------------------------------ lists

  app.get('/conversations', readers, async (req) => {
    const { q } = z.object({ q: z.string().trim().max(60).optional() }).parse(req.query);
    return list(req.user, { q: q || undefined });
  });

  /** Unread messages for the app badges. */
  app.get('/messages/unread', people, async (req) => {
    const scope =
      req.user.role === 'parent'
        ? 's.family_id IN (SELECT family_id FROM family_guardians WHERE user_id = $2)'
        : 'c.teacher_id = $2';
    const { rows } = await app.db.query<{ count: number }>(
      `SELECT count(*)::int AS count
         FROM messages m
         JOIN conversations c ON c.id = m.conversation_id
         JOIN students s ON s.id = c.student_id
         LEFT JOIN conversation_reads r ON r.conversation_id = c.id AND r.user_id = $2
        WHERE c.school_id = $1 AND ${scope} AND m.sender_id <> $2
          AND m.created_at > COALESCE(r.last_read_at, '-infinity'::timestamptz)`,
      [req.user.schoolId, req.user.sub],
    );
    return { count: rows[0].count };
  });

  /**
   * Who this person can start a conversation with.
   * Parents: each child with the teachers of the child's class (class teacher first).
   * Teachers: each of their classes with its students and their families.
   */
  app.get('/messages/contacts', people, async (req) => {
    const u = req.user;
    if (u.role === 'parent') {
      const { rows } = await app.db.query(
        `SELECT s.id AS student_id, s.first_name || ' ' || s.last_name AS student_name, cl.name AS class_name,
                t.id AS teacher_id, t.full_name AS teacher_name, ct.is_class_teacher, c.id AS conversation_id
           FROM students s
           JOIN family_guardians fg ON fg.family_id = s.family_id AND fg.user_id = $2
           LEFT JOIN classes cl ON cl.id = s.class_id
           LEFT JOIN class_teachers ct ON ct.class_id = s.class_id
           LEFT JOIN users t ON t.id = ct.user_id AND t.is_active
           LEFT JOIN conversations c ON c.student_id = s.id AND c.teacher_id = t.id
          WHERE s.school_id = $1 AND s.status = 'active'
          ORDER BY s.date_of_birth, s.first_name, ct.is_class_teacher DESC NULLS LAST, t.full_name`,
        [u.schoolId, u.sub],
      );
      const children = new Map<string, { studentId: string; studentName: string; className: string | null; teachers: unknown[] }>();
      for (const r of rows) {
        let c = children.get(r.student_id);
        if (!c) {
          c = { studentId: r.student_id, studentName: r.student_name, className: r.class_name, teachers: [] };
          children.set(r.student_id, c);
        }
        if (r.teacher_id) {
          c.teachers.push({ id: r.teacher_id, name: r.teacher_name, isClassTeacher: r.is_class_teacher, conversationId: r.conversation_id });
        }
      }
      return { children: [...children.values()] };
    }
    const { rows } = await app.db.query(
      `SELECT cl.id AS class_id, cl.name AS class_name, s.id AS student_id,
              s.first_name || ' ' || s.last_name AS student_name, f.guardian_name, c.id AS conversation_id
         FROM class_teachers ct
         JOIN classes cl ON cl.id = ct.class_id AND cl.school_id = $1
         JOIN students s ON s.class_id = cl.id AND s.status = 'active'
         JOIN families f ON f.id = s.family_id
         LEFT JOIN conversations c ON c.student_id = s.id AND c.teacher_id = $2
        WHERE ct.user_id = $2
        ORDER BY cl.level, cl.name, s.first_name, s.last_name`,
      [u.schoolId, u.sub],
    );
    const classes = new Map<string, { classId: string; className: string; students: unknown[] }>();
    for (const r of rows) {
      let c = classes.get(r.class_id);
      if (!c) {
        c = { classId: r.class_id, className: r.class_name, students: [] };
        classes.set(r.class_id, c);
      }
      c.students.push({ id: r.student_id, name: r.student_name, guardianName: r.guardian_name, conversationId: r.conversation_id });
    }
    return { classes: [...classes.values()] };
  });

  // ------------------------------------------------------------ one conversation

  /** Opens the conversation about a child with a teacher, starting it if needed. */
  app.post('/conversations', people, async (req) => {
    const u = req.user;
    const body = z.object({ studentId: z.string().uuid(), teacherId: z.string().uuid().optional() }).parse(req.body);
    const teacherId = u.role === 'teacher' ? u.sub : body.teacherId;
    if (!teacherId) throw badRequest('teacher_required', 'Choose a teacher');
    if (u.role === 'parent') await app.assertStudentAccess(u, body.studentId);

    const { rows } = await app.db.query<{ status: string; teaches: boolean; teacher_ok: boolean }>(
      `SELECT s.status,
              EXISTS (SELECT 1 FROM class_teachers ct WHERE ct.class_id = s.class_id AND ct.user_id = $3) AS teaches,
              EXISTS (SELECT 1 FROM users t WHERE t.id = $3 AND t.school_id = $2 AND t.role = 'teacher' AND t.is_active) AS teacher_ok
         FROM students s WHERE s.id = $1 AND s.school_id = $2`,
      [body.studentId, u.schoolId, teacherId],
    );
    const s = rows[0];
    if (!s) throw notFound('Student');
    if (!s.teacher_ok) throw notFound('Teacher');
    if (!s.teaches) {
      throw forbidden(u.role === 'teacher' ? 'You do not teach this student' : 'This teacher does not teach your child');
    }
    if (s.status !== 'active') throw badRequest('student_inactive', 'This student has left the school');

    const r = await app.db.query<{ id: string }>(
      `INSERT INTO conversations (school_id, student_id, teacher_id) VALUES ($1, $2, $3)
       ON CONFLICT (student_id, teacher_id) DO UPDATE SET student_id = EXCLUDED.student_id
       RETURNING id`,
      [u.schoolId, body.studentId, teacherId],
    );
    return { id: r.rows[0].id };
  });

  /** The conversation and its latest messages. Opening it marks it read (not for the office). */
  app.get('/conversations/:id', readers, async (req) => {
    const u = req.user;
    const { id } = z.object({ id: z.string().uuid() }).parse(req.params);
    const c = await load(app.db, id, u.schoolId);
    await assertReader(u, c);

    const [msgs, guardians, reads] = await Promise.all([
      app.db.query(
        `SELECT * FROM (
           SELECT m.id, m.body, m.created_at, m.sender_id, su.full_name AS sender_name, su.role AS sender_role
             FROM messages m JOIN users su ON su.id = m.sender_id
            WHERE m.conversation_id = $1 ORDER BY m.created_at DESC LIMIT ${THREAD_LIMIT}
         ) x ORDER BY created_at`,
        [id],
      ),
      app.db.query<{ id: string; name: string; relation: string }>(
        `SELECT u.id, u.full_name AS name, fg.relation FROM family_guardians fg JOIN users u ON u.id = fg.user_id
          WHERE fg.family_id = $1 AND u.is_active ORDER BY u.full_name`,
        [c.family_id],
      ),
      app.db.query<{ user_id: string; last_read_at: Date }>(
        'SELECT user_id, last_read_at FROM conversation_reads WHERE conversation_id = $1',
        [id],
      ),
    ]);

    // "Seen": when the other side last read the conversation.
    const guardianIds = new Set(guardians.rows.map((g) => g.id));
    const otherSide = (uid: string) => (u.role === 'teacher' ? guardianIds.has(uid) : uid === c.teacher_id);
    const seenAt = reads.rows
      .filter((r) => otherSide(r.user_id))
      .reduce<Date | null>((a, r) => (!a || r.last_read_at > a ? r.last_read_at : a), null);

    if (u.role !== 'admin') await markRead(app.db, id, u.sub);

    const block = replyBlock(u, c);
    return {
      id: c.id,
      student: { id: c.student_id, name: c.student_name, firstName: c.first_name, className: c.class_name },
      teacher: { id: c.teacher_id, name: c.teacher_name, isClassTeacher: c.is_class_teacher },
      guardians: guardians.rows.map((g) => ({ name: g.name, relation: g.relation })),
      canReply: block === null,
      replyBlockedReason: block,
      seenAt: u.role === 'admin' ? null : seenAt,
      messages: msgs.rows.map((m) => ({
        id: m.id,
        body: m.body,
        createdAt: m.created_at,
        senderName: m.sender_name,
        fromTeacher: m.sender_role === 'teacher',
        mine: m.sender_id === u.sub,
      })),
    };
  });

  app.post('/conversations/:id/messages', people, async (req, reply) => {
    const u = req.user;
    const { id } = z.object({ id: z.string().uuid() }).parse(req.params);
    const { body } = z
      .object({ body: z.string().trim().min(1, 'Write a message').max(MAX_BODY, `Keep it under ${MAX_BODY} characters`) })
      .parse(req.body);
    const c = await load(app.db, id, u.schoolId);
    await assertReader(u, c);
    const block = replyBlock(u, c);
    if (block) throw forbidden(block);

    const message = await withTx(app.db, async (tx) => {
      const m = await tx.query<{ id: string; created_at: Date }>(
        'INSERT INTO messages (conversation_id, sender_id, body) VALUES ($1, $2, $3) RETURNING id, created_at',
        [id, u.sub, body],
      );
      await tx.query('UPDATE conversations SET last_message_at = $2 WHERE id = $1', [id, m.rows[0].created_at]);
      await markRead(tx, id, u.sub);

      // Tell everyone else in the conversation: the teacher, and the child's other guardians.
      const sender = (await tx.query<{ full_name: string }>('SELECT full_name FROM users WHERE id = $1', [u.sub])).rows[0];
      const snippet = body.length > 140 ? body.slice(0, 137).trimEnd() + '…' : body;
      await tx.query(
        `INSERT INTO notifications (school_id, user_id, category, title, body, data, title_ur, body_ur)
         SELECT $1, x.uid, 'message', $4, $5, $6::jsonb, $8, $5
           FROM (SELECT $2::uuid AS uid
                 UNION SELECT fg.user_id FROM family_guardians fg JOIN users gu ON gu.id = fg.user_id AND gu.is_active
                        WHERE fg.family_id = $3) x
          WHERE x.uid <> $7`,
        [
          u.schoolId,
          c.teacher_id,
          c.family_id,
          `Message about ${c.first_name}`,
          `${sender.full_name}: ${snippet}`,
          JSON.stringify({ conversationId: id, studentId: c.student_id }),
          u.sub,
          `${c.first_name} کے بارے میں پیغام`,
        ],
      );
      return m.rows[0];
    });
    reply.status(201);
    return { id: message.id, body, createdAt: message.created_at, mine: true, fromTeacher: u.role === 'teacher' };
  });
}
