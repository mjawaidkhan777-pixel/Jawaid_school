/**
 * End-to-end API tests against a real PostgreSQL database (TEST_DATABASE_URL).
 * The schema is dropped and re-created at the start of the run.
 */
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import type { FastifyInstance } from 'fastify';
import { randomUUID } from 'node:crypto';
import { buildApp } from '../src/app.js';
import { createPool, type Db } from '../src/db/pool.js';
import { migrate } from '../src/db/migrate.js';
import { generateCardKeys, loadCardKeys, signCardToken } from '../src/lib/cardToken.js';
import { hashSecret } from '../src/lib/password.js';
import { signWebhook } from '../src/routes/payments.js';
import type { AppConfig } from '../src/config.js';

process.env.ALLOW_DEMO_PAYMENTS = 'true';

const DB_URL = process.env.TEST_DATABASE_URL ?? 'postgres://school:school@localhost:5432/school_test';
const RS = (n: number) => n * 100;
const PW = 'Password123!';

let db: Db;
let app: FastifyInstance;
let config: AppConfig;
let schoolId: string;
const tokens: Record<string, string> = {};
const ids: Record<string, string> = {};

async function call(method: string, url: string, who?: string, body?: unknown, headers: Record<string, string> = {}) {
  const res = await app.inject({
    method: method as 'GET',
    url: `/api${url}`,
    headers: { ...(who ? { authorization: `Bearer ${tokens[who]}` } : {}), ...headers },
    ...(body !== undefined ? { payload: body as object } : {}),
  });
  const json = res.headers['content-type']?.toString().includes('application/json') ? res.json() : res.body;
  return { status: res.statusCode, body: json as any, raw: res };
}

async function webhook(provider: string, payload: object) {
  const raw = JSON.stringify(payload);
  return call('POST', `/payments/webhook/${provider}`, undefined, raw, {
    'content-type': 'application/json',
    'x-signature': signWebhook(raw, config.paymentWebhookSecret),
  });
}

beforeAll(async () => {
  db = createPool(DB_URL);
  await db.query('DROP SCHEMA public CASCADE; CREATE SCHEMA public;');
  await migrate(db, () => {});
  config = {
    databaseUrl: DB_URL,
    jwtSecret: 'test-secret-test-secret-test-secret',
    cardKeys: loadCardKeys(generateCardKeys().privatePem),
    paymentWebhookSecret: 'whsec_test',
    port: 0,
  };
  app = await buildApp(config, db);

  schoolId = (await db.query<{ id: string }>(`INSERT INTO schools (name) VALUES ('Test School') RETURNING id`)).rows[0].id;
  const pw = await hashSecret(PW);
  for (const [key, role] of [['admin', 'admin'], ['accounts', 'accountant'], ['canteen', 'canteen'], ['gate', 'gate'], ['parent', 'parent'], ['otherParent', 'parent']]) {
    const u = await db.query<{ id: string }>(
      'INSERT INTO users (school_id, email, full_name, role, password_hash) VALUES ($1,$2,$3,$4,$5) RETURNING id',
      [schoolId, `${key.toLowerCase()}@t.school`, key, role, pw],
    );
    ids[key] = u.rows[0].id;
    const login = await call('POST', '/auth/login', undefined, { schoolId, email: `${key.toLowerCase()}@t.school`, password: PW });
    expect(login.status).toBe(200);
    tokens[key] = login.body.token;
  }
});

afterAll(async () => {
  await app?.close();
  await db?.end();
});

describe('auth', () => {
  it('rejects a wrong password with a generic message', async () => {
    const r = await call('POST', '/auth/login', undefined, { schoolId, email: 'admin@t.school', password: 'nope' });
    expect(r.status).toBe(401);
    expect(r.body.message).toBe('Invalid email or password');
  });

  it('blocks roles from admin endpoints', async () => {
    expect((await call('POST', '/classes', 'parent', { name: 'X', level: 1 })).status).toBe(403);
    expect((await call('POST', '/classes', undefined, { name: 'X', level: 1 })).status).toBe(401);
  });
});

describe('setup: classes, fees, family of three', () => {
  it('creates classes, fee types and fee structures', async () => {
    for (const [k, level] of [['g2', 2], ['g6', 6], ['g9', 9]] as const) {
      const r = await call('POST', '/classes', 'admin', { name: `Grade ${level}`, level });
      expect(r.status).toBe(201);
      ids[k] = r.body.id;
    }
    const t = await call('POST', '/fee-types', 'admin', { code: 'TUITION', name: 'Tuition fee', siblingDiscountApplies: true });
    const tr = await call('POST', '/fee-types', 'admin', { code: 'TRANSPORT', name: 'Transport fee' });
    ids.tuition = t.body.id;
    ids.transport = tr.body.id;
    for (const c of ['g2', 'g6', 'g9']) {
      expect((await call('PUT', '/fee-structures', 'admin', { classId: ids[c], feeTypeId: ids.tuition, amountMinor: RS(10_000) })).status).toBe(200);
    }
    await call('PUT', '/fee-structures', 'admin', { classId: ids.g6, feeTypeId: ids.transport, amountMinor: RS(3_000) });
  });

  it('creates the family and links siblings by guardian CNIC', async () => {
    const f = await call('POST', '/families', 'admin', {
      familyCode: 'FAM-001', guardianName: 'Imran Khan', guardianNationalId: '35202-1234567-1', guardianUserIds: [ids.parent],
    });
    expect(f.status).toBe(201);
    ids.family = f.body.id;

    const other = await call('POST', '/families', 'admin', {
      familyCode: 'FAM-002', guardianName: 'Other', guardianNationalId: '35202-7654321-1', guardianUserIds: [ids.otherParent],
    });
    ids.otherFamily = other.body.id;

    // Lookup ignores dashes, so the admissions desk finds the existing family.
    const look = await call('GET', '/families/lookup?nationalId=3520212345671', 'admin');
    expect(look.body.id).toBe(ids.family);

    for (const [k, first, dob, cls, allergies] of [
      ['bilal', 'Bilal', '2019-01-20', 'g2', ['peanuts']],
      ['ahmed', 'Ahmed', '2012-03-14', 'g9', []],
      ['sara', 'Sara', '2015-07-02', 'g6', []],
    ] as const) {
      const r = await call('POST', '/students', 'admin', {
        familyId: ids.family, classId: ids[cls], admissionNo: `A-${k}`, firstName: first, lastName: 'Khan', dateOfBirth: dob, allergies,
      });
      expect(r.status).toBe(201);
      ids[k] = r.body.id;
    }
    const o = await call('POST', '/students', 'admin', {
      familyId: ids.otherFamily, classId: ids.g2, admissionNo: 'B-1', firstName: 'Zara', lastName: 'Ali', dateOfBirth: '2018-01-01',
    });
    ids.zara = o.body.id;
  });
});

describe('sibling discount via API', () => {
  it('defaults to 15% for every younger sibling when no policy row exists', async () => {
    const r = await call('GET', `/billing/preview?familyId=${ids.family}&period=2027-01-01`, 'accounts');
    expect(r.status).toBe(200);
    const by = Object.fromEntries(r.body.students.map((s: any) => [s.studentId, s]));
    expect(by[ids.ahmed].totalMinor).toBe(RS(10_000));
    expect(by[ids.sara].totalMinor).toBe(RS(8_500 + 3_000)); // transport not discounted
    expect(by[ids.bilal].totalMinor).toBe(RS(8_500));
    expect(r.body.savedMinor).toBe(RS(3_000));
  });

  it('admin changes the policy from a given month; earlier months keep the old rate', async () => {
    const r = await call('PUT', '/settings/sibling-discount', 'admin', { defaultValue: 20, effectiveFrom: '2027-03-01', reason: 'board decision' });
    expect(r.status).toBe(200);
    const feb = await call('GET', `/billing/preview?familyId=${ids.family}&period=2027-02-01`, 'accounts');
    const mar = await call('GET', `/billing/preview?familyId=${ids.family}&period=2027-03-01`, 'accounts');
    expect(feb.body.savedMinor).toBe(RS(3_000));
    expect(mar.body.savedMinor).toBe(RS(4_000));

    const log = await call('GET', '/audit-log?entity=sibling_discount_policies', 'admin');
    expect(log.body[0].reason).toBe('board decision');
  });

  it('rejects an invalid percentage and a mid-month effective date', async () => {
    expect((await call('PUT', '/settings/sibling-discount', 'admin', { defaultValue: 150 })).status).toBe(400);
    expect((await call('PUT', '/settings/sibling-discount', 'admin', { defaultValue: 10, effectiveFrom: '2027-03-15' })).status).toBe(400);
    expect((await call('PUT', '/settings/sibling-discount', 'accounts', { defaultValue: 10 })).status).toBe(403);
  });

  it('per-family override with a reason, recorded in the audit log', async () => {
    const r = await call('PUT', `/families/${ids.family}/sibling-discount`, 'admin', { value: 25, reason: 'staff child' });
    expect(r.body.sibling_discount_override).toBe(25);
    const p = await call('GET', `/billing/preview?familyId=${ids.family}&period=2027-01-01`, 'accounts');
    expect(p.body.savedMinor).toBe(RS(5_000));
    await call('PUT', `/families/${ids.family}/sibling-discount`, 'admin', { value: null, reason: 'reset' });
  });
});

describe('invoices and payments', () => {
  it('generates vouchers once per student per month (idempotent)', async () => {
    const r = await call('POST', '/billing/generate', 'accounts', { period: '2027-01-01', dueDate: '2027-01-10' });
    expect(r.body).toEqual({ created: 4, skippedExisting: 0, families: 2 });
    const again = await call('POST', '/billing/generate', 'accounts', { period: '2027-01-01', dueDate: '2027-01-10' });
    expect(again.body).toEqual({ created: 0, skippedExisting: 4, families: 0 });

    const list = await call('GET', `/invoices?period=2027-01-01&familyId=${ids.family}`, 'accounts');
    expect(list.body.map((i: any) => [i.student_name, i.sibling_position, i.total_minor])).toEqual([
      ['Ahmed Khan', 1, RS(10_000)],
      ['Sara Khan', 2, RS(11_500)],
      ['Bilal Khan', 3, RS(8_500)],
    ]);
    ids.saraInvoice = list.body[1].id;
    ids.saraVoucher = list.body[1].voucher_no;
    expect(ids.saraVoucher).toMatch(/^202701\d{7}$/);
  });

  it('parent sees family vouchers with discount and a QR to pay', async () => {
    const r = await call('GET', '/me/invoices', 'parent');
    expect(r.body.outstandingMinor).toBe(RS(30_000));
    const sara = r.body.invoices.find((i: any) => i.id === ids.saraInvoice);
    expect(sara.sibling_discount_minor).toBe(RS(1_500));

    const inv = await call('GET', `/invoices/${ids.saraInvoice}`, 'parent');
    expect(inv.body.qrPayload).toContain(`/v/${ids.saraVoucher}`);
    const png = await call('GET', `/invoices/${ids.saraInvoice}/qr.png`, 'parent');
    expect(png.raw.headers['content-type']).toBe('image/png');
  });

  it("parent cannot see another family's invoice", async () => {
    expect((await call('GET', `/invoices/${ids.saraInvoice}`, 'otherParent')).status).toBe(404);
  });

  it('rejects a webhook with a bad signature', async () => {
    const r = await call('POST', '/payments/webhook/raast', undefined,
      JSON.stringify({ schoolId, reference: ids.saraVoucher, amountMinor: RS(11_500), externalRef: 'X' }),
      { 'content-type': 'application/json', 'x-signature': 'deadbeef' });
    expect(r.status).toBe(401);
  });

  it('applies partial then full payment; gateway retries are not double-counted', async () => {
    const p1 = await webhook('raast', { schoolId, reference: ids.saraVoucher, amountMinor: RS(5_000), externalRef: 'RAAST-1' });
    expect(p1.status).toBe(201);
    const retry = await webhook('raast', { schoolId, reference: ids.saraVoucher, amountMinor: RS(5_000), externalRef: 'RAAST-1' });
    expect(retry.status).toBe(200);
    expect(retry.body.status).toBe('duplicate');

    let inv = await call('GET', `/invoices/${ids.saraInvoice}`, 'accounts');
    expect([inv.body.status, inv.body.paid_minor]).toEqual(['partial', RS(5_000)]);

    await call('POST', '/payments/manual', 'accounts', { voucherNo: ids.saraVoucher, amountMinor: RS(6_500), method: 'cash', receiptNo: 'R-77' });
    inv = await call('GET', `/invoices/${ids.saraInvoice}`, 'accounts');
    expect([inv.body.status, inv.body.paid_minor]).toEqual(['paid', RS(11_500)]);

    const notes = await call('GET', '/me/notifications', 'parent');
    expect(notes.body.some((n: any) => n.title === 'Payment received')).toBe(true);
  });
});

