import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import QRCode from 'qrcode';
import { withTx } from '../db/pool.js';
import { signCardToken } from '../lib/cardToken.js';
import { audit } from '../lib/events.js';
import { notFound } from '../lib/errors.js';

export default async function cardRoutes(app: FastifyInstance) {
  const admin = { preHandler: app.requireRole('admin') };
  const scanners = { preHandler: app.requireRole('admin', 'canteen', 'gate', 'teacher') };

  /** Issues a new card. Any existing active card for the student is revoked (lost / replaced). */
  app.post('/students/:id/cards', admin, async (req, reply) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const { reason } = z.object({ reason: z.string().default('new card') }).parse(req.body ?? {});
    const card = await withTx(app.db, async (tx) => {
      const st = await tx.query('SELECT id FROM students WHERE id = $1 AND school_id = $2 FOR UPDATE', [id, req.user.schoolId]);
      if (!st.rowCount) throw notFound('Student');
      const revoked = await tx.query(
        `UPDATE id_cards SET status = 'revoked', revoked_at = now(), revoke_reason = $2
          WHERE student_id = $1 AND status = 'active' RETURNING id`,
        [id, `replaced: ${reason}`],
      );
      const { rows } = await tx.query<{ id: string; issued_at: string }>(
        'INSERT INTO id_cards (school_id, student_id) VALUES ($1, $2) RETURNING id, issued_at',
        [req.user.schoolId, id],
      );
      await audit(tx, {
        schoolId: req.user.schoolId, actorId: req.user.sub, action: 'card.issue', entity: 'id_cards',
        entityId: rows[0].id, after: { studentId: id, replaced: revoked.rows.map((r) => r.id) }, reason,
      });
      return rows[0];
    });
    return reply.status(201).send({ ...card, token: signCardToken(card.id, app.config.cardKeys) });
  });

  app.post('/cards/:id/revoke', { preHandler: app.requireRole('admin', 'parent') }, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const { reason } = z.object({ reason: z.string().min(2) }).parse(req.body);
    const c = await app.db.query<{ student_id: string }>('SELECT student_id FROM id_cards WHERE id = $1 AND school_id = $2', [id, req.user.schoolId]);
    if (!c.rows[0]) throw notFound('Card');
    // Parents can block their own child's card immediately (lost card), admins any card.
    await app.assertStudentAccess(req.user, c.rows[0].student_id);
    const { rows } = await app.db.query(
      `UPDATE id_cards SET status = 'revoked', revoked_at = COALESCE(revoked_at, now()), revoke_reason = COALESCE(revoke_reason, $2)
        WHERE id = $1 RETURNING id, status, revoked_at`,
      [id, reason],
    );
    await audit(app.db, { schoolId: req.user.schoolId, actorId: req.user.sub, action: 'card.revoke', entity: 'id_cards', entityId: id, reason });
    return rows[0];
  });

  /** QR image for printing on the PVC card. */
  app.get('/cards/:id/qr.png', admin, async (req, reply) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const c = await app.db.query('SELECT id, status FROM id_cards WHERE id = $1 AND school_id = $2', [id, req.user.schoolId]);
    if (!c.rows[0]) throw notFound('Card');
    const png = await QRCode.toBuffer(signCardToken(id, app.config.cardKeys), { errorCorrectionLevel: 'M', width: 400, margin: 1 });
    return reply.type('image/png').send(png);
  });

  /** Public key for offline verification on scanner devices. */
  app.get('/cards/public-key', scanners, async () => ({
    alg: 'Ed25519',
    publicKeyPem: app.config.cardKeys.publicKey.export({ type: 'spki', format: 'pem' }).toString(),
  }));

  /** Revocation list for offline scanners to sync. */
  app.get('/cards/revoked', scanners, async (req) => {
    const { since } = z.object({ since: z.iso.datetime({ offset: true }).optional() }).parse(req.query);
    const { rows } = await app.db.query(
      `SELECT id, revoked_at FROM id_cards WHERE school_id = $1 AND status = 'revoked'
          AND ($2::timestamptz IS NULL OR revoked_at > $2) ORDER BY revoked_at`,
      [req.user.schoolId, since ?? null],
    );
    return { asOf: new Date().toISOString(), revoked: rows };
  });
}
