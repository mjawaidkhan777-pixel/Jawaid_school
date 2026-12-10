import type { Db, Tx } from '../db/pool.js';

type Q = Db | Tx;

export async function audit(
  q: Q,
  e: {
    schoolId: string;
    actorId?: string | null;
    action: string;
    entity: string;
    entityId?: string | null;
    before?: unknown;
    after?: unknown;
    reason?: string | null;
  },
): Promise<void> {
  await q.query(
    `INSERT INTO audit_log (school_id, actor_id, action, entity, entity_id, before, after, reason)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8)`,
    [
      e.schoolId,
      e.actorId ?? null,
      e.action,
      e.entity,
      e.entityId ?? null,
      e.before === undefined ? null : JSON.stringify(e.before),
      e.after === undefined ? null : JSON.stringify(e.after),
      e.reason ?? null,
    ],
  );
}

/** An alert in English, with its Urdu wording for people who chose Urdu. */
export interface Alert {
  category: string;
  title: string;
  body: string;
  ur?: { title: string; body: string };
  data?: Record<string, unknown>;
}

/**
 * Writes a notification for every guardian of a family. The notifications table is an
 * outbox: a push worker (FCM / APNs / SMS / WhatsApp) delivers rows where pushed_at IS NULL.
 */
export async function notifyFamily(
  q: Q,
  familyId: string,
  n: Alert,
): Promise<number> {
  const res = await q.query(
    `INSERT INTO notifications (school_id, user_id, category, title, body, data, title_ur, body_ur)
     SELECT u.school_id, u.id, $2, $3, $4, $5, $6, $7
       FROM family_guardians fg JOIN users u ON u.id = fg.user_id
      WHERE fg.family_id = $1 AND u.is_active`,
    [familyId, n.category, n.title, n.body, n.data ? JSON.stringify(n.data) : null, n.ur?.title ?? null, n.ur?.body ?? null],
  );
  return res.rowCount ?? 0;
}

/** "2026-12-12" -> "12 Dec 2026" */
export function formatDate(isoDate: string): string {
  const d = new Date(`${isoDate.slice(0, 10)}T00:00:00Z`);
  return d.toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric', timeZone: 'UTC' });
}

export function formatMoney(minor: number, currency = 'PKR'): string {
  const symbol = currency === 'PKR' ? 'Rs' : currency;
  const major = minor / 100;
  return `${symbol} ${major.toLocaleString('en-US', { minimumFractionDigits: 0, maximumFractionDigits: 2 })}`;
}

/** Writes one notification per guardian of every active student in the class (or the whole school when classId is null). */
export async function notifyClassFamilies(q: Db | Tx, schoolId: string, classId: string | null, n: Alert): Promise<number> {
  const res = await q.query(
    `INSERT INTO notifications (school_id, user_id, category, title, body, data, title_ur, body_ur)
     SELECT DISTINCT u.school_id, u.id, $3::text, $4::text, $5::text, $6::jsonb, $7::text, $8::text
       FROM students s
       JOIN family_guardians fg ON fg.family_id = s.family_id
       JOIN users u ON u.id = fg.user_id AND u.is_active
      WHERE s.school_id = $1 AND s.status = 'active' AND ($2::uuid IS NULL OR s.class_id = $2)`,
    [schoolId, classId, n.category, n.title, n.body, n.data ? JSON.stringify(n.data) : null, n.ur?.title ?? null, n.ur?.body ?? null],
  );
  return res.rowCount ?? 0;
}

/** Writes a notification for one staff member or parent. */
export async function notifyUser(q: Db | Tx, schoolId: string, userId: string, n: Alert): Promise<void> {
  await q.query(
    `INSERT INTO notifications (school_id, user_id, category, title, body, data, title_ur, body_ur) VALUES ($1,$2,$3,$4,$5,$6,$7,$8)`,
    [schoolId, userId, n.category, n.title, n.body, n.data ? JSON.stringify(n.data) : null, n.ur?.title ?? null, n.ur?.body ?? null],
  );
}