describe('QR student cards: attendance', () => {
  it('issues a card; re-issuing revokes the old one', async () => {
    const first = await call('POST', `/students/${ids.ahmed}/cards`, 'admin', {});
    expect(first.status).toBe(201);
    const second = await call('POST', `/students/${ids.ahmed}/cards`, 'admin', { reason: 'lost' });
    ids.ahmedOldToken = first.body.token;
    ids.ahmedToken = second.body.token;
    ids.ahmedCard = second.body.id;

    const png = await call('GET', `/cards/${ids.ahmedCard}/qr.png`, 'admin');
    expect(png.raw.headers['content-type']).toBe('image/png');
  });

  it('gate scan records attendance, notifies parents, ignores double scans', async () => {
    const r = await call('POST', '/scan', 'gate', { cardToken: ids.ahmedToken, kind: 'gate_in', location: 'Main gate' });
    expect(r.status).toBe(200);
    expect(r.body.duplicate).toBe(false);
    expect(r.body.student.name).toBe('Ahmed Khan');
    const again = await call('POST', '/scan', 'gate', { cardToken: ids.ahmedToken, kind: 'gate_in' });
    expect(again.body.duplicate).toBe(true);

    const notes = await call('GET', '/me/notifications', 'parent');
    expect(notes.body.filter((n: any) => n.category === 'attendance')).toHaveLength(1);
    expect(notes.body[0].body).toMatch(/^Ahmed Khan entered school at \d{1,2}:\d{2} [AP]M \(Main gate\)\.$/);
  });

  it('rejects the old (replaced) card and forged cards', async () => {
    expect((await call('POST', '/scan', 'gate', { cardToken: ids.ahmedOldToken, kind: 'gate_in' })).body.error).toBe('card_revoked');
    const forged = signCardToken(randomUUID(), loadCardKeys(generateCardKeys().privatePem));
    expect((await call('POST', '/scan', 'gate', { cardToken: forged, kind: 'gate_in' })).body.error).toBe('card_invalid');
  });

  it('scanners can fetch the public key and the revocation list', async () => {
    const k = await call('GET', '/cards/public-key', 'gate');
    expect(k.body.publicKeyPem).toContain('BEGIN PUBLIC KEY');
    expect(k.body.publicKeyPem).not.toContain('PRIVATE');
    const rev = await call('GET', '/cards/revoked', 'canteen');
    expect(rev.body.revoked).toHaveLength(1);
  });
});

describe('staff scanner app', () => {
  it('roster lists active cards with name, class and allergies (staff only)', async () => {
    const r = await call('GET', '/scanner/roster', 'gate');
    expect(r.status).toBe(200);
    const ahmed = r.body.cards.find((c: any) => c.card_id === ids.ahmedCard);
    expect(ahmed.name).toBe('Ahmed Khan');
    expect(r.body.cards.some((c: any) => c.card_id === ids.ahmedOldToken.split('.')[1])).toBe(false);
    expect((await call('GET', '/scanner/roster', 'parent')).status).toBe(403);
  });

  it('offline scans upload once, keep their real time, and skip double scans', async () => {
    const at = new Date(Date.now() - 3 * 3600_000).toISOString();
    const scans = [
      { cardToken: ids.ahmedToken, kind: 'bus_board', location: 'Bus 4', clientScanId: 'scan-off-001', occurredAt: at },
      { cardToken: ids.ahmedToken, kind: 'bus_board', clientScanId: 'scan-off-002', occurredAt: new Date(Date.parse(at) + 30_000).toISOString() },
      { cardToken: 'SC1.bad.token', kind: 'bus_board', clientScanId: 'scan-off-003', occurredAt: at },
      { cardToken: ids.ahmedToken, kind: 'bus_alight', clientScanId: 'scan-off-004', occurredAt: new Date(Date.now() + 3600_000).toISOString() },
    ];
    const r = await call('POST', '/scan/sync', 'gate', { scans });
    expect(r.status).toBe(200);
    expect(r.body.results.map((x: any) => [x.ok, x.duplicate ?? x.error])).toEqual([
      [true, false], [true, true], [false, 'card_invalid'], [false, 'future_timestamp'],
    ]);
    expect(r.body.results[0].studentName).toBe('Ahmed Khan');

    // Uploading the same batch again (e.g. the reply was lost) changes nothing.
    const again = await call('POST', '/scan/sync', 'gate', { scans: scans.slice(0, 1) });
    expect(again.body.results[0].duplicate).toBe(true);

    const hist = await call('GET', `/students/${ids.ahmed}/scans`, 'parent');
    const bus = hist.body.filter((e: any) => e.kind === 'bus_board');
    expect(bus).toHaveLength(1);
    expect(new Date(bus[0].scanned_at).toISOString()).toBe(at);
  });

  it('an offline scan still counts if the card was blocked later', async () => {
    const card = (await call('POST', `/students/${ids.sara}/cards`, 'admin', {})).body;
    const at = new Date(Date.now() - 2 * 86_400_000).toISOString(); // not today, so later "today" checks are unaffected
    await call('POST', `/cards/${card.id}/revoke`, 'admin', { reason: 'lost' });
    const r = await call('POST', '/scan/sync', 'gate', { scans: [{ cardToken: card.token, kind: 'gate_in', clientScanId: 'scan-off-sara', occurredAt: at }] });
    expect(r.body.results[0].ok).toBe(true);
    expect((await call('POST', '/scan', 'gate', { cardToken: card.token, kind: 'gate_out' })).body.error).toBe('card_revoked');
  });

  it('canteen staff cannot record attendance', async () => {
    expect((await call('POST', '/scan', 'canteen', { cardToken: ids.ahmedToken, kind: 'gate_in' })).status).toBe(403);
  });
});

describe('school branding and student photos', () => {
  const PNG = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';

  it('admin sets name, motto, colour and logo; the login screen gets them', async () => {
    const r = await call('PUT', '/settings/school', 'admin', { name: 'Test School', shortName: 'TS', motto: 'Learn and lead', brandColor: '#1D4ED8', phone: '+92 300 0000000', email: '' });
    expect(r.status).toBe(200);
    expect(r.body).toMatchObject({ motto: 'Learn and lead', brandColor: '#1D4ED8', email: null, logoUrl: null });
    expect((await call('PUT', '/settings/school', 'admin', { name: 'Test School', brandColor: 'blue' })).status).toBe(400);
    expect((await call('PUT', '/settings/school', 'parent', { name: 'X School', brandColor: '#000000' })).status).toBe(403);

    expect((await call('PUT', '/settings/school/logo', 'admin', { dataBase64: Buffer.from('<svg>not allowed</svg>').toString('base64') })).body.error).toBe('image_type');
    const logo = await call('PUT', '/settings/school/logo', 'admin', { dataBase64: PNG });
    expect(logo.body.logoUrl).toMatch(/^\/schools\/.+\/logo\?v=\d+$/);

    const cfg = await call('GET', '/auth/config');
    expect(cfg.body).toMatchObject({ schoolId, schoolName: 'Test School', motto: 'Learn and lead', brandColor: '#1D4ED8' });
    const img = await call('GET', cfg.body.logoUrl);
    expect(img.raw.headers['content-type']).toBe('image/png');
  });

  it('student photo: admin uploads, own parent and staff can see it, other parents cannot', async () => {
    const up = await call('PUT', `/students/${ids.ahmed}/photo`, 'admin', { dataBase64: PNG });
    expect(up.status).toBe(200);
    const kids = await call('GET', '/me/children', 'parent');
    const url = kids.body.find((c: any) => c.id === ids.ahmed).photo_url;
    expect(url).toBe(up.body.photoUrl);
    expect((await call('GET', url, 'parent')).raw.headers['content-type']).toBe('image/png');
    expect((await call('GET', url, 'gate')).status).toBe(200);
    expect((await call('GET', url, 'otherParent')).status).toBe(404);
    expect((await call('GET', url)).status).toBe(401);
    expect((await call('PUT', `/students/${ids.ahmed}/photo`, 'parent', { dataBase64: PNG })).status).toBe(403);
  });
});

