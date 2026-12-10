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

  // ---------------------------------------------------------- results & syllabus
  const subjectsOf: Record<string, [string, number][]> = {
    [g9]: [['English', 100], ['Urdu', 100], ['Mathematics', 100], ['Physics', 75], ['Chemistry', 75], ['Biology', 75], ['Islamiyat', 50]],
    [g6]: [['English', 100], ['Urdu', 100], ['Mathematics', 100], ['Science', 75], ['Social Studies', 75], ['Islamiyat', 50], ['Computer', 50]],
    [g2]: [['English', 50], ['Urdu', 50], ['Mathematics', 50], ['General Knowledge', 50], ['Islamiyat', 25]],
  };
  // A steady, repeatable "random" number from text, so the demo looks the same every time.
  const hash = (t: string) => [...t].reduce((h, ch) => (h * 31 + ch.charCodeAt(0)) >>> 0, 7);
  const level: Record<string, number> = { Ahmed: 88, Sara: 79, Bilal: 84, 'Fatima Noor': 91, 'Ali Raza': 72, 'Hamza Iqbal': 64, 'Usman Ghani': 41, 'Maryam Aslam': 88, 'Haris Butt': 58 };
  const classStudents = async (classId: string) =>
    (await tx.query<{ id: string; first_name: string; name: string }>(
      `SELECT id, first_name, first_name || ' ' || last_name AS name FROM students WHERE class_id = $1 ORDER BY first_name`, [classId],
    )).rows;
  const exam = async (name: string, from: number, to: number, published: boolean) =>
    (await tx.query<{ id: string }>(
      `INSERT INTO exams (school_id, name, starts_on, ends_on, published_at, published_by)
       VALUES ($1, $2, CURRENT_DATE + $3::int, CURRENT_DATE + $4::int, CASE WHEN $5 THEN now() - interval '40 days' END, CASE WHEN $5 THEN $6::uuid END)
       RETURNING id`,
      [school, name, from, to, published, admin],
    )).rows[0].id;
  const firstTerm = await exam('First term', -70, -63, true);
  const monthly = await exam('December test', -6, -2, false);
  const remarksFor: Record<string, string> = {
    Ahmed: 'Ahmed is a keen and thoughtful student. His written English is excellent; more practice with physics numericals will help.',
    Sara: 'Sara works steadily and takes part in every lesson. She should read more at home to build her Urdu vocabulary.',
    Bilal: 'Bilal is cheerful, kind to his classmates and loves maths. Well done on a lovely first term!',
  };
  for (const [classId, subjects] of Object.entries(subjectsOf)) {
    const kids = await classStudents(classId);
    for (const [i, [subject, max]] of subjects.entries()) {
      const paper = (await tx.query<{ id: string }>(
        `INSERT INTO exam_papers (exam_id, class_id, subject, max_marks, held_on, created_by) VALUES ($1,$2,$3,$4, CURRENT_DATE - 70 + $5::int, $6) RETURNING id`,
        [firstTerm, classId, subject, max, i, teacherOf.get(classId)],
      )).rows[0].id;
      for (const k of kids) {
        const base = level[k.name] ?? level[k.first_name] ?? 60 + (hash(k.name) % 25);
        const pct = Math.max(8, Math.min(99, base + (hash(k.name + subject) % 17) - 8));
        const obtained = Math.round((pct / 100) * max * 2) / 2;
        await tx.query(`INSERT INTO exam_marks (paper_id, student_id, obtained, entered_by) VALUES ($1,$2,$3,$4)`, [paper, k.id, obtained, teacherOf.get(classId)]);
      }
    }
    for (const k of kids) {
      const text = remarksFor[k.first_name] ?? 'A pleasant member of the class. Keep up the regular effort at home.';
      await tx.query('INSERT INTO report_remarks (exam_id, student_id, remark, written_by) VALUES ($1,$2,$3,$4)', [firstTerm, k.id, text, teacherOf.get(classId)]);
    }
  }
  // December test, Grade 9 only, still being marked: English done, maths half done.
  {
    const kids = await classStudents(g9);
    for (const [subject, max, upto] of [['English', 25, kids.length], ['Mathematics', 25, 4], ['Physics', 25, 0]] as const) {
      const paper = (await tx.query<{ id: string }>(
        `INSERT INTO exam_papers (exam_id, class_id, subject, max_marks, held_on, created_by) VALUES ($1,$2,$3,$4, CURRENT_DATE - 5, $5) RETURNING id`,
        [monthly, g9, subject, max, teacherOf.get(g9)],
      )).rows[0].id;
      for (const k of kids.slice(0, upto)) {
        await tx.query(`INSERT INTO exam_marks (paper_id, student_id, obtained, entered_by) VALUES ($1,$2,$3,$4)`, [paper, k.id, 12 + (hash(k.name + subject) % 13), teacherOf.get(g9)]);
      }
    }
  }

  const syllabus: Record<string, Record<string, string[]>> = {
    [g9]: {
      English: ['The Saviour of Mankind', 'Patriotism', 'Daffodils (poem)', 'Sultan Ahmad Mosque', 'Hazrat Asma', 'Media and its impact', 'Essay writing: My hobby', 'Letter and application writing'],
      Mathematics: ['Matrices and determinants', 'Real and complex numbers', 'Logarithms', 'Algebraic expressions', 'Factorisation', 'Algebraic manipulation', 'Linear equations and inequalities', 'Linear graphs'],
      Physics: ['Physical quantities and measurement', 'Kinematics', 'Dynamics', 'Turning effect of forces', 'Gravitation', 'Work and energy', 'Properties of matter', 'Thermal properties of matter'],
      Chemistry: ['Fundamentals of chemistry', 'Structure of atoms', 'Periodic table', 'Structure of molecules', 'Physical states of matter', 'Solutions'],
      Biology: ['Introduction to biology', 'Solving a biological problem', 'Biodiversity', 'Cells and tissues', 'Cell cycle', 'Enzymes'],
    },
    [g6]: {
      English: ['Reading: The Last Sermon', 'Nouns and pronouns', 'Reading: A Visit to the Zoo', 'Verbs and tenses', 'Story writing', 'Reading: Our Environment'],
      Mathematics: ['Sets', 'Whole numbers', 'Factors and multiples', 'Integers', 'Simplification', 'Ratio and proportion', 'Financial arithmetic', 'Geometry'],
      Science: ['Human organ systems', 'Cells, tissues and organs', 'Plants', 'Matter and its states', 'Mixtures', 'Light'],
      Urdu: ['حمد', 'نعت', 'ہمارے پیارے نبی ﷺ', 'علامہ اقبال', 'خط نویسی', 'کہانی نویسی'],
    },
    [g2]: {
      English: ['Alphabet revision', 'Naming words', 'Action words', 'My family (reading)', 'Describing words', 'Sentences'],
      Mathematics: ['Numbers to 1000', 'Addition', 'Subtraction', 'Multiplication tables 2–5', 'Shapes', 'Time and money'],
      'General Knowledge': ['My school', 'Our helpers', 'Seasons', 'Healthy food', 'Traffic rules'],
    },
  };
  for (const [classId, bySubject] of Object.entries(syllabus)) {
    for (const [subject, topics] of Object.entries(bySubject)) {
      const doneCount = Math.round(topics.length * (0.45 + (hash(classId + subject) % 30) / 100));
      for (const [i, title] of topics.entries()) {
        const term = i < topics.length / 2 ? 'First term' : 'Mid-term';
        await tx.query(
          `INSERT INTO syllabus_topics (school_id, class_id, subject, title, term, position, done_on, created_by)
           VALUES ($1,$2,$3,$4,$5,$6, CASE WHEN $7 THEN CURRENT_DATE - (($8::int) * 9) END, $9)`,
          [school, classId, subject, title, term, i + 1, i < doneCount, doneCount - i, teacherOf.get(classId)],
        );
      }
    }
  }

  // ---------------------------------------------------------- profiles, health, emergency contacts
  await tx.query(
    `UPDATE students SET gender = 'male', blood_group = $2, b_form_no = $3, home_address = 'House 12, Street 4, F-7/2, Islamabad'
      WHERE id = $1`, [ahmed, 'B+', '35202-1111111-1']);
  await tx.query(
    `UPDATE students SET gender = 'female', blood_group = 'O+', b_form_no = '35202-2222222-2', home_address = 'House 12, Street 4, F-7/2, Islamabad',
            medical_conditions = 'Wears glasses; please seat her near the board.' WHERE id = $1`, [sara]);
  await tx.query(
    `UPDATE students SET gender = 'male', blood_group = 'B+', b_form_no = '35202-3333333-3', home_address = 'House 12, Street 4, F-7/2, Islamabad',
            medical_conditions = 'Severe peanut allergy.', medications = 'EpiPen in his school bag; the office has a spare.',
            doctor_name = 'Dr. Sana Malik', doctor_phone = '0300 7654321' WHERE id = $1`, [bilal]);
  await tx.query(
    `UPDATE students SET medical_conditions = 'Mild asthma, uses an inhaler before sport.'
      WHERE school_id = $1 AND first_name = 'Hira' AND last_name = 'Javed'`, [school]);
  for (const [i, [name, relation, phone, collect]] of ([
    ['Imran Khan', 'father', '+92 300 1234567', true],
    ['Ayesha Imran', 'mother', '+92 301 2345678', true],
    ['Asad Khan', 'uncle', '+92 321 7654321', true],
    ['Nasreen Bibi', 'grandmother', '051 2345678', false],
  ] as const).entries()) {
    await tx.query(
      'INSERT INTO emergency_contacts (family_id, name, relation, phone, can_collect, position) VALUES ($1,$2,$3,$4,$5,$6)',
      [family, name, relation, phone, collect, i + 1]);
  }

  // ---------------------------------------------------------- parent–teacher messages
  // [student, teacher, [who, minutes ago, text][]]; the parent has not read Hina's last reply yet.
  const threads: [string, string, ['p' | 't', number, string][]][] = [
    [ahmed, teacherOf.get(g9)!, [
      ['p', 3 * 1440 + 200, 'Assalam o Alaikum Ms Ayesha. Ahmed was unwell on Tuesday, so he missed the Physics practical. Can he do it another day?'],
      ['t', 3 * 1440 + 120, 'Walaikum Assalam. Of course, I hope he is better now. He can do it on Thursday in the 5th period.'],
      ['p', 3 * 1440 + 90, 'Thank you, he will be there.'],
      ['t', 1440 + 30, 'Ahmed did the practical today and did well. Please make sure he revises chapter 4 for the December test.'],
    ]],
    [bilal, teacherOf.get(g2)!, [
      ['p', 2 * 1440, 'Bilal has a peanut allergy. Could you please make sure he does not share snacks at the class party?'],
      ['t', 2 * 1440 - 60, 'Thank you for telling me. I have told the class and the canteen, and I will keep an eye on him.'],
      ['t', 45, 'The party went well and Bilal had a great time. He ate only the snacks you sent.'],
    ]],
  ];
  for (const [studentId, teacherId, msgs] of threads) {
    const conv = (await tx.query<{ id: string }>(
      `INSERT INTO conversations (school_id, student_id, teacher_id, last_message_at)
       VALUES ($1, $2, $3, now() - make_interval(mins => $4)) RETURNING id`,
      [school, studentId, teacherId, msgs[msgs.length - 1][1]],
    )).rows[0].id;
    for (const [who, ago, text] of msgs) {
      await tx.query(
        `INSERT INTO messages (conversation_id, sender_id, body, created_at) VALUES ($1, $2, $3, now() - make_interval(mins => $4))`,
        [conv, who === 'p' ? parent : teacherId, text, ago],
      );
    }
    // Both sides have read everything except the last message from the teacher.
    const lastAgo = msgs[msgs.length - 1][1];
    await tx.query(
      `INSERT INTO conversation_reads (conversation_id, user_id, last_read_at) VALUES
         ($1, $2, now() - make_interval(mins => $4 + 1)), ($1, $3, now() - make_interval(mins => $4))`,
      [conv, parent, teacherId, lastAgo],
    );
  }

  // ---------------------------------------------------------- timetable
  // Monday to Thursday: eight periods with a break after the third. Friday is shorter for Jumu'ah.
  const long: [string, string, string?][] = [
    ['08:00', '08:40'], ['08:40', '09:20'], ['09:20', '10:00'], ['10:00', '10:30', 'Break'],
    ['10:30', '11:10'], ['11:10', '11:50'], ['11:50', '12:30'], ['12:30', '13:10'],
  ];
  const short: [string, string, string?][] = [
    ['08:00', '08:35'], ['08:35', '09:10'], ['09:10', '09:45'], ['09:45', '10:05', 'Break'], ['10:05', '10:40'], ['10:40', '11:15'],
  ];
  for (const day of [1, 2, 3, 4, 5]) {
    for (const [i, [from, to, label]] of (day === 5 ? short : long).entries()) {
      await tx.query(
        'INSERT INTO timetable_bells (school_id, weekday, position, label, starts_at, ends_at, is_break) VALUES ($1,$2,$3,$4,$5,$6,$7)',
        [school, day, i + 1, label ?? null, from, to, !!label],
      );
    }
  }
  const saima = await user('saima@demo.school', 'Saima Anwar', 'teacher');
  const kamran = await user('kamran@demo.school', 'Kamran Ali', 'teacher');
  const bushra = await user('bushra@demo.school', 'Bushra Naz', 'teacher');
  const qari = await user('hafeez@demo.school', 'Qari Abdul Hafeez', 'teacher');
  const [ayesha, usman, hina] = teachers.map(([, t]) => t);
  // Subject -> [teacher, room] for each class. Rooms default to the class's own room.
  const lessons: Record<string, [string, string, string | null][]> = {
    [g9]: [['English', ayesha, null], ['Mathematics', saima, null], ['Physics', kamran, 'Science lab'], ['Chemistry', kamran, 'Science lab'],
      ['Urdu', bushra, null], ['Biology', kamran, 'Science lab'], ['Islamiyat', qari, null]],
    [g6]: [['Mathematics', saima, null], ['English', ayesha, null], ['Science', kamran, 'Science lab'], ['Urdu', bushra, null],
      ['Social Studies', usman, null], ['Islamiyat', qari, null], ['Computer', usman, 'Computer lab']],
    [g2]: [['English', hina, null], ['Mathematics', hina, null], ['Urdu', bushra, null], ['General Knowledge', hina, null],
      ['Islamiyat', qari, null], ['Art', hina, 'Art room'], ['Games', hina, 'Playground']],
  };
  const roomOf: Record<string, string> = { [g9]: 'Room 9', [g6]: 'Room 6', [g2]: 'Room 2' };
  for (const [c, list] of Object.entries(lessons)) {
    for (const t of new Set(list.map((l) => l[1]))) {
      await tx.query('INSERT INTO class_teachers (class_id, user_id) VALUES ($1,$2) ON CONFLICT DO NOTHING', [c, t]);
    }
  }
  // Fill each day greedily: every class takes the next subject in its (rotated) list whose teacher is free.
  for (const day of [1, 2, 3, 4, 5]) {
    const periods = (day === 5 ? short : long).flatMap((b, i) => (b[2] ? [] : [i + 1]));
    const queue = Object.fromEntries(Object.entries(lessons).map(([c, l], ci) => [c, [...l.slice((day + ci) % l.length), ...l.slice(0, (day + ci) % l.length)]]));
    for (const pos of periods) {
      const busy = new Set<string>();
      for (const c of [g9, g6, g2]) {
        const i = queue[c].findIndex(([, t]) => !busy.has(t));
        // Nobody free: a library period, which needs no subject teacher.
        const [[subject, t, room]] = i < 0 ? [['Library', null, 'Library']] : queue[c].splice(i, 1);
        if (t) busy.add(t);
        await tx.query(
          'INSERT INTO timetable_slots (school_id, class_id, weekday, position, subject, teacher_id, room, updated_by) VALUES ($1,$2,$3,$4,$5,$6,$7,$8)',
          [school, c, day, pos, subject, t, room ?? roomOf[c], admin],
        );
      }
    }
  }

  // ---------------------------------------------------------- help centre
  // The standard guides ship with the app; this is one of the school's own.
  await tx.query(
    `INSERT INTO help_guides (school_id, audience, topic, title, summary, steps) VALUES ($1, 'parent', 'School life', $2, $3, $4)`,
    [school, 'Our school uniform', 'What to wear each day, and where to buy it.', JSON.stringify([
      'Boys: white shirt, grey trousers and black shoes.',
      'Girls: white shirt, grey shalwar and white dupatta.',
      'Winter (November to February): navy sweater with the school badge.',
      'Buy the uniform at the school shop, open 8 to 10 am on school days.',
    ])],
  );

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
