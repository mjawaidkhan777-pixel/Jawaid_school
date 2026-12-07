import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { withTx } from '../db/pool.js';
import { verifyCardToken } from '../lib/cardToken.js';
import { notifyFamily } from '../lib/events.js';
import { HttpError } from '../lib/errors.js';

const KIND_TEXT: Record<string, string> = {
  gate_in: 'entered school',
  gate_out: 'left school',
  bus_board: 'boarded the bus',
  bus_alight: 'got off the bus',
  library: 'visited the library',
  exam_entry: 'entered the exam hall',
};

/** Repeated scans of the same kind within this window are treated as one. */
const DEDUPE_SECONDS = 120;

export default async function scanRoutes(app: FastifyInstance) {
  app.post('/scan', { preHandler: app.requireRole('gate', 'admin', 'teacher') }, async (req) => {
    const b = z.object({
      cardToken: z.string().min(10),
      kind: z.enum(['gate_in', 'gate_out', 'bus_board', 'bus_alight', 'library', 'exam_entry']),
      location: z.string().max(100).optional(),
      deviceId: z.string().max(100).optional(),
    }).parse(req.body);

    const cardId = verifyCardToken(b.cardToken, app.config.cardKeys.publicKey);
    if (!cardId) throw new HttpError(422, 'card_invalid', 'Card is not genuine');

    return withTx(app.db, async (tx) => {
      const c = await tx.query<{ status: string; student_id: string; name: string; family_id: string; photo_url: string | null; class_name: string | null; timezone: string }>(
        `SELECT ic.status, ic.student_id, s.first_name || ' ' || s.last_name AS name, s.family_id, s.photo_url,
                cl.name AS class_name, sc.timezone
           FROM id_cards ic JOIN students s ON s.id = ic.student_id JOIN schools sc ON sc.id = ic.school_id
           LEFT JOIN classes cl ON cl.id = s.class_id
          WHERE ic.id = $1 AND ic.school_id = $2`,
        [cardId, req.user.schoolId],
      );
      const card = c.rows[0];
      if (!card) throw new HttpError(422, 'card_unknown', 'Card not recognised');
      if (card.status !== 'active') throw new HttpError(422, 'card_revoked', 'This card has been blocked');

      // Lock the student row so two simultaneous scans cannot both pass the dedupe check.
      await tx.query('SELECT 1 FROM students WHERE id = $1 FOR UPDATE', [card.student_id]);
      const recent = await tx.query(
        `SELECT id, scanned_at FROM scan_events WHERE student_id = $1 AND kind = $2
            AND scanned_at > now() - make_interval(secs => $3) ORDER BY scanned_at DESC LIMIT 1`,
        [card.student_id, b.kind, DEDUPE_SECONDS],
      );
      const student = { id: card.student_id, name: card.name, className: card.class_name, photoUrl: card.photo_url };
      if (recent.rows[0]) return { duplicate: true, eventId: recent.rows[0].id, student };

      const ev = await tx.query<{ id: string; scanned_at: Date }>(
        `INSERT INTO scan_events (school_id, student_id, card_id, kind, location, device_id)
         VALUES ($1,$2,$3,$4,$5,$6) RETURNING id, scanned_at`,
        [req.user.schoolId, card.student_id, cardId, b.kind, b.location ?? null, b.deviceId ?? null],
      );
      const time = ev.rows[0].scanned_at.toLocaleTimeString('en-US', { hour: 'numeric', minute: '2-digit', timeZone: card.timezone });
      await notifyFamily(tx, card.family_id, {
        category: 'attendance',
        title: `${card.name} ${KIND_TEXT[b.kind]}`,
        body: `${card.name} ${KIND_TEXT[b.kind]} at ${time}${b.location ? ` (${b.location})` : ''}.`,
        data: { studentId: card.student_id, kind: b.kind },
      });
      // The gate screen shows the photo so staff can confirm the card belongs to the child.
      return { duplicate: false, eventId: ev.rows[0].id, scannedAt: ev.rows[0].scanned_at, student };
    });
  });

  app.get('/students/:id/scans', { preHandler: app.requireRole('parent', 'admin', 'teacher') }, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    await app.assertStudentAccess(req.user, id);
    const { rows } = await app.db.query(
      'SELECT id, kind, location, scanned_at FROM scan_events WHERE student_id = $1 ORDER BY scanned_at DESC LIMIT 100',
      [id],
    );
    return rows;
  });
}