describe('wallet and canteen', () => {
  const item = async (name: string, category: string, rs: number, allergens: string[] = []) =>
    (await call('POST', '/pos/items', 'admin', { name, category, priceMinor: RS(rs), allergens })).body.id;

  it('sets up catalogue and cards', async () => {
    ids.sandwich = await item('Sandwich', 'meals', 150);
    ids.juice = await item('Juice', 'drinks', 80);
    ids.cola = await item('Cola', 'soft_drinks', 100);
    ids.cookie = await item('Peanut cookie', 'snacks', 50, ['peanuts']);
    ids.bilalToken = (await call('POST', `/students/${ids.bilal}/cards`, 'admin', {})).body.token;
    const items = await call('GET', '/pos/items', 'canteen');
    expect(items.body).toHaveLength(4);
  });

  it('top-up is credited only after the gateway confirms', async () => {
    const t = await call('POST', `/wallets/${ids.bilal}/topups`, 'parent', { amountMinor: RS(1_000) });
    expect(t.status).toBe(201);
    expect((await call('GET', `/wallets/${ids.bilal}`, 'parent')).body.balance_minor).toBe(0);

    const mismatch = await webhook('jazzcash', { schoolId, reference: t.body.reference, amountMinor: RS(999), externalRef: 'JC-0' });
    expect(mismatch.status).toBe(400);
    const ok = await webhook('jazzcash', { schoolId, reference: t.body.reference, amountMinor: RS(1_000), externalRef: 'JC-1' });
    expect(ok.body).toMatchObject({ status: 'applied', kind: 'topup' });
    expect((await call('GET', `/wallets/${ids.bilal}`, 'parent')).body.balance_minor).toBe(RS(1_000));
  });

  it('other parents cannot see or top up this wallet', async () => {
    expect((await call('GET', `/wallets/${ids.bilal}`, 'otherParent')).status).toBe(404);
    expect((await call('POST', `/wallets/${ids.bilal}/topups`, 'otherParent', { amountMinor: RS(500) })).status).toBe(404);
  });

  it('parent sets controls: daily limit Rs 300, PIN above Rs 200, no soft drinks', async () => {
    const r = await call('PUT', `/wallets/${ids.bilal}/controls`, 'parent', {
      dailyLimitMinor: RS(300), pin: '4321', pinThresholdMinor: RS(200), blockedCategories: ['soft_drinks'],
    });
    expect(r.status).toBe(200);
    expect(r.body.pin_set).toBe(true);
    expect(r.body).not.toHaveProperty('pin_hash');
  });

  const buy = (items: { itemId: string; qty: number }[], extra: object = {}) =>
    call('POST', '/pos/purchase', 'canteen', { cardToken: ids.bilalToken, items, clientTxnId: randomUUID(), ...extra });

  it('normal purchase deducts balance and notifies parent', async () => {
    const r = await buy([{ itemId: ids.sandwich, qty: 1 }]);
    expect(r.status).toBe(200);
    expect(r.body).toMatchObject({ totalMinor: RS(150), balanceAfter: RS(850), studentName: 'Bilal Khan' });
    const notes = await call('GET', '/me/notifications', 'parent');
    expect(notes.body[0].title).toBe('Purchase by Bilal Khan');
  });

  it('is idempotent on clientTxnId (POS retry after network blip)', async () => {
    const txn = randomUUID();
    const a = await buy([{ itemId: ids.juice, qty: 1 }], { clientTxnId: txn });
    const b = await buy([{ itemId: ids.juice, qty: 1 }], { clientTxnId: txn });
    expect(b.body.duplicate).toBe(true);
    expect(b.body.transactionId).toBe(a.body.transactionId);
    expect((await call('GET', `/wallets/${ids.bilal}`, 'parent')).body.balance_minor).toBe(RS(770));
  });

  it('refuses blocked categories and allergens', async () => {
    expect((await buy([{ itemId: ids.cola, qty: 1 }])).body.error).toBe('item_blocked');
    const allergy = await buy([{ itemId: ids.cookie, qty: 1 }]);
    expect(allergy.status).toBe(422);
    expect(allergy.body).toMatchObject({ error: 'allergy', details: ['Peanut cookie'] });
  });

  it('requires the PIN above the threshold', async () => {
    // Raise the daily limit so only the PIN rule is being tested here.
    const needPin = await call('PUT', `/wallets/${ids.bilal}/controls`, 'parent', { dailyLimitMinor: RS(1_000) });
    expect(needPin.status).toBe(200);
    expect((await buy([{ itemId: ids.sandwich, qty: 2 }])).body.error).toBe('pin_required');
    expect((await buy([{ itemId: ids.sandwich, qty: 2 }], { pin: '0000' })).body.error).toBe('pin_incorrect');
    const ok = await buy([{ itemId: ids.sandwich, qty: 2 }], { pin: '4321' });
    expect(ok.body.balanceAfter).toBe(RS(470));
  });

  it('enforces the daily limit', async () => {
    await call('PUT', `/wallets/${ids.bilal}/controls`, 'parent', { dailyLimitMinor: RS(500) });
    // spent today: 150 + 80 + 300 = 530 already
    const r = await buy([{ itemId: ids.juice, qty: 1 }]);
    expect(r.body.error).toBe('daily_limit');
    expect(r.body.details).toEqual({ limitMinor: RS(500), spentMinor: RS(530) });
  });

  it('enforces balance', async () => {
    await call('PUT', `/wallets/${ids.bilal}/controls`, 'parent', { dailyLimitMinor: null });
    const r = await buy([{ itemId: ids.juice, qty: 6 }], { pin: '4321' });
    expect(r.body.error).toBe('insufficient_balance');
  });

  it('parent can block a lost card instantly', async () => {
    const children = await call('GET', '/me/children', 'parent');
    const bilal = children.body.find((c: any) => c.id === ids.bilal);
    const r = await call('POST', `/cards/${bilal.active_card_id}/revoke`, 'parent', { reason: 'lost on bus' });
    expect(r.body.status).toBe('revoked');
    expect((await buy([{ itemId: ids.juice, qty: 1 }])).body.error).toBe('card_revoked');
    expect((await call('POST', `/cards/${bilal.active_card_id}/revoke`, 'otherParent', { reason: 'not mine' })).status).toBe(404);
  });

  it('offline sync records purchases that already happened and flags problems', async () => {
    const r = await call('POST', '/pos/sync', 'canteen', {
      purchases: [
        { cardToken: ids.bilalToken, items: [{ itemId: ids.juice, qty: 1 }], clientTxnId: randomUUID(), occurredAt: new Date().toISOString() },
        { cardToken: 'SC1.garbage', items: [{ itemId: ids.juice, qty: 1 }], clientTxnId: randomUUID(), occurredAt: new Date().toISOString() },
      ],
    });
    expect(r.body.results[0]).toMatchObject({ ok: true, flags: ['revoked_card'] });
    expect(r.body.results[1]).toMatchObject({ ok: false, error: 'card_invalid' });
    const w = await call('GET', `/wallets/${ids.bilal}`, 'parent');
    expect(w.body.balance_minor).toBe(RS(390));
    expect(w.body.transactions[0]).toMatchObject({ offline: true, flagged: 'revoked_card' });
  });
});

describe('portal endpoints', () => {
  it('login config pre-fills the only school', async () => {
    const r = await call('GET', '/auth/config');
    expect(r.body).toMatchObject({ schoolId, schoolName: 'Test School', brandColor: '#1D4ED8' });
  });

  it('family list searches by guardian, CNIC and child name', async () => {
    const all = await call('GET', '/families', 'accounts');
    expect(all.body.map((f: any) => [f.family_code, f.active_children])).toEqual([['FAM-001', 3], ['FAM-002', 1]]);
    expect((await call('GET', '/families?q=Bilal', 'accounts')).body.map((f: any) => f.family_code)).toEqual(['FAM-001']);
    expect((await call('GET', '/families?q=7654321', 'accounts')).body.map((f: any) => f.family_code)).toEqual(['FAM-002']);
    expect((await call('GET', '/families', 'parent')).status).toBe(403);
  });

  it('student list and detail include card and wallet info', async () => {
    const list = await call('GET', `/students?classId=${ids.g2}`, 'admin');
    expect(list.body.map((s: any) => s.first_name).sort()).toEqual(['Bilal', 'Zara']);
    const ahmed = await call('GET', `/students/${ids.ahmed}`, 'admin');
    expect(ahmed.body).toMatchObject({ first_name: 'Ahmed', class_name: 'Grade 9', school_name: 'Test School', active_card_id: ids.ahmedCard });
    expect((await call('GET', `/students/${ids.ahmed}`, 'parent')).status).toBe(403);
  });

  it('fee structures are listed for the fee grid', async () => {
    const r = await call('GET', '/fee-structures', 'accounts');
    expect(r.body).toHaveLength(4);
  });

  it('dashboard summary adds up', async () => {
    const r = await call('GET', '/dashboard/summary', 'accounts');
    expect(r.body).toMatchObject({ active_students: 4, families: 2, present_today: 1, overdue_invoices: 0 });
    // Jan 2027 vouchers: 10,000 + 11,500 (paid) + 8,500 + Zara 10,000
    expect(r.body.outstanding_minor).toBe(RS(28_500));
    expect(r.body.canteen_sales_today_minor).toBe(RS(150 + 80 + 300 + 80)); // the retried purchase counts once
    expect(r.body.flagged_purchases_week).toBe(1);
  });

  it('serves 404 JSON for unknown API routes', async () => {
    const r = await call('GET', '/nope', 'admin');
    expect(r.status).toBe(404);
  });
});

describe('parent app', () => {
  it('children show wallet and today\'s gate status', async () => {
    const r = await call('GET', '/me/children', 'parent');
    const ahmed = r.body.find((c: any) => c.id === ids.ahmed);
    expect(ahmed).toMatchObject({ class_name: 'Grade 9', last_scan_kind: 'gate_in' });
    expect(r.body.find((c: any) => c.id === ids.sara).last_scan_kind).toBeNull();
  });

  it('invoice summary has outstanding total and next due date', async () => {
    const r = await call('GET', '/me/invoices', 'parent');
    expect(r.body.outstandingMinor).toBe(RS(18_500));
    expect(r.body.nextDueDate).toBe('2027-01-10');
  });

  it('pay all: one reference covers every unpaid voucher', async () => {
    const b = await call('POST', '/me/payments', 'parent', {});
    expect(b.status).toBe(201);
    expect(b.body).toMatchObject({ amountMinor: RS(18_500), demoPayments: true });
    expect(b.body.invoices).toHaveLength(2);
    expect(b.body.reference).toMatch(/^BAT-[0-9A-F]{12}$/);

    expect((await webhook('raast', { schoolId, reference: b.body.reference, amountMinor: RS(100), externalRef: 'B-0' })).status).toBe(400);
    const ok = await webhook('raast', { schoolId, reference: b.body.reference, amountMinor: RS(18_500), externalRef: 'B-1' });
    expect(ok.body).toMatchObject({ status: 'applied', kind: 'batch', unallocatedMinor: 0 });
    expect((await webhook('raast', { schoolId, reference: b.body.reference, amountMinor: RS(18_500), externalRef: 'B-1' })).body.status).toBe('duplicate');

    const after = await call('GET', '/me/invoices', 'parent');
    expect(after.body.outstandingMinor).toBe(0);
    expect((await call('GET', `/me/payments/${b.body.reference}`, 'parent')).body.status).toBe('completed');
    expect((await call('POST', '/me/payments', 'parent', {})).body.error).toBe('nothing_due');
  });

  it('surplus is recorded when a voucher was paid at the office in the meantime', async () => {
    await call('POST', '/billing/generate', 'accounts', { period: '2027-02-01', dueDate: '2027-02-10' });
    const b = await call('POST', '/me/payments', 'parent', {});
    const ahmedFeb = (await call('GET', '/me/invoices?status=unpaid', 'parent')).body.invoices.find((i: any) => i.student_id === ids.ahmed);
    await call('POST', '/payments/manual', 'accounts', { voucherNo: ahmedFeb.voucher_no, amountMinor: ahmedFeb.total_minor, method: 'cash', receiptNo: 'R-FEB' });
    const sim = await call('POST', '/dev/simulate-payment', 'parent', { reference: b.body.reference });
    expect(sim.body.unallocatedMinor).toBe(ahmedFeb.total_minor);
    expect((await call('GET', '/me/invoices', 'parent')).body.outstandingMinor).toBe(0);
  });

  it('a parent cannot pay or simulate another family\'s vouchers', async () => {
    const other = await call('POST', '/me/payments', 'otherParent', {});
    expect(other.status).toBe(201);
    expect((await call('POST', '/dev/simulate-payment', 'parent', { reference: other.body.reference })).status).toBe(404);
    expect((await call('GET', `/me/payments/${other.body.reference}`, 'parent')).status).toBe(404);
    expect((await call('POST', '/me/payments', 'parent', { invoiceIds: [other.body.invoices[0].id] })).body.error).toBe('invalid_invoices');
  });

  it('wallet top-up through demo payment', async () => {
    const t = await call('POST', `/wallets/${ids.sara}/topups`, 'parent', { amountMinor: RS(500) });
    await call('POST', '/dev/simulate-payment', 'parent', { reference: t.body.reference });
    expect((await call('GET', `/wallets/${ids.sara}`, 'parent')).body.balance_minor).toBe(RS(500));
  });

  it('lists canteen items for blocking', async () => {
    const r = await call('GET', '/me/canteen-items', 'parent');
    expect(r.body.map((i: any) => i.category)).toContain('soft_drinks');
  });

  it('registers and removes a phone for push notifications', async () => {
    const token = 'fcm-token-' + 'x'.repeat(40);
    expect((await call('POST', '/me/devices', 'parent', { token, platform: 'android' })).status).toBe(204);
    expect((await call('POST', '/me/devices', 'parent', { token, platform: 'android' })).status).toBe(204);
    expect((await db.query('SELECT count(*)::int AS n FROM device_tokens WHERE token = $1', [token])).rows[0].n).toBe(1);
    expect((await call('DELETE', `/me/devices/${token}`, 'parent')).status).toBe(204);
    expect((await db.query('SELECT count(*)::int AS n FROM device_tokens')).rows[0].n).toBe(0);
  });

  it('marks all notifications read', async () => {
    await call('POST', '/me/notifications/read', 'parent', { all: true });
    const n = await call('GET', '/me/notifications', 'parent');
    expect(n.body.every((x: any) => x.read_at)).toBe(true);
  });

  it('changes password', async () => {
    expect((await call('POST', '/me/password', 'parent', { currentPassword: 'wrong', newPassword: 'NewPassword1' })).body.error).toBe('wrong_password');
    expect((await call('POST', '/me/password', 'parent', { currentPassword: PW, newPassword: 'NewPassword1' })).status).toBe(204);
    const login = await call('POST', '/auth/login', undefined, { schoolId, email: 'parent@t.school', password: 'NewPassword1' });
    expect(login.status).toBe(200);
  });
});

