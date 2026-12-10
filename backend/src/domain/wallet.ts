import type { Db, Tx } from '../db/pool.js';
import { withTx } from '../db/pool.js';
import { HttpError, badRequest, notFound } from '../lib/errors.js';
import { notifyFamily, formatMoney } from '../lib/events.js';
import { verifySecret } from '../lib/password.js';

type Q = Db | Tx;

export async function ensureWallet(q: Q, schoolId: string, studentId: string): Promise<void> {
  await q.query(
    `INSERT INTO wallets (student_id, school_id) VALUES ($1, $2) ON CONFLICT (student_id) DO NOTHING`,
    [studentId, schoolId],
  );
}

/** Credits a wallet inside an existing transaction (used by top-up payments and refunds). */
export async function creditWallet(
  tx: Tx,
  schoolId: string,
  studentId: string,
  amountMinor: number,
  type: 'topup' | 'refund' | 'adjustment',
  meta: Record<string, unknown> = {},
): Promise<number> {
  await ensureWallet(tx, schoolId, studentId);
  const { rows } = await tx.query<{ balance_minor: number; family_id: string; currency: string }>(
    `UPDATE wallets w SET balance_minor = balance_minor + $2, updated_at = now()
       FROM students s, schools sc
      WHERE w.student_id = $1 AND s.id = w.student_id AND sc.id = w.school_id
      RETURNING w.balance_minor, s.family_id, sc.currency`,
    [studentId, amountMinor],
  );
  const w = rows[0];
  await tx.query(
    `INSERT INTO wallet_transactions (school_id, student_id, type, amount_minor, balance_after, items)
     VALUES ($1,$2,$3,$4,$5,$6)`,
    [schoolId, studentId, type, amountMinor, w.balance_minor, JSON.stringify(meta)],
  );
  if (type === 'topup') {
    await notifyFamily(tx, w.family_id, {
      category: 'wallet',
      title: 'Wallet topped up',
      body: `${formatMoney(amountMinor, w.currency)} added. New balance ${formatMoney(w.balance_minor, w.currency)}.`,
      ur: {
        title: 'والٹ میں رقم جمع ہو گئی',
        body: `${formatMoney(amountMinor, w.currency)} جمع ہوئے۔ نیا بیلنس ${formatMoney(w.balance_minor, w.currency)}۔`,
      },
      data: { studentId },
    });
  }
  return w.balance_minor;
}

export interface PurchaseRequest {
  schoolId: string;
  cardId: string;
  items: { itemId: string; qty: number }[];
  pin?: string;
  clientTxnId: string;
  deviceId?: string;
  /** Set for purchases made while the POS was offline and synced later. */
  offline?: boolean;
  occurredAt?: string;
}

export interface PurchaseResult {
  transactionId: string;
  studentId: string;
  studentName: string;
  totalMinor: number;
  balanceAfter: number;
  duplicate: boolean;
  flags: string[];
}

/** Error raised when a purchase is refused at the counter. `code` is shown on the POS screen. */
export class PurchaseDeclined extends HttpError {
  constructor(code: string, message: string, details?: unknown) {
    super(422, code, message, details);
  }
}

/**
 * Canteen / bookshop purchase with a QR card.
 *
 * Online purchases are refused when they break a rule. Offline purchases have already
 * happened (the child has the food), so they are recorded and flagged instead, and the
 * parent is notified; the balance may go negative and is recovered on the next top-up.
 */
