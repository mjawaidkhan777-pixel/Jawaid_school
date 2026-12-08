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
  const ahmed = await student('A-1001', 'Ahmed', '2012-03-14', g9);
  const sara = await student('A-1002', 'Sara', '2015-07-02', g6);
  const bilal = await student('A-1003', 'Bilal', '2019-01-20', g2, ['peanuts']);

  // Classmates from other families, so registers look like a real class.
  const classmates: Record<string, string[]> = {
    [g9]: ['Ali Raza', 'Fatima Noor', 'Hamza Iqbal', 'Hira Javed', 'Usman Ghani', 'Zainab Akhtar', 'Bilal Ahmed'],
    [g6]: ['Ayesha Siddiqui', 'Daniyal Shah', 'Maryam Aslam', 'Omar Farooq', 'Sana Mirza'],
    [g2]: ['Abdullah Khan', 'Eman Rizvi', 'Haris Butt', 'Noor Fatima'],
  };
  let n = 0;
  for (const [classId, names] of Object.entries(classmates)) {
    for (const full of names) {
      n++;
      const [first, last] = full.split(' ');
      const fam = (await tx.query<{ id: string }>(
        `INSERT INTO families (school_id, family_code, guardian_name, guardian_national_id)
         VALUES ($1, $2, $3, $4) RETURNING id`,
        [school, `FAM-${100 + n}`, `${last} family`, `35202-${String(1000000 + n)}-${n % 10}`],
      )).rows[0].id;
      const sid = (await tx.query<{ id: string }>(
        `INSERT INTO students (school_id, family_id, class_id, admission_no, first_name, last_name, date_of_birth)
         VALUES ($1,$2,$3,$4,$5,$6,'2014-01-01') RETURNING id`,
        [school, fam, classId, `A-${2000 + n}`, first, last],
      )).rows[0].id;
      await tx.query('INSERT INTO wallets (student_id, school_id, balance_minor) VALUES ($1,$2,$3)', [sid, school, 50_000]);
    }
  }

  // ---------------------------------------------------------- academics
  const admin = (await tx.query<{ id: string }>(`SELECT id FROM users WHERE school_id = $1 AND role = 'admin'`, [school])).rows[0].id;
  const teachers = [
    [g9, await user('teacher@demo.school', 'Ayesha Malik', 'teacher'), 'Ayesha Malik'],
    [g6, await user('usman@demo.school', 'Usman Tariq', 'teacher'), 'Usman Tariq'],
    [g2, await user('hina@demo.school', 'Hina Saleem', 'teacher'), 'Hina Saleem'],
  ] as const;
  for (const [c, t] of teachers) {
    await tx.query('INSERT INTO class_teachers (class_id, user_id, is_class_teacher) VALUES ($1,$2,true)', [c, t]);
  }
  const teacherOf = new Map<string, string>(teachers.map(([c, t]) => [c, t]));

  // The last six weeks of registers (weekdays, not today), mostly present.
  const exceptions: Record<string, Record<number, [string, string?]>> = {
    [ahmed]: { 3: ['late'], 12: ['absent', 'Fever'], 20: ['late'] },
    [sara]: { 6: ['leave', 'Family wedding'], 7: ['leave', 'Family wedding'], 15: ['late'] },
    [bilal]: { 2: ['absent', 'Doctor appointment'], 9: ['late'], 23: ['absent'], 24: ['absent'] },
  };
  for (const [id, classId] of [[ahmed, g9], [sara, g6], [bilal, g2]] as const) {
    await tx.query(
      `INSERT INTO attendance_records (school_id, student_id, class_id, day, status, note, marked_by)
       SELECT $1, $2, $3, d::date, COALESCE((($5::jsonb) -> (CURRENT_DATE - d::date)::text ->> 0), 'present'),
              ($5::jsonb) -> (CURRENT_DATE - d::date)::text ->> 1, $4
         FROM generate_series(CURRENT_DATE - 42, CURRENT_DATE - 1, interval '1 day') d
        WHERE extract(isodow FROM d) < 6`,
      [school, id, classId, teacherOf.get(classId), JSON.stringify(exceptions[id])],
    );
  }

  const homework = [
    [g9, 'Mathematics', 'Exercise 4.2: quadratic equations, Q1–Q10', 'Show all working. Calculators not allowed.', -1, 1],
    [g9, 'Physics', 'Read chapter 6 (Work and Energy) and answer the review questions', null, 0, 2],
    [g9, 'English', 'Essay: "A day without mobile phones" (250 words)', 'Write neatly in your English copy.', 0, 4],
    [g6, 'Science', 'Label the parts of a plant cell', 'Draw the diagram in your science notebook.', 0, 1],
    [g6, 'Urdu', 'Write 10 sentences using the new vocabulary', null, -1, 2],
    [g6, 'Mathematics', 'Fractions worksheet, page 2', null, -2, 0],
    [g2, 'English', 'Practise spellings: animals (list in diary)', 'A short spelling test on Friday.', 0, 3],
    [g2, 'Mathematics', 'Count and colour: numbers 1 to 50', null, -1, 1],
  ] as const;
  for (const [c, subject, title, details, assigned, due] of homework) {
    await tx.query(
      `INSERT INTO homework (school_id, class_id, subject, title, details, assigned_on, due_on, created_by)
       VALUES ($1,$2,$3,$4,$5, CURRENT_DATE + $6::int, CURRENT_DATE + $7::int, $8)`,
      [school, c, subject, title, details, assigned, due, teacherOf.get(c)],
    );
  }

  const notice = (title: string, body: string, classId: string | null, pinned: boolean, daysAgo: number, by: string) =>
    tx.query(
      `INSERT INTO notices (school_id, class_id, title, body, pinned, created_by, created_at)
       VALUES ($1,$2,$3,$4,$5,$6, now() - make_interval(days => $7))`,
      [school, classId, title, body, pinned, by, daysAgo],
    );
  await notice('Winter vacation', 'The school will be closed for winter vacation from 22 December to 1 January. Classes resume on Monday 4 January. Please complete the holiday homework.', null, true, 1, admin);
  await notice('Parent-teacher meeting', 'Meet your child\'s teachers on Saturday from 9:00 to 12:00. Report cards for the first term will be shared.', null, false, 3, admin);
  await notice('Science project', 'Grade 9 science projects are due next Thursday. Groups of three; topics are in the class diary.', g9, false, 2, teachers[0][1]);
  await notice('Sports kit', 'Grade 2 students should bring their sports kit every Wednesday.', g2, false, 6, teachers[2][1]);

  const event = (title: string, kind: string, from: string, to: string | null, details: string | null) =>
    tx.query(
      `INSERT INTO calendar_events (school_id, title, kind, starts_on, ends_on, details, created_by)
       VALUES ($1,$2,$3, CURRENT_DATE + $4::int, CURRENT_DATE + COALESCE($5::int, $4::int), $6, $7)`,
      [school, title, kind, from, to, details, admin],
    );
  await event('Parent-teacher meeting', 'meeting', '5', null, '9:00 to 12:00 in the classrooms.');
  await event('Annual sports day', 'event', '9', null, 'Races, relays and prize giving. Parents welcome.');
  await event('Winter vacation', 'holiday', '14', '24', null);
  await event('Quaid-e-Azam Day', 'holiday', '17', null, null);
  await event('Mid-term exams', 'exam', '40', '47', 'Date sheet will be shared on the notice board.');
  await event('Kashmir Solidarity Day', 'holiday', '59', null, null);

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
console.log('  users: admin@demo.school, accounts@demo.school, teacher@demo.school, canteen@demo.school, gate@demo.school, parent@demo.school');
await db.end();