describe('academics: classes, register, homework, notices, calendar', () => {
  const today = () => db.query<{ d: string }>(`SELECT ((now() AT TIME ZONE 'Asia/Karachi')::date)::text AS d`).then((r) => r.rows[0].d);

  it('assigns a teacher to classes', async () => {
    const u = await call('POST', '/users', 'admin', { email: 'teacher@t.school', fullName: 'Ayesha Malik', role: 'teacher', password: PW });
    expect(u.status).toBe(201);
    ids.teacher = u.body.id;
    tokens.teacher = (await call('POST', '/auth/login', undefined, { schoolId, email: 'teacher@t.school', password: PW })).body.token;

    expect((await call('GET', '/users?role=teacher', 'admin')).body.map((x: any) => x.id)).toEqual([ids.teacher]);
    // Gate staff cannot be made teachers.
    expect((await call('PUT', `/classes/${ids.g9}/teachers`, 'admin', { teachers: [{ userId: ids.gate }] })).body.error).toBe('not_teacher');
    expect((await call('PUT', `/classes/${ids.g9}/teachers`, 'admin', { teachers: [{ userId: ids.teacher, isClassTeacher: true }] })).status).toBe(200);
    expect((await call('PUT', `/classes/${ids.g9}/teachers`, 'teacher', { teachers: [] })).status).toBe(403);

    const mine = await call('GET', '/teacher/classes', 'teacher');
    expect(mine.body.classes).toHaveLength(1);
    expect(mine.body.classes[0]).toMatchObject({ name: 'Grade 9', is_class_teacher: true, student_count: 1, marked_today: 0 });
    expect((await call('GET', '/teacher/classes', 'admin')).body.classes).toHaveLength(3);
    expect((await call('GET', '/teacher/classes', 'parent')).status).toBe(403);
  });

  it('pre-fills the register from gate scans and only lets the class teacher use it', async () => {
    const reg = await call('GET', `/classes/${ids.g9}/attendance`, 'teacher');
    expect(reg.status).toBe(200);
    expect(reg.body.taken).toBe(false);
    expect(reg.body.students[0]).toMatchObject({ id: ids.ahmed, status: null, suggested: 'present' });
    expect(reg.body.students[0].arrived_at).toBeTruthy();
    expect((await call('GET', `/classes/${ids.g6}/attendance`, 'teacher')).status).toBe(403);
  });

  it('saves the register and tells parents once about an absence', async () => {
    const date = await today();
    const before = (await db.query('SELECT count(*)::int AS n FROM notifications WHERE user_id = $1', [ids.parent])).rows[0].n;
    const save = (status: string, who = 'teacher', d = date) =>
      call('PUT', `/classes/${ids.g9}/attendance`, who, { date: d, records: [{ studentId: ids.ahmed, status }] });

    expect((await save('absent')).body).toMatchObject({ saved: 1, parentsNotified: 1 });
    expect((await save('absent')).body.parentsNotified).toBe(0); // saved again: no second alert
    const n = await call('GET', '/me/notifications', 'parent');
    expect(n.body[0]).toMatchObject({ category: 'attendance', title: 'Ahmed was marked absent' });
    expect(n.body[0].body).toContain('today');
    // The same alert in Urdu, for a parent whose app shows Urdu.
    const ur = await call('GET', '/me/notifications', 'parent', undefined, { 'accept-language': 'ur' });
    expect(ur.body[0]).toMatchObject({ title: 'Ahmed آج غیر حاضر' });
    expect(ur.body[0].body).toBe('کلاس رجسٹر میں Ahmed کو آج غیر حاضر درج کیا گیا ہے۔');
    expect((await db.query('SELECT count(*)::int AS n FROM notifications WHERE user_id = $1', [ids.parent])).rows[0].n).toBe(before + 1);

    expect((await save('present')).body.parentsNotified).toBe(0);
    expect((await call('GET', `/classes/${ids.g9}/attendance`, 'teacher')).body.taken).toBe(true);

    // Not a future day, and not a child from another class.
    expect((await save('present', 'teacher', '2999-01-01')).body.error).toBe('future_date');
    const wrong = await call('PUT', `/classes/${ids.g9}/attendance`, 'teacher', { date, records: [{ studentId: ids.sara, status: 'present' }] });
    expect(wrong.body.error).toBe('not_in_class');
  });

  it("shows a child's month with a summary, only to their family and staff", async () => {
    const date = await today();
    // Two earlier days: one late, one absent.
    for (const [d, status] of [[-1, 'late'], [-2, 'absent']] as const) {
      const day = (await db.query<{ d: string }>(`SELECT ($1::date + $2::int)::text AS d`, [date, d])).rows[0].d;
      await call('PUT', `/classes/${ids.g9}/attendance`, 'admin', { date: day, records: [{ studentId: ids.ahmed, status }] });
    }
    const all = await db.query<{ n: number }>('SELECT count(*)::int AS n FROM attendance_records WHERE student_id = $1', [ids.ahmed]);
    expect(all.rows[0].n).toBe(3);

    const r = await call('GET', `/students/${ids.ahmed}/attendance`, 'parent');
    expect(r.status).toBe(200);
    expect(r.body.month).toBe(date.slice(0, 7));
    expect(r.body.days.find((d: any) => d.date === date).status).toBe('present');
    expect(r.body.yearSummary).toMatchObject({ present: 1, late: 1, absent: 1, days: 3, percent: 66.7 });
    expect((await call('GET', `/students/${ids.ahmed}/attendance`, 'otherParent')).status).toBe(404);
    expect((await call('GET', `/students/${ids.ahmed}/attendance`, 'gate')).status).toBe(403);
  });

  it('posts homework, alerts the class families and shows it to parents', async () => {
    const date = await today();
    const due = (await db.query<{ d: string }>(`SELECT ($1::date + 3)::text AS d`, [date])).rows[0].d;
    expect((await call('POST', `/classes/${ids.g9}/homework`, 'teacher', { subject: 'Maths', title: 'Old', dueOn: '2000-01-01' })).body.error).toBe('due_in_past');
    expect((await call('POST', `/classes/${ids.g6}/homework`, 'teacher', { subject: 'Maths', title: 'X', dueOn: due })).status).toBe(403);

    const h = await call('POST', `/classes/${ids.g9}/homework`, 'teacher', { subject: 'Maths', title: 'Exercise 4.2, questions 1-10', details: 'Show working.', dueOn: due });
    expect(h.status).toBe(201);
    ids.homework = h.body.id;

    const mine = await call('GET', '/me/homework', 'parent');
    expect(mine.body).toHaveLength(1);
    expect(mine.body[0]).toMatchObject({ subject: 'Maths', class_name: 'Grade 9', due_on: due, teacher_name: 'Ayesha Malik', student_ids: [ids.ahmed] });
    expect((await call('GET', '/me/homework', 'otherParent')).body).toHaveLength(0);
    const n = await call('GET', '/me/notifications', 'parent');
    expect(n.body[0]).toMatchObject({ category: 'homework', title: 'New Maths homework' });

    expect((await call('GET', `/classes/${ids.g9}/homework`, 'teacher')).body[0].mine).toBe(true);
    expect((await call('DELETE', `/homework/${ids.homework}`, 'teacher')).status).toBe(204);
    expect((await call('GET', '/me/homework', 'parent')).body).toHaveLength(0);
  });

  it('notice board: school-wide and per class, pinned first', async () => {
    expect((await call('POST', '/notices', 'teacher', { title: 'All school', body: 'x' })).status).toBe(403);
    expect((await call('POST', '/notices', 'admin', { title: 'Winter uniform', body: 'From Monday, winter uniform for everyone.', pinned: true })).status).toBe(201);
    expect((await call('POST', '/notices', 'teacher', { title: 'Grade 9 trip', body: 'Museum visit on Friday.', classId: ids.g9 })).status).toBe(201);

    const mine = await call('GET', '/me/notices', 'parent');
    expect(mine.body.map((x: any) => x.title)).toEqual(['Winter uniform', 'Grade 9 trip']);
    // Zara's family is in Grade 2: they see the school notice only.
    expect((await call('GET', '/me/notices', 'otherParent')).body.map((x: any) => x.title)).toEqual(['Winter uniform']);
    const zaraAlerts = await call('GET', '/me/notifications', 'otherParent');
    expect(zaraAlerts.body.filter((x: any) => x.category === 'notice')).toHaveLength(1);
  });

  it('school calendar with holidays shown on the register', async () => {
    const date = await today();
    expect((await call('POST', '/calendar', 'teacher', { title: 'X', kind: 'event', startsOn: date })).status).toBe(403);
    expect((await call('POST', '/calendar', 'admin', { title: 'Bad', kind: 'event', startsOn: date, endsOn: '2000-01-01' })).body.error).toBe('bad_range');
    const e = await call('POST', '/calendar', 'admin', { title: 'Founders Day', kind: 'holiday', startsOn: date });
    expect(e.status).toBe(201);
    await call('POST', '/calendar', 'admin', { title: 'Mid-term exams', kind: 'exam', startsOn: '2999-03-01', endsOn: '2999-03-10' });

    const cal = await call('GET', '/calendar', 'parent');
    expect(cal.body.map((x: any) => x.title)).toEqual(['Founders Day', 'Mid-term exams']);
    expect((await call('GET', `/classes/${ids.g9}/attendance`, 'teacher')).body.holiday).toBe('Founders Day');
    expect((await call('GET', `/students/${ids.ahmed}/attendance`, 'parent')).body.holidays[0].title).toBe('Founders Day');
    expect((await call('DELETE', `/calendar/${e.body.id}`, 'admin')).status).toBe(204);
  });
});