export async function purchase(db: Db, req: PurchaseRequest): Promise<PurchaseResult> {
  if (req.items.length === 0) throw badRequest('empty_cart', 'No items');
  return withTx(db, async (tx) => {
    const dup = await tx.query<{ id: string; student_id: string; amount_minor: number; balance_after: number; flagged: string | null }>(
      `SELECT id, student_id, amount_minor, balance_after, flagged FROM wallet_transactions
        WHERE school_id = $1 AND client_txn_id = $2`,
      [req.schoolId, req.clientTxnId],
    );
    if (dup.rows[0]) {
      const d = dup.rows[0];
      const st = await tx.query<{ name: string }>(
        `SELECT first_name || ' ' || last_name AS name FROM students WHERE id = $1`,
        [d.student_id],
      );
      return {
        transactionId: d.id,
        studentId: d.student_id,
        studentName: st.rows[0]?.name ?? '',
        totalMinor: -d.amount_minor,
        balanceAfter: d.balance_after,
        duplicate: true,
        flags: d.flagged ? d.flagged.split(',') : [],
      };
    }

    const card = await tx.query<{ id: string; status: string; student_id: string }>(
      'SELECT id, status, student_id FROM id_cards WHERE id = $1 AND school_id = $2',
      [req.cardId, req.schoolId],
    );
    const c = card.rows[0];
    if (!c) throw new PurchaseDeclined('card_unknown', 'Card not recognised');
    const flags: string[] = [];
    if (c.status !== 'active') {
      if (!req.offline) throw new PurchaseDeclined('card_revoked', 'This card has been blocked');
      flags.push('revoked_card');
    }

    const st = await tx.query<{ id: string; name: string; family_id: string; allergies: string[]; status: string; timezone: string; currency: string }>(
      `SELECT s.id, s.first_name || ' ' || s.last_name AS name, s.family_id, s.allergies, s.status,
              sc.timezone, sc.currency
         FROM students s JOIN schools sc ON sc.id = s.school_id WHERE s.id = $1`,
      [c.student_id],
    );
    const student = st.rows[0];
    if (student.status !== 'active' && !req.offline) throw new PurchaseDeclined('student_inactive', 'Student is not active');

    await ensureWallet(tx, req.schoolId, student.id);
    const w = await tx.query<{
      balance_minor: number;
      daily_limit_minor: number | null;
      pin_hash: string | null;
      pin_threshold_minor: number | null;
      blocked_categories: string[];
      blocked_item_ids: string[];
    }>('SELECT * FROM wallets WHERE student_id = $1 FOR UPDATE', [student.id]);
    const wallet = w.rows[0];

    // Price the cart from the server's catalogue, never from the client.
    const ids = [...new Set(req.items.map((i) => i.itemId))];
    const itemsRes = await tx.query<{ id: string; name: string; category: string; price_minor: number; allergens: string[]; is_active: boolean }>(
      'SELECT id, name, category, price_minor, allergens, is_active FROM pos_items WHERE school_id = $1 AND id = ANY($2::uuid[])',
      [req.schoolId, ids],
    );
    const catalogue = new Map(itemsRes.rows.map((r) => [r.id, r]));
    const lines = req.items.map((i) => {
      const item = catalogue.get(i.itemId);
      if (!item || !item.is_active) throw badRequest('unknown_item', `Item ${i.itemId} is not available`);
      if (!Number.isInteger(i.qty) || i.qty < 1 || i.qty > 50) throw badRequest('invalid_qty', 'Invalid quantity');
      return { item, qty: i.qty, lineTotal: item.price_minor * i.qty };
    });
    const total = lines.reduce((t, l) => t + l.lineTotal, 0);

    const decline = (code: string, message: string, details?: unknown) => {
      if (!req.offline) throw new PurchaseDeclined(code, message, details);
      flags.push(code);
    };

    // 1. Parent-blocked items and categories.
    const blocked = lines.filter(
      (l) => wallet.blocked_item_ids.includes(l.item.id) || wallet.blocked_categories.includes(l.item.category),
    );
    if (blocked.length) decline('item_blocked', 'Blocked by parent', blocked.map((l) => l.item.name));

    // 2. Allergies recorded on the student's profile.
    const allergic = lines.filter((l) => l.item.allergens.some((a) => student.allergies.includes(a)));
    if (allergic.length) decline('allergy', 'Contains an allergen for this student', allergic.map((l) => l.item.name));

    // 3. Daily spending limit (calendar day in the school's time zone).
    if (wallet.daily_limit_minor !== null) {
      const spent = await tx.query<{ spent: number }>(
        `SELECT COALESCE(-SUM(amount_minor), 0) AS spent FROM wallet_transactions
          WHERE student_id = $1 AND type = 'purchase'
            AND (occurred_at AT TIME ZONE $2)::date = (COALESCE($3::timestamptz, now()) AT TIME ZONE $2)::date`,
        [student.id, student.timezone, req.occurredAt ?? null],
      );
      if (spent.rows[0].spent + total > wallet.daily_limit_minor) {
        decline('daily_limit', 'Daily spending limit reached', {
          limitMinor: wallet.daily_limit_minor,
          spentMinor: spent.rows[0].spent,
        });
      }
    }

    // 4. PIN above threshold (online only: offline scanners do not hold PIN hashes).
    if (!req.offline && wallet.pin_hash && wallet.pin_threshold_minor !== null && total > wallet.pin_threshold_minor) {
      if (!req.pin) throw new PurchaseDeclined('pin_required', 'PIN required for this amount');
      if (!(await verifySecret(req.pin, wallet.pin_hash))) throw new PurchaseDeclined('pin_incorrect', 'Incorrect PIN');
    }

    // 5. Balance.
    if (wallet.balance_minor < total) decline('insufficient_balance', 'Not enough balance', { balanceMinor: wallet.balance_minor });

    const balanceAfter = wallet.balance_minor - total;
    await tx.query('UPDATE wallets SET balance_minor = $2, updated_at = now() WHERE student_id = $1', [student.id, balanceAfter]);
    const ins = await tx.query<{ id: string }>(
      `INSERT INTO wallet_transactions
         (school_id, student_id, type, amount_minor, balance_after, items, card_id, device_id,
          client_txn_id, offline, flagged, occurred_at)
       VALUES ($1,$2,'purchase',$3,$4,$5,$6,$7,$8,$9,$10, COALESCE($11::timestamptz, now()))
       RETURNING id`,
      [
        req.schoolId,
        student.id,
        -total,
        balanceAfter,
        JSON.stringify(lines.map((l) => ({ itemId: l.item.id, name: l.item.name, qty: l.qty, priceMinor: l.item.price_minor }))),
        c.id,
        req.deviceId ?? null,
        req.clientTxnId,
        !!req.offline,
        flags.length ? flags.join(',') : null,
        req.occurredAt ?? null,
      ],
    );

    const summary = lines.map((l) => `${l.qty}× ${l.item.name}`).join(', ');
    await notifyFamily(tx, student.family_id, {
      category: 'wallet',
      title: flags.length ? `Purchase needs attention (${student.name})` : `Purchase by ${student.name}`,
      body:
        `${summary}: ${formatMoney(total, student.currency)}. Balance ${formatMoney(balanceAfter, student.currency)}.` +
        (flags.length ? ` Flags: ${flags.join(', ')}.` : ''),
      ur: {
        title: flags.length ? `خریداری پر توجہ درکار ہے (${student.name})` : `${student.name} کی خریداری`,
        body:
          `${summary}: ${formatMoney(total, student.currency)}۔ بیلنس ${formatMoney(balanceAfter, student.currency)}۔` +
          (flags.length ? ` جانچ درکار ہے: ${flags.join('، ')}۔` : ''),
      },
      data: { studentId: student.id, transactionId: ins.rows[0].id },
    });

    return {
      transactionId: ins.rows[0].id,
      studentId: student.id,
      studentName: student.name,
      totalMinor: total,
      balanceAfter,
      duplicate: false,
      flags,
    };
  });
}

export async function getWallet(q: Q, schoolId: string, studentId: string) {
  await ensureWallet(q, schoolId, studentId);
  const w = await q.query(
    `SELECT balance_minor, daily_limit_minor, pin_threshold_minor, (pin_hash IS NOT NULL) AS pin_set,
            blocked_categories, blocked_item_ids
       FROM wallets WHERE student_id = $1 AND school_id = $2`,
    [studentId, schoolId],
  );
  if (!w.rows[0]) throw notFound('Wallet');
  const tx = await q.query(
    `SELECT id, type, amount_minor, balance_after, items, offline, flagged, occurred_at
       FROM wallet_transactions WHERE student_id = $1 ORDER BY occurred_at DESC LIMIT 50`,
    [studentId],
  );
  return { ...w.rows[0], transactions: tx.rows };
}
