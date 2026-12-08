/**
 * Demo data: one school, staff logins, fees, and the Khan family with 3 children
 * (the sibling-discount example). Run: npm run seed
 */
import 'dotenv/config';
import { readFile } from 'node:fs/promises';
import { createPool, withTx } from './pool.js';
import { migrate } from './migrate.js';
import { hashSecret } from '../lib/password.js';

const DEMO_PASSWORD = 'Password123!';

const db = createPool(process.env.DATABASE_URL!);
await migrate(db);

const out = await withTx(db, async (tx) => {
  const school = (await tx.query<{ id: string }>(
    `INSERT INTO schools (name, short_name, motto, brand_color, phone, email, address, logo, logo_type, logo_updated_at)
     VALUES ('Demo International School', 'DIS', 'Knowledge · Character · Service', '#0B6E5F', '+92 51 1234567',
             'office@demo.school', 'Street 1, Islamabad', $1, 'image/png', now()) RETURNING id`,
    [await readFile(new URL('./demo-logo.png', import.meta.url))],
  )).rows[0].id;

  const pw = await hashSecret(DEMO_PASSWORD);
  const user = async (email: string, name: string, role: string) =>
    (await tx.query<{ id: string }>(
      `INSERT INTO users (school_id, email, full_name, role, password_hash) VALUES ($1,$2,$3,$4,$5) RETURNING id`,
      [school, email, name, role, pw],
    )).rows[0].id;

  await user('admin@demo.school', 'School Admin', 'admin');
  await user('accounts@demo.school', 'Accounts Office', 'accountant');
  await user('canteen@demo.school', 'Canteen Counter', 'canteen');
  await user('gate@demo.school', 'Main Gate', 'gate');
  const parent = await user('parent@demo.school', 'Imran Khan', 'parent');

  const cls = async (name: string, level: number) =>
    (await tx.query<{ id: string }>('INSERT INTO classes (school_id, name, level) VALUES ($1,$2,$3) RETURNING id', [school, name, level])).rows[0].id;
  const g2 = await cls('Grade 2', 2);
  const g6 = await cls('Grade 6', 6);
  const g9 = await cls('Grade 9', 9);

  const feeType = async (code: string, name: string, sibling: boolean) =>
    (await tx.query<{ id: string }>(
      'INSERT INTO fee_types (school_id, code, name, sibling_discount_applies) VALUES ($1,$2,$3,$4) RETURNING id',
      [school, code, name, sibling],
    )).rows[0].id;
  const tuition = await feeType('TUITION', 'Tuition fee', true);
  const transport = await feeType('TRANSPORT', 'Transport fee', false);

  for (const c of [g2, g6, g9]) {
    await tx.query('INSERT INTO fee_structures (school_id, class_id, fee_type_id, amount_minor) VALUES ($1,$2,$3,$4)', [school, c, tuition, 1_000_000]); // Rs 10,000
  }
  await tx.query('INSERT INTO fee_structures (school_id, class_id, fee_type_id, amount_minor) VALUES ($1,$2,$3,$4)', [school, g9, transport, 300_000]); // Rs 3,000

  // Default policy: eldest pays full, every younger sibling 15% off tuition.
  await tx.query(
    `INSERT INTO sibling_discount_policies (school_id, effective_from, default_value) VALUES ($1, '2020-01-01', 15)`,
    [school],
  );

  const family = (await tx.query<{ id: string }>(
    `INSERT INTO families (school_id, family_code, guardian_name, guardian_national_id, guardian_phone)
     VALUES ($1, 'FAM-001', 'Imran Khan', '35202-1234567-1', '+923001234567') RETURNING id`,
    [school],
  )).rows[0].id;
  await tx.query('INSERT INTO family_guardians (family_id, user_id, relation) VALUES ($1,$2,$3)', [family, parent, 'father']);

  const student = async (adm: string, first: string, dob: string, classId: string, allergies: string[] = []) => {
    const id = (await tx.query<{ id: string }>(
      `INSERT INTO students (school_id, family_id, class_id, admission_no, first_name, last_name, date_of_birth, allergies)
       VALUES ($1,$2,$3,$4,$5,'Khan',$6,$7) RETURNING id`,
      [school, family, classId, adm, first, dob, allergies],
    )).rows[0].id;
    await tx.query('INSERT INTO wallets (student_id, school_id, balance_minor, daily_limit_minor) VALUES ($1,$2,$3,$4)', [id, school, 100_000, 30_000]);
    await tx.query('INSERT INTO id_cards (school_id, student_id) VALUES ($1,$2)', [school, id]);
    return id;
  };
  await student('A-1001', 'Ahmed', '2012-03-14', g9);
  await student('A-1002', 'Sara', '2015-07-02', g6);
  await student('A-1003', 'Bilal', '2019-01-20', g2, ['peanuts']);

  const item = (name: string, category: string, price: number, allergens: string[] = []) =>
    tx.query('INSERT INTO pos_items (school_id, name, category, price_minor, allergens) VALUES ($1,$2,$3,$4,$5)', [school, name, category, price, allergens]);
  await item('Chicken sandwich', 'meals', 15_000);
  await item('Juice box', 'drinks', 8_000);
  await item('Fizzy drink', 'soft_drinks', 10_000);
  await item('Peanut cookie', 'snacks', 5_000, ['peanuts']);
  await item('Notebook', 'stationery', 12_000);

  return { school };
});

console.log(`\nSeeded demo school.\n  schoolId: ${out.school}\n  password for all demo users: ${DEMO_PASSWORD}`);
console.log('  users: admin@demo.school, accounts@demo.school, canteen@demo.school, gate@demo.school, parent@demo.school');
await db.end();