describe('results: exams, marks, report cards, syllabus', () => {
  it('admin creates an exam; teachers add papers only for their classes', async () => {
    const o = await call('POST', '/students', 'admin', {
      familyId: ids.otherFamily, classId: ids.g9, admissionNo: 'B-2', firstName: 'Omar', lastName: 'Ali', dateOfBirth: '2012-05-05',
    });
    ids.omar = o.body.id;

    expect((await call('POST', '/exams', 'teacher', { name: 'X', startsOn: '2026-10-01', endsOn: '2026-10-08' })).status).toBe(403);
    expect((await call('POST', '/exams', 'admin', { name: 'Bad', startsOn: '2026-10-08', endsOn: '2026-10-01' })).body.error).toBe('bad_range');
    const e = await call('POST', '/exams', 'admin', { name: 'First term', startsOn: '2026-10-01', endsOn: '2026-10-08' });
    expect(e.status).toBe(201);
    ids.exam = e.body.id;

    const paper = (subject: string, maxMarks: number, extra = {}) =>
      call('POST', `/classes/${ids.g9}/exams/${ids.exam}/papers`, 'teacher', { subject, maxMarks, ...extra });
    const eng = await paper('English', 100);
    expect(eng.status).toBe(201);
    ids.eng = eng.body.id;
    ids.math = (await paper('Mathematics', 75, { passMarks: 30 })).body.id;
    expect((await paper('english', 50)).body.error).toBe('duplicate_subject');
    expect((await paper('Urdu', 50, { passMarks: 60 })).body.error).toBe('bad_pass_marks');
    expect((await call('POST', `/classes/${ids.g6}/exams/${ids.exam}/papers`, 'teacher', { subject: 'English', maxMarks: 100 })).status).toBe(403);
  });

  it('enters marks with checks', async () => {
    const sheet = await call('GET', `/papers/${ids.eng}/marks`, 'teacher');
    expect(sheet.body.paper).toMatchObject({ subject: 'English', maxMarks: 100 });
    expect(sheet.body.students.map((s: any) => s.name)).toEqual(['Ahmed Khan', 'Omar Ali']);

    expect((await call('PUT', `/papers/${ids.eng}/marks`, 'teacher', { marks: [{ studentId: ids.ahmed, obtained: 101 }] })).body.error).toBe('over_max');
    expect((await call('PUT', `/papers/${ids.eng}/marks`, 'teacher', { marks: [{ studentId: ids.zara, obtained: 50 }] })).body.error).toBe('not_in_class');

    expect((await call('PUT', `/papers/${ids.eng}/marks`, 'teacher', {
      marks: [{ studentId: ids.ahmed, obtained: 86.5, remark: 'Lovely essay' }, { studentId: ids.omar, obtained: 70 }],
    })).body.saved).toBe(2);
    await call('PUT', `/papers/${ids.math}/marks`, 'teacher', { marks: [{ studentId: ids.ahmed, obtained: 66 }, { studentId: ids.omar, obtained: null, absent: true }] });
    // Clearing a mark (no marks, not absent) removes it; then put it back.
    await call('PUT', `/papers/${ids.math}/marks`, 'teacher', { marks: [{ studentId: ids.ahmed, obtained: null }] });
    expect((await call('GET', `/papers/${ids.math}/marks`, 'teacher')).body.students[0].obtained).toBeNull();
    await call('PUT', `/papers/${ids.math}/marks`, 'teacher', { marks: [{ studentId: ids.ahmed, obtained: 66 }] });

    const cls = await call('GET', `/classes/${ids.g9}/exams/${ids.exam}`, 'teacher');
    expect(cls.body.papers.map((p: any) => [p.subject, p.entered])).toEqual([['English', 2], ['Mathematics', 2]]);
    expect(cls.body.students[0]).toMatchObject({ name: 'Ahmed Khan', obtained: 152.5, maxMarks: 175, percent: 87.1, grade: 'A1', position: 1 });
    expect(cls.body.students[1]).toMatchObject({ name: 'Omar Ali', position: 2, passed: false });

    expect((await call('PUT', `/exams/${ids.exam}/remarks/${ids.ahmed}`, 'teacher', { remark: 'A hard-working and polite student.' })).status).toBe(200);
  });

  it('parents see report cards only after publishing; marks are then locked', async () => {
    expect((await call('GET', `/students/${ids.ahmed}/report-cards`, 'parent')).body).toEqual([]);
    expect((await call('GET', `/students/${ids.ahmed}/report-cards/${ids.exam}`, 'parent')).status).toBe(404);
    // Staff can preview.
    expect((await call('GET', `/students/${ids.ahmed}/report-cards`, 'admin')).body[0]).toMatchObject({ name: 'First term', published: false });

    const progress = await call('GET', `/exams/${ids.exam}/progress`, 'admin');
    expect(progress.body.classes.find((c: any) => c.name === 'Grade 9')).toMatchObject({ papers: 2, marks_entered: 4, marks_expected: 4, complete: true, remarks: 1 });

    const pub = await call('POST', `/exams/${ids.exam}/publish`, 'admin');
    expect(pub.status).toBe(200);
    expect(pub.body.parentsNotified).toBeGreaterThanOrEqual(2); // Ahmed's and Omar's families
    expect((await call('POST', `/exams/${ids.exam}/publish`, 'admin')).body.error).toBe('already_published');
    const alerts = await call('GET', '/me/notifications', 'parent');
    expect(alerts.body[0]).toMatchObject({ category: 'results', title: 'First term results for Ahmed' });

    expect((await call('PUT', `/papers/${ids.eng}/marks`, 'teacher', { marks: [{ studentId: ids.ahmed, obtained: 99 }] })).body.error).toBe('exam_published');

    const list = await call('GET', `/students/${ids.ahmed}/report-cards`, 'parent');
    expect(list.body).toEqual([expect.objectContaining({ name: 'First term', percent: 87.1, grade: 'A1', position: 1, classSize: 2 })]);
    // Omar missed maths, so his result is complete (absent = 0) and he ranks second.
    const card = await call('GET', `/students/${ids.ahmed}/report-cards/${ids.exam}`, 'parent');
    expect(card.body).toMatchObject({
      student: { name: 'Ahmed Khan', className: 'Grade 9' },
      total: { obtained: 152.5, maxMarks: 175, grade: 'A1', passed: true },
      positionText: '1st',
      classTeacher: 'Ayesha Malik',
      remark: { text: 'A hard-working and polite student.', by: 'Ayesha Malik' },
    });
    expect(card.body.subjects[0]).toMatchObject({ subject: 'English', obtained: 86.5, grade: 'A1', remark: 'Lovely essay', highest: 86.5, classAverage: 78.3 });
    expect(card.body.gradingScale[0]).toMatchObject({ grade: 'A1', min: 80 });
    expect((await call('GET', `/students/${ids.ahmed}/report-cards/${ids.exam}`, 'otherParent')).status).toBe(404);

    // To correct a mark the office unpublishes first.
    expect((await call('POST', `/exams/${ids.exam}/unpublish`, 'admin')).status).toBe(200);
    expect((await call('PUT', `/papers/${ids.eng}/marks`, 'teacher', { marks: [{ studentId: ids.ahmed, obtained: 88 }] })).status).toBe(200);
    expect((await call('POST', `/exams/${ids.exam}/publish`, 'admin')).status).toBe(200);
  });

  it('syllabus: teachers tick topics off and parents see progress', async () => {
    const add = (subject: string, title: string) => call('POST', `/classes/${ids.g9}/syllabus`, 'teacher', { subject, title, term: 'Mid-term' });
    const t1 = (await add('Physics', 'Measurements')).body.id;
    await add('Physics', 'Kinematics');
    await add('Physics', 'Dynamics');
    await add('Chemistry', 'Atoms');
    expect((await call('POST', `/classes/${ids.g6}/syllabus`, 'teacher', { subject: 'X', title: 'Y' })).status).toBe(403);

    const done = await call('PATCH', `/syllabus/${t1}`, 'teacher', { done: true });
    expect(done.body.doneOn).toMatch(/^\d{4}-\d{2}-\d{2}$/);

    const s = await call('GET', `/students/${ids.ahmed}/syllabus`, 'parent');
    expect(s.body).toMatchObject({ total: 4, done: 1, percent: 25 });
    expect(s.body.subjects.map((x: any) => [x.subject, x.done, x.total, x.percent, x.next])).toEqual([
      ['Chemistry', 0, 1, 0, 'Atoms'],
      ['Physics', 1, 3, 33, 'Kinematics'],
    ]);
    expect((await call('GET', `/students/${ids.ahmed}/syllabus`, 'otherParent')).status).toBe(404);
    expect((await call('PATCH', `/syllabus/${t1}`, 'teacher', { done: false })).body.doneOn).toBeNull();
  });
});

describe('office setup: grading scale, classes & teachers, pinned notices', () => {
  it("uses the school's own grading scale on report cards", async () => {
    const g = await call('GET', '/settings/grading', 'teacher');
    expect(g.body).toMatchObject({ custom: false, passPercent: 33 });
    expect(g.body.scale[0]).toMatchObject({ grade: 'A1', min: 80 });

    expect((await call('PUT', '/settings/grading', 'teacher', { scale: null, passPercent: 40 })).status).toBe(403);
    const bad = await call('PUT', '/settings/grading', 'admin', { scale: [{ grade: 'A', min: 50, label: 'Good' }, { grade: 'B', min: 10, label: 'Low' }], passPercent: 40 });
    expect(bad.body).toMatchObject({ error: 'bad_scale', message: 'One grade must start at 0% so every score gets a grade' });

    const scale = [
      { grade: 'U', min: 0, label: 'Ungraded' },
      { grade: 'A*', min: 90, label: 'Exceptional' },
      { grade: 'A', min: 80, label: 'Excellent' },
      { grade: 'B', min: 60, label: 'Good' },
    ];
    const put = await call('PUT', '/settings/grading', 'admin', { scale, passPercent: 50 });
    expect(put.status).toBe(200);
    expect(put.body.scale.map((b: any) => b.grade)).toEqual(['A*', 'A', 'B', 'U']); // stored best first

    // Ahmed: English 88/100, Maths 66/75 -> 154/175 = 88%.
    const card = await call('GET', `/students/${ids.ahmed}/report-cards/${ids.exam}`, 'parent');
    expect(card.body.total).toMatchObject({ percent: 88, grade: 'A', gradeLabel: 'Excellent' });
    expect(card.body.passPercent).toBe(50);
    expect(card.body.gradingScale).toHaveLength(4);

    expect((await call('PUT', '/settings/grading', 'admin', { scale: null, passPercent: 33 })).body).toMatchObject({ custom: false });
    expect((await call('GET', `/students/${ids.ahmed}/report-cards/${ids.exam}`, 'parent')).body.total.grade).toBe('A1');
  });

  it('lists classes with their teachers for the office', async () => {
    const r = await call('GET', '/class-teachers', 'admin');
    expect(r.status).toBe(200);
    const g9 = r.body.find((c: any) => c.name === 'Grade 9');
    expect(g9).toMatchObject({ students: 2, teachers: [{ name: 'Ayesha Malik', isClassTeacher: true }] });
    expect(r.body.find((c: any) => c.name === 'Grade 2').teachers).toEqual([]);
    expect((await call('GET', '/class-teachers', 'teacher')).status).toBe(403);
  });

  it('pins and unpins notices', async () => {
    const list = await call('GET', '/notices', 'admin');
    const trip = list.body.find((n: any) => n.title === 'Grade 9 trip');
    expect((await call('PATCH', `/notices/${trip.id}`, 'teacher', { pinned: true })).status).toBe(403);
    expect((await call('PATCH', `/notices/${trip.id}`, 'admin', { pinned: true })).body.pinned).toBe(true);
    expect((await call('GET', '/me/notices', 'parent')).body.map((n: any) => n.title)).toEqual(['Grade 9 trip', 'Winter uniform']);
  });
});

