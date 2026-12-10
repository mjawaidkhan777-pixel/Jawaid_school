import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { withTx } from '../db/pool.js';
import { verifyCardToken } from '../lib/cardToken.js';
import { notifyFamily } from '../lib/events.js';
import { HttpError } from '../lib/errors.js';
import { urScan, urTime } from '../lib/urdu.js';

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

type Tx = Parameters<Parameters<typeof withTx>[1]>[0];
const KINDS = ['gate_in', 'gate_out', 'bus_board', 'bus_alight', 'library', 'exam_entry'] as const;

interface ScanInput {
  schoolId: string;
  cardId: string;
  kind: (typeof KINDS)[number];
  location?: string;
  deviceId?: string;
  clientScanId?: string;
  /** Set for scans made offline and uploaded later. */
  occurredAt?: string;
}

/** Records one scan and tells the parents. Used by live scans and by offline uploads. */
async function recordScan(tx: Tx, s: ScanInput) {
  if (s.clientScanId) {
    const seen = await tx.query<{ id: string }>('SELECT id FROM scan_events WHERE school_id = $1 AND client_scan_id = $2', [s.schoolId, s.clientScanId]);
    if (seen.rows[0]) return { duplicate: true as const, eventId: seen.rows[0].id, student: null };
  }
  const c = await tx.query<{ status: string; student_id: string; name: string; gender: string | null; family_id: string; photo_url: string | null; class_name: string | null; timezone: string }>(
    `SELECT ic.status, ic.student_id, s.first_name || ' ' || s.last_name AS name, s.gender, s.family_id, s.photo_url,
            cl.name AS class_name, sc.timezone
       FROM id_cards ic JOIN students s ON s.id = ic.student_id JOIN schools sc ON sc.id = ic.school_id
       LEFT JOIN classes cl ON cl.id = s.class_id
      WHERE ic.id = $1 AND ic.school_id = $2`,
    [s.cardId, s.schoolId],
  );
  const card = c.rows[0];
  if (!card) throw new HttpError(422, 'card_unknown', 'Card not recognised');
  // A card blocked after an offline scan happened still counts: the child was really there.
  if (card.status !== 'active' && !s.occurredAt) throw new HttpError(422, 'card_revoked', 'This card has been blocked');

  // Lock the student row so two simultaneous scans cannot both pass the dedupe check.
  await tx.query('SELECT 1 FROM students WHERE id = $1 FOR UPDATE', [card.student_id]);
  const at = s.occurredAt ?? new Date().toISOString();
  const recent = await tx.query<{ id: string }>(
    `SELECT id FROM scan_events WHERE student_id = $1 AND kind = $2
        AND scanned_at BETWEEN $3::timestamptz - make_interval(secs => $4) AND $3::timestamptz + make_interval(secs => $4)
      ORDER BY scanned_at DESC LIMIT 1`,
    [card.student_id, s.kind, at, DEDUPE_SECONDS],
  );
  const student = { id: card.student_id, name: card.name, className: card.class_name, photoUrl: card.photo_url };
  if (recent.rows[0]) return { duplicate: true as const, eventId: recent.rows[0].id, student };

  const ev = await tx.query<{ id: string; scanned_at: Date }>(
    `INSERT INTO scan_events (school_id, student_id, card_id, kind, location, device_id, client_scan_id, offline, scanned_at)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9) RETURNING id, scanned_at`,
    [s.schoolId, card.student_id, s.cardId, s.kind, s.location ?? null, s.deviceId ?? null, s.clientScanId ?? null, !!s.occurredAt, at],
  );
  const time = ev.rows[0].scanned_at.toLocaleTimeString('en-US', { hour: 'numeric', minute: '2-digit', timeZone: card.timezone });
  await notifyFamily(tx, card.family_id, {
    category: 'attendance',
    title: `${card.name} ${KIND_TEXT[s.kind]}`,
    body: `${card.name} ${KIND_TEXT[s.kind]} at ${time}${s.location ? ` (${s.location})` : ''}.`,
    ur: {
      title: `${card.name} ${urScan(s.kind, card.gender)}`,
      body: `${card.name} ${urTime(ev.rows[0].scanned_at, card.timezone)} ${urScan(s.kind, card.gender)}${s.location ? ` (${s.location})` : ''}۔`,
    },
    data: { studentId: card.student_id, kind: s.kind },
  });
  // The gate screen shows the photo so staff can confirm the card belongs to the child.
  return { duplicate: false as const, eventId: ev.rows[0].id, scannedAt: ev.rows[0].scanned_at, student };
}

export default async function scanRoutes(app: FastifyInstance) {
  const scanners = { preHandler: app.requireRole('gate', 'admin', 'teacher') };
  const Scan = z.object({
    cardToken: z.string().min(10),
    kind: z.enum(KINDS),
    location: z.string().max(100).optional(),
    deviceId: z.string().max(100).optional(),
    clientScanId: z.string().min(8).max(100).optional(),
  });

  app.post('/scan', scanners, async (req) => {
    const b = Scan.parse(req.body);
    const cardId = verifyCardToken(b.cardToken, app.config.cardKeys.publicKey);
    if (!cardId) throw new HttpError(422, 'card_invalid', 'Card is not genuine');
    return withTx(app.db, (tx) => recordScan(tx, { ...b, schoolId: req.user.schoolId, cardId }));
  });

  /** Uploads scans made while the scanner had no internet. Each one is processed on its own. */
  app.post('/scan/sync', scanners, async (req) => {
    const b = z.object({
      scans: z.array(Scan.extend({ clientScanId: z.string().min(8).max(100), occurredAt: z.iso.datetime({ offset: true }) })).min(1).max(1000),
    }).parse(req.body);
    const results = [];
    for (const s of b.scans) {
      const cardId = verifyCardToken(s.cardToken, app.config.cardKeys.publicKey);
      if (!cardId) {
        results.push({ clientScanId: s.clientScanId, ok: false, error: 'card_invalid' });
        continue;
      }
      if (new Date(s.occurredAt).getTime() > Date.now() + 5 * 60_000) {
        results.push({ clientScanId: s.clientScanId, ok: false, error: 'future_timestamp' });
        continue;
      }
      try {
        const r = await withTx(app.db, (tx) => recordScan(tx, { ...s, schoolId: req.user.schoolId, cardId }));
        results.push({ clientScanId: s.clientScanId, ok: true, duplicate: r.duplicate, studentName: r.student?.name ?? null });
      } catch (err) {
        if (!(err instanceof HttpError)) throw err;
        results.push({ clientScanId: s.clientScanId, ok: false, error: err.code });
      }
    }
    return { results };
  });

  /**
   * Who holds which active card, so an offline scanner can show the child's name and class
   * (and the canteen their allergies) without the server.
   */
  app.get('/scanner/roster', { preHandler: app.requireRole('gate', 'canteen', 'admin', 'teacher') }, async (req) => {
    const { rows } = await app.db.query(
      `SELECT ic.id AS card_id, s.id AS student_id, s.first_name || ' ' || s.last_name AS name,
              cl.name AS class_name, s.photo_url, s.allergies
         FROM id_cards ic JOIN students s ON s.id = ic.student_id LEFT JOIN classes cl ON cl.id = s.class_id
        WHERE ic.school_id = $1 AND ic.status = 'active' AND s.status = 'active'
        ORDER BY s.first_name, s.last_name`,
      [req.user.schoolId],
    );
    return { asOf: new Date().toISOString(), cards: rows };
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