describe('parent–teacher messages', () => {
  it('shows each parent the teachers of their children, and each teacher their families', async () => {
    const p = await call('GET', '/messages/contacts', 'parent');
    expect(p.status).toBe(200);
    const ahmed = p.body.children.find((c: any) => c.studentId === ids.ahmed);
    expect(ahmed.teachers).toEqual([{ id: ids.teacher, name: 'Ayesha Malik', isClassTeacher: true, conversationId: null }]);
    expect(p.body.children.find((c: any) => c.studentId === ids.bilal).teachers).toEqual([]);

    const t = await call('GET', '/messages/contacts', 'teacher');
    expect(t.body.classes.map((c: any) => c.className)).toEqual(['Grade 9']);
    expect(t.body.classes[0].students.map((s: any) => s.id)).toContain(ids.ahmed);
    expect((await call('GET', '/messages/contacts', 'admin')).status).toBe(403);
  });

  it('only opens conversations between a child\'s family and that child\'s teachers', async () => {
    // The other family's child is not in this teacher's class; Bilal's class has no teacher.
    expect((await call('POST', '/conversations', 'otherParent', { studentId: ids.zara, teacherId: ids.teacher })).status).toBe(403);
    expect((await call('POST', '/conversations', 'otherParent', { studentId: ids.ahmed, teacherId: ids.teacher })).status).toBe(404);
    expect((await call('POST', '/conversations', 'teacher', { studentId: ids.bilal })).status).toBe(403);
    expect((await call('POST', '/conversations', 'parent', { studentId: ids.ahmed, teacherId: ids.gate })).status).toBe(404);

    const a = await call('POST', '/conversations', 'parent', { studentId: ids.ahmed, teacherId: ids.teacher });
    expect(a.status).toBe(200);
    const b = await call('POST', '/conversations', 'teacher', { studentId: ids.ahmed });
    expect(b.body.id).toBe(a.body.id); // the same conversation from both sides
    ids.conv = a.body.id;
    // Empty conversations are not listed.
    expect((await call('GET', '/conversations', 'parent')).body).toEqual([]);
  });

  it('sends messages, notifies the other side and tracks unread and seen', async () => {
    const empty = await call('POST', `/conversations/${ids.conv}/messages`, 'parent', { body: '   ' });
    expect(empty.status).toBe(400);
    expect((await call('POST', `/conversations/${ids.conv}/messages`, 'parent', { body: 'x'.repeat(2001) })).status).toBe(400);

    const sent = await call('POST', `/conversations/${ids.conv}/messages`, 'parent', { body: '  Ahmed was ill on Tuesday. Can he do the practical later?  ' });
    expect(sent.status).toBe(201);
    expect(sent.body).toMatchObject({ body: 'Ahmed was ill on Tuesday. Can he do the practical later?', mine: true, fromTeacher: false });

    // The teacher gets an alert and an unread count; the parent does not count their own message.
    const alert = await db.query(`SELECT title, body, data FROM notifications WHERE user_id = $1 AND category = 'message'`, [ids.teacher]);
    expect(alert.rows).toHaveLength(1);
    expect(alert.rows[0]).toMatchObject({ title: 'Message about Ahmed', body: 'parent: Ahmed was ill on Tuesday. Can he do the practical later?' });
    expect((await call('GET', '/messages/unread', 'teacher')).body.count).toBe(1);
    expect((await call('GET', '/messages/unread', 'parent')).body.count).toBe(0);

    const tl = await call('GET', '/conversations', 'teacher');
    expect(tl.body).toHaveLength(1);
    expect(tl.body[0]).toMatchObject({ unread: 1, student: { name: 'Ahmed Khan', className: 'Grade 9' }, guardianName: 'Imran Khan', last: { mine: false, fromTeacher: false } });

    // Not seen yet; opening the thread marks it read for the teacher, and the parent then sees "seen".
    expect((await call('GET', `/conversations/${ids.conv}`, 'parent')).body.seenAt).toBeNull();
    const thread = await call('GET', `/conversations/${ids.conv}`, 'teacher');
    expect(thread.body).toMatchObject({ canReply: true, student: { firstName: 'Ahmed' }, guardians: [{ name: 'parent' }] });
    expect(thread.body.messages).toHaveLength(1);
    expect(thread.body.messages[0]).toMatchObject({ mine: false, fromTeacher: false, senderName: 'parent' });
    expect((await call('GET', '/messages/unread', 'teacher')).body.count).toBe(0);
    expect((await db.query(`SELECT read_at FROM notifications WHERE user_id = $1 AND category = 'message'`, [ids.teacher])).rows[0].read_at).toBeTruthy();
    expect((await call('GET', `/conversations/${ids.conv}`, 'parent')).body.seenAt).toBeTruthy();

    await call('POST', `/conversations/${ids.conv}/messages`, 'teacher', { body: 'Yes, on Thursday in the 5th period.' });
    expect((await call('GET', '/messages/unread', 'parent')).body.count).toBe(1);
    const pl = await call('GET', '/conversations', 'parent');
    expect(pl.body[0]).toMatchObject({ unread: 1, messageCount: 2, teacher: { name: 'Ayesha Malik', isClassTeacher: true }, last: { fromTeacher: true } });
  });

  it('keeps others out and lets the office read without replying', async () => {
    expect((await call('GET', `/conversations/${ids.conv}`, 'otherParent')).status).toBe(404);
    expect((await call('POST', `/conversations/${ids.conv}/messages`, 'otherParent', { body: 'hi' })).status).toBe(404);
    expect((await call('GET', '/conversations', 'otherParent')).body).toEqual([]);
    expect((await call('POST', `/conversations/${ids.conv}/messages`, 'admin', { body: 'hi' })).status).toBe(403);

    const office = await call('GET', `/conversations/${ids.conv}`, 'admin');
    expect(office.body).toMatchObject({ canReply: false, seenAt: null });
    expect(office.body.messages).toHaveLength(2);
    expect((await call('GET', '/messages/unread', 'parent')).body.count).toBe(1); // the office reading does not mark it read
    expect((await call('GET', '/conversations?q=ahmed', 'admin')).body).toHaveLength(1);
    expect((await call('GET', '/conversations?q=nobody', 'admin')).body).toEqual([]);
  });

  it('stops replies when the teacher no longer teaches the class, but keeps the history', async () => {
    await call('PUT', `/classes/${ids.g9}/teachers`, 'admin', { teachers: [] });
    const t = await call('GET', `/conversations/${ids.conv}`, 'parent');
    expect(t.body).toMatchObject({ canReply: false, replyBlockedReason: 'Ayesha Malik no longer teaches Ahmed\'s class.' });
    expect(t.body.messages).toHaveLength(2);
    expect((await call('POST', `/conversations/${ids.conv}/messages`, 'teacher', { body: 'hi' })).body.message).toBe("You no longer teach Ahmed's class.");
    await call('PUT', `/classes/${ids.g9}/teachers`, 'admin', { teachers: [{ userId: ids.teacher, isClassTeacher: true }] });
    expect((await call('GET', `/conversations/${ids.conv}`, 'parent')).body.canReply).toBe(true);
  });
});

describe('student profiles', () => {
  it('lets the office keep the official details', async () => {
    const bad = await call('PUT', `/students/${ids.ahmed}/profile/details`, 'admin', {
      firstName: 'Ahmed', lastName: 'Khan', dateOfBirth: '2012-03-14', gender: 'male', bFormNo: '123', homeAddress: null, previousSchool: null,
    });
    expect(bad.status).toBe(400);
    const r = await call('PUT', `/students/${ids.ahmed}/profile/details`, 'admin', {
      firstName: 'Ahmed', lastName: 'Khan', dateOfBirth: '2012-03-14', gender: 'male', bFormNo: '35202-1111111-1',
      homeAddress: ' House 12, Street 4, F-7/2, Islamabad ', previousSchool: '',
    });
    expect(r.status).toBe(200);
    expect(r.body.student).toMatchObject({ gender: 'male', bFormNo: '35202-1111111-1', homeAddress: 'House 12, Street 4, F-7/2, Islamabad', previousSchool: null, className: 'Grade 9' });
    expect(r.body.canEdit).toEqual({ details: true, health: true, contacts: true });
    // Parents and teachers cannot change official details.
    expect((await call('PUT', `/students/${ids.ahmed}/profile/details`, 'parent', { firstName: 'X' })).status).toBe(403);
    expect((await call('PUT', `/students/${ids.ahmed}/profile/details`, 'teacher', { firstName: 'X' })).status).toBe(403);
  });

  it('lets parents keep health notes up to date', async () => {
    const r = await call('PUT', `/students/${ids.ahmed}/profile/health`, 'parent', {
      allergies: ['Peanuts', 'peanuts', 'Dust'], bloodGroup: 'B+', conditions: 'Mild asthma, uses an inhaler before sport.',
      medications: '', doctorName: 'Dr. Sana Malik', doctorPhone: '0300 1234567',
    });
    expect(r.status).toBe(200);
    expect(r.body.health).toEqual({
      allergies: ['peanuts', 'dust'], bloodGroup: 'B+', conditions: 'Mild asthma, uses an inhaler before sport.',
      medications: null, doctorName: 'Dr. Sana Malik', doctorPhone: '0300 1234567',
    });
    expect(r.body.updated).toMatchObject({ by: 'parent', byParent: true });
    expect(r.body.canEdit).toEqual({ details: false, health: true, contacts: true });
    expect((await call('PUT', `/students/${ids.ahmed}/profile/health`, 'parent', { allergies: [], bloodGroup: 'C+', conditions: null, medications: null, doctorName: null, doctorPhone: null })).status).toBe(400);
    expect((await call('PUT', `/students/${ids.ahmed}/profile/health`, 'parent', { allergies: [], bloodGroup: null, conditions: null, medications: null, doctorName: null, doctorPhone: 'call me' })).status).toBe(400);
    // Another family's child.
    expect((await call('PUT', `/students/${ids.zara}/profile/health`, 'parent', { allergies: [], bloodGroup: null, conditions: null, medications: null, doctorName: null, doctorPhone: null })).status).toBe(404);
    const log = await db.query(`SELECT actor_id FROM audit_log WHERE action = 'student.health' AND entity_id = $1`, [ids.ahmed]);
    expect(log.rows.map((x) => x.actor_id)).toEqual([ids.parent]);
  });

  it('keeps one emergency contact list for all the brothers and sisters', async () => {
    const contacts = [
      { name: 'Imran Khan', relation: 'father', phone: '+92 300 1234567', canCollect: true },
      { name: 'Asad Khan', relation: 'uncle', phone: '0321-7654321', canCollect: true },
      { name: 'Nasreen Bibi', relation: 'grandmother', phone: '051 2345678' },
    ];
    expect((await call('PUT', `/students/${ids.ahmed}/contacts`, 'parent', { contacts: [{ name: 'A', relation: 'x', phone: '1' }] })).status).toBe(400);
    const r = await call('PUT', `/students/${ids.ahmed}/contacts`, 'parent', { contacts });
    expect(r.status).toBe(200);
    expect(r.body.contacts.map((c: any) => [c.name, c.canCollect])).toEqual([['Imran Khan', true], ['Asad Khan', true], ['Nasreen Bibi', false]]);
    // Sara is in the same family, so she has the same contacts.
    const sara = await call('GET', `/students/${ids.sara}/profile`, 'parent');
    expect(sara.body.contacts.map((c: any) => c.name)).toEqual(['Imran Khan', 'Asad Khan', 'Nasreen Bibi']);
    expect(sara.body.family).toMatchObject({ guardianName: 'Imran Khan', familyCode: 'FAM-001' });
    expect((await call('PUT', `/students/${ids.ahmed}/contacts`, 'teacher', { contacts })).status).toBe(403);
  });

  it('shows teachers the profiles and health notes of their own classes only', async () => {
    const own = await call('GET', `/students/${ids.ahmed}/profile`, 'teacher');
    expect(own.status).toBe(200);
    expect(own.body.canEdit).toEqual({ details: false, health: false, contacts: false });
    expect(own.body.health.allergies).toEqual(['peanuts', 'dust']);
    expect((await call('GET', `/students/${ids.bilal}/profile`, 'teacher')).status).toBe(403);
    expect((await call('GET', `/students/${ids.zara}/profile`, 'parent')).status).toBe(404);

    const health = await call('GET', `/classes/${ids.g9}/health`, 'teacher');
    expect(health.status).toBe(200);
    expect(health.body).toEqual([expect.objectContaining({
      name: 'Ahmed Khan', allergies: ['peanuts', 'dust'], conditions: 'Mild asthma, uses an inhaler before sport.',
      bloodGroup: 'B+', firstContact: 'Imran Khan (father) +92 300 1234567',
    })]);
    expect((await call('GET', `/classes/${ids.g2}/health`, 'teacher')).status).toBe(403);
  });
});

describe('help centre', () => {
  it('shows each person the guides for their role', async () => {
    const parent = await call('GET', '/help', 'parent');
    expect(parent.status).toBe(200);
    const audiences = new Set(parent.body.guides.map((g: { audience: string }) => g.audience));
    expect([...audiences]).toEqual(['parent']);
    const pay = parent.body.guides.find((g: { key: string }) => g.key === 'pay-fees');
    expect(pay).toMatchObject({ builtIn: true, topic: 'Fees', title: 'Pay school fees', myAnswer: null });
    expect(pay.steps.length).toBeGreaterThan(2);
    expect(pay.feedback).toBeUndefined(); // only the office sees the totals
    expect(new Set((await call('GET', '/help', 'teacher')).body.guides.map((g: { audience: string }) => g.audience))).toEqual(new Set(['teacher', 'gate']));
    expect(new Set((await call('GET', '/help', 'gate')).body.guides.map((g: { audience: string }) => g.audience))).toEqual(new Set(['gate']));
    const officeAll = await call('GET', '/help', 'admin');
    expect(new Set(officeAll.body.guides.map((g: { audience: string }) => g.audience)).size).toBe(5);
    const onlyCanteen = await call('GET', '/help?audience=canteen', 'accounts');
    expect(onlyCanteen.body.guides.every((g: { audience: string }) => g.audience === 'canteen')).toBe(true);
    // A parent cannot peek at staff guides.
    expect((await call('GET', '/help?audience=teacher', 'parent')).body.guides).toEqual([]);
  });

  it('lets the office use its own video, hide a guide and add its own', async () => {
    expect((await call('PUT', '/help/builtin/pay-fees', 'parent', { hidden: true })).status).toBe(403);
    expect((await call('PUT', '/help/builtin/pay-fees', 'admin', { videoUrl: 'javascript:alert(1)' })).status).toBe(400);
    expect((await call('PUT', '/help/builtin/no-such-guide', 'admin', { hidden: true })).status).toBe(404);
    expect((await call('PUT', '/help/builtin/pay-fees', 'admin', { videoUrl: 'https://www.youtube.com/watch?v=abc123' })).status).toBe(200);
    expect((await call('PUT', '/help/builtin/lost-card', 'admin', { hidden: true })).status).toBe(200);
    let guides = (await call('GET', '/help', 'parent')).body.guides;
    expect(guides.find((g: { key: string }) => g.key === 'pay-fees')).toMatchObject({ videoUrl: 'https://www.youtube.com/watch?v=abc123', ownVideo: true });
    expect(guides.some((g: { key: string }) => g.key === 'lost-card')).toBe(false);
    // The office still sees hidden guides when it asks for all of them.
    const all = (await call('GET', '/help?all=1', 'admin')).body.guides;
    expect(all.find((g: { key: string }) => g.key === 'lost-card')).toMatchObject({ hidden: true });
    // Hiding again keeps the video; clearing the video goes back to the standard one (none in tests).
    expect((await call('PUT', '/help/builtin/pay-fees', 'admin', { hidden: false })).status).toBe(200);
    expect((await call('GET', '/help', 'parent')).body.guides.find((g: { key: string }) => g.key === 'pay-fees').videoUrl).toBe('https://www.youtube.com/watch?v=abc123');
    expect((await call('PUT', '/help/builtin/pay-fees', 'admin', { videoUrl: null })).status).toBe(200);
    expect((await call('GET', '/help', 'parent')).body.guides.find((g: { key: string }) => g.key === 'pay-fees')).toMatchObject({ ownVideo: false });

    expect((await call('POST', '/help/guides', 'admin', { audience: 'parent', topic: 'School life', title: 'Uniform', steps: [] })).status).toBe(400);
    const made = await call('POST', '/help/guides', 'admin', {
      audience: 'parent', topic: 'School life', title: 'Our school uniform', summary: 'What to wear, and where to buy it.',
      steps: ['Boys: white shirt, grey trousers.', 'Girls: white shirt, grey shalwar.'], videoUrl: '',
    });
    expect(made.status).toBe(201);
    ids.uniformGuide = made.body.id;
    guides = (await call('GET', '/help', 'parent')).body.guides;
    expect(guides.find((g: { key: string }) => g.key === made.body.id)).toMatchObject({ builtIn: false, title: 'Our school uniform', videoUrl: null });
    expect((await call('GET', '/help', 'teacher')).body.guides.some((g: { key: string }) => g.key === made.body.id)).toBe(false);
    const edit = await call('PUT', `/help/guides/${made.body.id}`, 'admin', {
      audience: 'parent', topic: 'School life', title: 'School uniform', steps: ['White shirt, grey trousers or shalwar.'], videoUrl: 'https://vimeo.com/123',
    });
    expect(edit.status).toBe(200);
    expect((await call('PUT', `/help/guides/${randomUUID()}`, 'admin', { audience: 'parent', topic: 'x', title: 'Nothing', steps: ['a'] })).status).toBe(404);
    const log = await db.query(`SELECT action FROM audit_log WHERE entity = 'help_guide' ORDER BY created_at`);
    expect(log.rows.map((r) => r.action)).toEqual(expect.arrayContaining(['help.guide_changed', 'help.guide_added']));
  });

  it('asks whether a guide helped and tells the office', async () => {
    expect((await call('POST', '/help/pay-fees/feedback', 'parent', { helpful: false })).status).toBe(200);
    expect((await call('POST', '/help/pay-fees/feedback', 'parent', { helpful: true })).status).toBe(200); // changed their mind
    expect((await call('POST', '/help/pay-fees/feedback', 'otherParent', { helpful: false })).status).toBe(200);
    expect((await call('POST', '/help/take-register/feedback', 'parent', { helpful: true })).status).toBe(404); // not a parent guide
    expect((await call('POST', '/help/lost-card/feedback', 'parent', { helpful: true })).status).toBe(404); // hidden
    expect((await call('GET', '/help', 'parent')).body.guides.find((g: { key: string }) => g.key === 'pay-fees').myAnswer).toBe(true);
    const office = (await call('GET', '/help?audience=parent', 'admin')).body.guides.find((g: { key: string }) => g.key === 'pay-fees');
    expect(office.feedback).toEqual({ helpful: 1, notHelpful: 1 });
    // Removing a custom guide removes its answers too.
    expect((await call('POST', `/help/${ids.uniformGuide}/feedback`, 'parent', { helpful: true })).status).toBe(200);
    expect((await call('DELETE', `/help/guides/${ids.uniformGuide}`, 'parent')).status).toBe(403);
    expect((await call('DELETE', `/help/guides/${ids.uniformGuide}`, 'admin')).status).toBe(200);
    expect((await db.query('SELECT 1 FROM help_feedback WHERE guide_key = $1', [ids.uniformGuide])).rowCount).toBe(0);
  });

  it('every standard guide has steps and fits the screen', async () => {
    const { BUILT_IN_GUIDES } = await import('../src/domain/helpGuides.js');
    const slugs = new Set<string>();
    for (const g of BUILT_IN_GUIDES) {
      expect(slugs.has(g.slug)).toBe(false);
      slugs.add(g.slug);
      expect(g.steps.length).toBeGreaterThanOrEqual(3);
      expect(g.steps.length).toBeLessThanOrEqual(6);
      expect(g.title.length).toBeLessThanOrEqual(60);
      for (const s of g.steps) expect(s.length).toBeLessThanOrEqual(160);
    }
  });
});

describe('Urdu', () => {
  it('saves each person\'s language and sends alerts and guides in it', async () => {
    expect((await call('PUT', '/me/language', 'parent', { language: 'fr' })).status).toBe(400);
    expect((await call('PUT', '/me/language', 'parent', { language: 'ur' })).body).toEqual({ language: 'ur' });
    expect((await call('GET', '/auth/me', 'parent')).body.language).toBe('ur');
    const login = await call('POST', '/auth/login', undefined, { schoolId, email: 'parent@t.school', password: 'NewPassword1' });
    expect(login.body.user.language).toBe('ur');

    // With no language header the saved choice is used.
    const notes = (await call('GET', '/me/notifications', 'parent')).body;
    expect(notes.find((x: { category: string }) => x.category === 'attendance').title).toContain('غیر حاضر');
    // The app's header wins, so switching back shows English straight away.
    const en = (await call('GET', '/me/notifications', 'parent', undefined, { 'accept-language': 'en' })).body;
    expect(en.find((x: { category: string }) => x.category === 'attendance').title).toContain('marked');

    await call('POST', '/help/guides', 'admin', { audience: 'parent', topic: 'School life', title: 'Sports kit', steps: ['Bring trainers on Friday.'] });
    const guides = (await call('GET', '/help', 'parent')).body.guides;
    const pay = guides.find((g: { key: string }) => g.key === 'pay-fees');
    expect(pay).toMatchObject({ topic: 'فیس', topicKey: 'Fees', title: 'اسکول کی فیس ادا کریں' });
    expect(pay.steps.length).toBe(5);
    const own = guides.find((g: { builtIn: boolean }) => !g.builtIn);
    expect(own).toMatchObject({ topic: 'اسکول کی زندگی', topicKey: 'School life', title: 'Sports kit' }); // the school's own words
    const staffUr = (await call('GET', '/help', 'teacher', undefined, { 'accept-language': 'ur-PK,en;q=0.5' })).body.guides;
    expect(staffUr.find((g: { key: string }) => g.key === 'take-register').title).toBe('کلاس کی حاضری لگائیں');
    // The office reads English.
    expect((await call('GET', '/help', 'admin')).body.guides.find((g: { key: string }) => g.key === 'pay-fees').title).toBe('Pay school fees');
    await call('PUT', '/me/language', 'parent', { language: 'en' });
  });
});

describe('timetable', () => {
  const day = (weekday: number, bells: { startsAt: string; endsAt: string; label?: string; isBreak?: boolean }[]) => ({ weekday, bells });
  const monday = day(1, [
    { startsAt: '08:00', endsAt: '08:40' },
    { startsAt: '08:40', endsAt: '09:20' },
    { startsAt: '09:20', endsAt: '09:50', label: 'Break', isBreak: true },
    { startsAt: '09:50', endsAt: '10:30' },
  ]);

  it('sets the bell schedule day by day and checks the times', async () => {
    const bad = await call('PUT', '/timetable/bells', 'admin', { days: [day(1, [{ startsAt: '08:00', endsAt: '08:40' }, { startsAt: '08:30', endsAt: '09:00' }])] });
    expect(bad.status).toBe(400);
    expect(bad.body.message).toBe('Monday, period 2 starts before the one above it ends');
    expect((await call('PUT', '/timetable/bells', 'teacher', { days: [monday] })).status).toBe(403);

    const friday = day(5, [{ startsAt: '08:00', endsAt: '08:35' }, { startsAt: '08:35', endsAt: '09:10' }]);
    const r = await call('PUT', '/timetable/bells', 'admin', { days: [monday, friday] });
    expect(r.status).toBe(200);
    expect(r.body.days.map((d: { weekday: number }) => d.weekday)).toEqual([1, 5]);
    expect(r.body.days[0].bells[2]).toEqual({ position: 3, label: 'Break', startsAt: '09:20', endsAt: '09:50', isBreak: true });
    // Everyone signed in can read the bells.
    expect((await call('GET', '/timetable/bells', 'parent')).body.days).toHaveLength(2);
  });

  it('fills lessons and never puts a teacher in two classes at once', async () => {
    const set = (c: string, d: number, p: number, body: object) => call('PUT', `/classes/${ids[c]}/timetable/${d}/${p}`, 'admin', body);
    const r = await set('g9', 1, 1, { subject: 'English', teacherId: ids.teacher, room: 'Room 9' });
    expect(r.status).toBe(200);
    expect(r.body).toMatchObject({ weekday: 1, position: 1, subject: 'English', teacherName: 'Ayesha Malik', room: 'Room 9' });
    // Changing a lesson replaces it.
    expect((await set('g9', 1, 1, { subject: 'English Literature', teacherId: ids.teacher })).body.room).toBeNull();

    const clash = await set('g6', 1, 1, { subject: 'English', teacherId: ids.teacher });
    expect(clash.status).toBe(409);
    expect(clash.body.message).toBe('Ayesha Malik already teaches Grade 9 on Monday in period 1');
    expect((await set('g6', 1, 3, { subject: 'Maths' })).body.error).toBe('is_break');
    expect((await set('g6', 2, 1, { subject: 'Maths' })).body.error).toBe('no_period');
    expect((await set('g6', 1, 1, { subject: 'English', teacherId: ids.gate })).body.error).toBe('not_teacher');
    expect((await call('PUT', `/classes/${ids.g6}/timetable/1/1`, 'teacher', { subject: 'Maths' })).status).toBe(403);
    expect((await set('g6', 1, 2, { subject: 'Mathematics' })).status).toBe(200);

    // The office sees when other classes keep each teacher busy.
    const g6 = await call('GET', `/classes/${ids.g6}/timetable`, 'admin');
    expect(g6.body.busy).toEqual([{ teacherId: ids.teacher, weekday: 1, position: 1, className: 'Grade 9' }]);
    expect((await call('GET', '/timetable/classes', 'admin')).body.find((c: { name: string }) => c.name === 'Grade 9')).toMatchObject({ filled: 1, periods: 5 });
    expect(await call('GET', '/timetable/subjects', 'admin').then((x) => x.body)).toEqual(expect.arrayContaining(['English Literature', 'Mathematics']));
  });

  it('copies a day, skipping breaks and busy teachers', async () => {
    await call('PUT', `/classes/${ids.g9}/timetable/1/2`, 'admin', { subject: 'Physics' });
    // Friday has two periods: both are copied.
    const r = await call('POST', `/classes/${ids.g9}/timetable/copy-day`, 'admin', { from: 1, to: [5] });
    expect(r.body).toEqual({ copied: 2, skipped: 0 });
    const t = await call('GET', `/classes/${ids.g9}/timetable`, 'teacher');
    expect(t.status).toBe(200);
    expect(t.body.busy).toBeUndefined();
    expect(t.body.slots.filter((s: { weekday: number }) => s.weekday === 5).map((s: { subject: string }) => s.subject)).toEqual(['English Literature', 'Physics']);
    expect((await call('GET', `/classes/${ids.g6}/timetable`, 'teacher')).status).toBe(403);
  });

  it('shows the teacher their week and parents their child\'s week', async () => {
    const mine = await call('GET', '/teacher/timetable', 'teacher');
    expect(mine.body.slots).toEqual([
      { weekday: 1, position: 1, subject: 'English Literature', room: null, classId: ids.g9, className: 'Grade 9' },
      { weekday: 5, position: 1, subject: 'English Literature', room: null, classId: ids.g9, className: 'Grade 9' },
    ]);
    expect(mine.body.now).toMatchObject({ weekday: expect.any(Number), time: expect.stringMatching(/^\d\d:\d\d$/) });

    const child = await call('GET', `/students/${ids.ahmed}/timetable`, 'parent');
    expect(child.status).toBe(200);
    expect(child.body.className).toBe('Grade 9');
    expect(child.body.slots[0]).toMatchObject({ subject: 'English Literature', teacherName: 'Ayesha Malik' });
    expect(child.body.days).toHaveLength(2);
    expect((await call('GET', `/students/${ids.ahmed}/timetable`, 'otherParent')).status).toBe(404);
  });

  it('tells families about a new timetable, in their language', async () => {
    await call('PUT', '/me/language', 'parent', { language: 'ur' });
    expect((await call('POST', `/classes/${ids.g9}/timetable/notify`, 'admin')).body.sent).toBeGreaterThan(0);
    const n = (await call('GET', '/me/notifications', 'parent')).body;
    const list = Array.isArray(n) ? n : n.items ?? n.notifications;
    expect(list[0]).toMatchObject({ category: 'timetable', title: 'Grade 9 کا نیا ٹائم ٹیبل' });
    await call('PUT', '/me/language', 'parent', { language: 'en' });
  });

  it('removes lessons with their periods', async () => {
    expect((await call('DELETE', `/classes/${ids.g6}/timetable/1/2`, 'admin')).status).toBe(204);
    // Dropping Friday from the bell schedule removes Friday's lessons.
    await call('PUT', '/timetable/bells', 'admin', { days: [monday] });
    const t = await call('GET', `/classes/${ids.g9}/timetable`, 'admin');
    expect(t.body.slots.map((s: { weekday: number }) => s.weekday)).toEqual([1, 1]);
  });
});

describe('cover for absent teachers', () => {
  let date: string; // next Monday, within the week the apps show
  const lesson = (c: string, p: number, subject: string, teacherId: string) =>
    call('PUT', `/classes/${ids[c]}/timetable/1/${p}`, 'admin', { subject, teacherId });

  beforeAll(async () => {
    date = (await db.query<{ d: string }>(
      `SELECT (d + (8 - extract(isodow FROM d))::int)::text AS d FROM (SELECT (now() AT TIME ZONE timezone)::date AS d FROM schools WHERE id = $1) x`,
      [schoolId],
    )).rows[0].d;
    for (const [key, name] of [['bilal', 'Bilal Ahmed'], ['sana', 'Sana Iqbal']]) {
      const u = await call('POST', '/users', 'admin', { email: `${key}@t.school`, fullName: name, role: 'teacher', password: PW });
      ids[key] = u.body.id;
      tokens[key] = (await call('POST', '/auth/login', undefined, { schoolId, email: `${key}@t.school`, password: PW })).body.token;
    }
    // Monday: Ayesha teaches Grade 9 in period 1 and Grade 6 in period 4.
    expect((await lesson('g9', 2, 'Physics', ids.bilal)).status).toBe(200);
    expect((await lesson('g6', 1, 'Mathematics', ids.sana)).status).toBe(200);
    expect((await lesson('g6', 4, 'Urdu', ids.teacher)).status).toBe(200);
  });

  it('a teacher reports being away; the office sees the lessons and who is free', async () => {
    expect((await call('POST', '/cover/absences', 'teacher', { startsOn: '2020-01-06' })).body.error).toBe('in_the_past');
    const r = await call('POST', '/cover/absences', 'teacher', { startsOn: date, reason: 'Wedding in the family' });
    expect(r.status).toBe(201);
    expect(r.body).toMatchObject({ startsOn: date, endsOn: date, periods: null, lessons: 2, droppedCovers: 0 });
    ids.ayeshaAway = r.body.id;
    const again = await call('POST', '/cover/absences', 'admin', { teacherId: ids.teacher, startsOn: date });
    expect(again.status).toBe(409);
    expect(again.body.message).toMatch(/^Ayesha Malik is already marked away on /);
    expect((await call('GET', `/cover?date=${date}`, 'teacher')).status).toBe(403);

    const board = (await call('GET', `/cover?date=${date}`, 'admin')).body;
    expect(board.absences).toEqual([expect.objectContaining({ teacherName: 'Ayesha Malik', reason: 'Wedding in the family', selfReported: true })]);
    const [p1, p4] = board.lessons;
    expect(p1).toMatchObject({ className: 'Grade 9', position: 1, subject: 'English Literature', teacherName: 'Ayesha Malik', startsAt: '08:00', cover: null });
    // Sana teaches Grade 6 in period 1, so only Bilal is free.
    expect(p1.free.map((t: { name: string }) => t.name)).toEqual(['Bilal Ahmed']);
    // Both are free in period 4; Sana knows Grade 6, so she comes first.
    expect(p4.free.map((t: { name: string; teachesClass: boolean }) => [t.name, t.teachesClass])).toEqual([['Sana Iqbal', true], ['Bilal Ahmed', false]]);
  });

  it('gives lessons to free teachers only, and fills the rest fairly', async () => {
    const put = (p: number, c: string, who: string) => call('PUT', `/cover/${date}/${ids[c]}/${p}`, 'admin', { teacherId: ids[who] });
    const busy = await put(1, 'g9', 'sana');
    expect(busy.status).toBe(409);
    expect(busy.body.message).toMatch(/^Sana Iqbal is not free in period 1 on Mon /);
    expect((await put(2, 'g9', 'sana')).body.error).toBe('not_needed');
    const ok = await put(1, 'g9', 'bilal');
    expect(ok.body).toMatchObject({ teacherName: 'Bilal Ahmed' });
    const n = await db.query(`SELECT title, title_ur FROM notifications WHERE user_id = $1 AND category = 'cover'`, [ids.bilal]);
    expect(n.rows).toEqual([{ title: 'Cover: Grade 9, English Literature', title_ur: 'کور: Grade 9، English Literature' }]);

    // Bilal already has a cover this week, so "fill" gives period 4 to Sana.
    expect((await call('POST', '/cover/fill', 'admin', { date })).body).toEqual({ assigned: 1, left: 0 });
    const board = (await call('GET', `/cover?date=${date}`, 'admin')).body;
    expect(board.lessons.map((l: { cover: { teacherName: string } }) => l.cover.teacherName)).toEqual(['Bilal Ahmed', 'Sana Iqbal']);
    expect((await call('GET', '/cover/summary', 'admin')).body).toMatchObject({ away: expect.any(Number), needCover: expect.any(Number) });
  });

  it('shows covers in the teachers\' and the parents\' timetables', async () => {
    const bilal = (await call('GET', '/teacher/timetable', 'bilal')).body;
    expect(bilal.covers).toEqual([
      { date, position: 1, classId: ids.g9, className: 'Grade 9', subject: 'English Literature', room: null, absentTeacherName: 'Ayesha Malik' },
    ]);
    const ayesha = (await call('GET', '/teacher/timetable', 'teacher')).body;
    expect(ayesha.away).toEqual([expect.objectContaining({ startsOn: date, endsOn: date, selfReported: true })]);
    expect(ayesha.coveredBy.map((c: { position: number; teacherName: string }) => [c.position, c.teacherName])).toEqual(
      expect.arrayContaining([[1, 'Bilal Ahmed'], [4, 'Sana Iqbal']]),
    );
    const child = (await call('GET', `/students/${ids.ahmed}/timetable`, 'parent')).body;
    expect(child.covers).toEqual([{ date, position: 1, teacherName: 'Bilal Ahmed' }]);
  });

  it('drops a cover when the cover teacher is away too, and cancelling an absence clears its covers', async () => {
    const r = await call('POST', '/cover/absences', 'admin', { teacherId: ids.bilal, startsOn: date, periods: [1] });
    expect(r.body).toMatchObject({ periods: [1], droppedCovers: 1 });
    const board = (await call('GET', `/cover?date=${date}`, 'admin')).body;
    // Grade 9 period 1 needs cover again and no one is free; Bilal's own Physics lesson (period 2) does not need cover.
    expect(board.lessons.map((l: { position: number; cover: unknown; free: unknown[] }) => [l.position, l.cover === null, l.free.length])).toEqual([[1, true, 0], [4, false, 2]]);
    expect((await call('POST', '/cover/fill', 'admin', { date })).body).toEqual({ assigned: 0, left: 1 });

    expect((await call('DELETE', `/cover/absences/${r.body.id}`, 'bilal')).status).toBe(403);
    expect((await call('DELETE', `/cover/absences/${ids.ayeshaAway}`, 'teacher')).status).toBe(204);
    expect((await db.query('SELECT count(*)::int AS n FROM lesson_covers WHERE date = $1', [date])).rows[0].n).toBe(0);
    const cancelled = await db.query(`SELECT count(*)::int AS n FROM notifications WHERE user_id = $1 AND title = 'Cover cancelled'`, [ids.sana]);
    expect(cancelled.rows[0].n).toBe(1);
    expect((await call('DELETE', `/cover/absences/${r.body.id}`, 'admin')).status).toBe(204);
  });
});

describe('report card PDF', () => {
  it('gives the parent a short-lived link to the PDF, which is no sign-in token', async () => {
    const link = await call('POST', `/students/${ids.ahmed}/report-cards/${ids.exam}/pdf-link`, 'parent');
    expect(link.status).toBe(200);
    expect(link.body.fileName).toMatch(/^Ahmed .* - First term report card\.pdf$/);
    expect(link.body.url).toMatch(/^\/api\/report-cards\/pdf\?token=/);

    const pdf = await app.inject({ method: 'GET', url: link.body.url });
    expect(pdf.statusCode).toBe(200);
    expect(pdf.headers['content-type']).toBe('application/pdf');
    expect(pdf.headers['content-disposition']).toMatch(/^inline; filename="Ahmed .* - First term report card\.pdf"$/);
    expect(pdf.rawPayload.subarray(0, 5).toString()).toBe('%PDF-');
    const asDownload = await app.inject({ method: 'GET', url: `${link.body.url}&download=1` });
    expect(asDownload.headers['content-disposition']).toMatch(/^attachment;/);

    // The link token cannot be used to sign in, and a changed token is refused.
    const token = new URL(link.body.url, 'http://x').searchParams.get('token')!;
    const asBearer = await app.inject({ method: 'GET', url: '/api/me/children', headers: { authorization: `Bearer ${token}` } });
    expect(asBearer.statusCode).toBe(401);
    const forged = await app.inject({ method: 'GET', url: `/api/report-cards/pdf?token=${token.slice(0, -2)}xx` });
    expect(forged.statusCode).toBe(410);
    expect(forged.json().message).toBe('This link has expired. Open the report card in the app again.');
  });

  it('only for children the parent may see, and only once published', async () => {
    expect((await call('POST', `/students/${ids.ahmed}/report-cards/${ids.exam}/pdf-link`, 'otherParent')).status).toBe(404);
    const link = await call('POST', `/students/${ids.ahmed}/report-cards/${ids.exam}/pdf-link`, 'parent');
    // Unpublishing stops a link that was already given out.
    await call('POST', `/exams/${ids.exam}/unpublish`, 'admin');
    expect((await app.inject({ method: 'GET', url: link.body.url })).statusCode).toBe(404);
    expect((await call('POST', `/students/${ids.ahmed}/report-cards/${ids.exam}/pdf-link`, 'parent')).status).toBe(404);
    await call('POST', `/exams/${ids.exam}/publish`, 'admin');
  });

  it('gives the office a whole class in one PDF', async () => {
    const r = await app.inject({ method: 'GET', url: `/api/exams/${ids.exam}/classes/${ids.g9}/report-cards.pdf`, headers: { authorization: `Bearer ${tokens.admin}` } });
    expect(r.statusCode).toBe(200);
    expect(r.headers['content-disposition']).toBe('attachment; filename="Grade 9 - First term report cards.pdf"');
    expect(r.rawPayload.subarray(0, 5).toString()).toBe('%PDF-');
    const asParent = await app.inject({ method: 'GET', url: `/api/exams/${ids.exam}/classes/${ids.g9}/report-cards.pdf`, headers: { authorization: `Bearer ${tokens.parent}` } });
    expect(asParent.statusCode).toBe(403);
  });
});
