# School Platform

A school management platform for parents, teachers, admins, the accounts office, the canteen and the gate.

**Status:** backend (API + database), the admin web portal, the Flutter parent app and the Flutter staff scanner app (gate, bus, canteen; works offline) are built. See [parent_app/README.md](parent_app/README.md) and [staff_app/README.md](staff_app/README.md).

| Dashboard | Family fee preview with sibling discount |
|---|---|
| ![Dashboard](docs/screenshots/1-dashboard.png) | ![Family](docs/screenshots/2-family-sibling-discount.png) |
| **Sibling discount settings** | **Fee voucher with payment QR** |
| ![Settings](docs/screenshots/3-sibling-discount-settings.png) | ![Voucher](docs/screenshots/4-fee-voucher.png) |

| **Exams: marking progress and publishing** | **Printable report card** |
|---|---|
| ![Exams](docs/screenshots/6-exams.png) | ![Report card](docs/screenshots/7-report-card.png) |
| **Classes & teachers** | **The school's own grading scale** |
| ![Classes and teachers](docs/screenshots/8-classes-teachers.png) | ![Grading scale](docs/screenshots/9-grading-scale.png) |
| **School calendar** | **Notice board** |
| ![School calendar](docs/screenshots/10-school-calendar.png) | ![Notice board](docs/screenshots/11-notice-board.png) |

**Timetable: bell times set once (a shorter Friday is fine), then each class's week; a teacher can never be in two classes at once**

| Class week (prints for the classroom wall) | Setting a lesson: busy teachers are greyed out |
|---|---|
| ![Timetable](docs/screenshots/16-timetable.png) | ![Lesson](docs/screenshots/17-timetable-lesson.png) |

**Report card as a PDF: parents download it from the app; the office downloads a whole class as one file**

<img src="docs/screenshots/19-report-card-pdf.png" width="480" alt="Report card PDF">

| Parent: what is on now, day by day | Teacher: lesson now and next on the home screen | Teacher: my week |
|---|---|---|
| ![](docs/screenshots/parent-app/31-timetable.png) | ![](docs/screenshots/staff-app/24-teacher-timetable-home.png) | ![](docs/screenshots/staff-app/25-my-timetable.png) |

**Cover for absent teachers: mark a teacher away, then give each lesson to a free teacher, or fill them all fairly in one click**

| Cover board (prints as a cover sheet) | Away for some periods only |
|---|---|
| ![Cover](docs/screenshots/20-cover.png) | ![Mark a teacher away](docs/screenshots/21-cover-away.png) |

| Teacher: a cover lesson | Teacher away: who covers each lesson | Teacher: "I will be away" | Parent: the cover teacher |
|---|---|---|---|
| ![](docs/screenshots/staff-app/26-cover-lesson.png) | ![](docs/screenshots/staff-app/27-away.png) | ![](docs/screenshots/staff-app/28-i-will-be-away.png) | ![](docs/screenshots/parent-app/34-cover-teacher.png) |

**Parent–teacher messages, read only for the office**

![Messages](docs/screenshots/12-messages.png)

**Student profile: details, health and emergency contacts**

![Student profile](docs/screenshots/13-student-profile.png)

**Help guides: short videos and step-by-step guides for every app**

| | |
|---|---|
| ![Help guides](docs/screenshots/14-help-guides.png) | ![Guide with its video](docs/screenshots/15-help-guide-video.png) |

**English or Urdu: the parent and staff apps switch to Urdu, right to left, with one tap**

| Parent: sign in | Parent: home | Report card | Staff: class register |
|---|---|---|---|
| ![](docs/screenshots/parent-app/27-urdu-login.png) | ![](docs/screenshots/parent-app/28-urdu-home.png) | ![](docs/screenshots/parent-app/29-urdu-report-card.png) | ![](docs/screenshots/staff-app/22-urdu-register.png) |

![Student ID card](docs/screenshots/5-student-id-card.png)

## What's built

| Module | Features |
|---|---|
| **Sibling discount** | Eldest pays full, every younger sibling 15% off by default. Adjustable: school-wide %, per sibling position (2nd/3rd/4th+), fixed amount instead of %, per-family override (staff/hardship) with reason, choose "eldest by age" or "highest fee pays full", which fee types it applies to, scholarship stacking (cap at max % or "greater of the two"), rounding. Policy changes are versioned by month, so bills already issued never change. Everything is audit-logged. |
| **Fee vouchers** | Monthly invoice generation (safe to re-run, never double-bills), numeric voucher numbers suited to banks and 1Bill, itemised lines showing each discount, QR on the voucher, partial payments, void with reason. |
| **Payments** | Signed (HMAC) gateway webhooks for Raast, 1Bill, JazzCash, Easypaisa and card; gateway retries are never double-counted; cash/cheque entry for the accounts office; parent notified on payment. |
| **QR student cards** | Ed25519-signed QR tokens that can't be forged; scanners verify offline using only the public key. Re-issuing a card revokes the old one. Parents can block a lost card from the app. Revocation list for offline scanners. Printable QR PNG. |
| **Attendance** | Gate, bus, library and exam scans; repeat scans within 2 minutes are ignored; parent notified ("Ahmed entered school at 7:52 AM"); student photo returned for staff to check. |
| **Wallet / canteen** | Parent top-up (credited only after the gateway confirms), daily spending limit, PIN above an amount, blocked categories and items, automatic allergy blocking from the student profile, retry-safe purchases, offline POS sync (records and flags problems instead of losing sales), parent notified on every purchase. |
| **Academics** | Class register pre-filled from gate scans, homework, notice board, school calendar. **Exams and report cards:** teachers add subject papers and enter marks in the Staff app (checks for over-the-total marks, half marks, absent); grades on the board scale (A1 from 80%, pass from 33% per subject), class position (shared on equal totals), class average and highest mark per subject, class teacher remarks and attendance on the card. The office publishes when marking is done; parents are alerted and marks lock until unpublished. **Syllabus:** topics per subject, ticked off as taught; parents see the progress. **Timetable:** the school's bell times day by day (shorter Fridays and Saturday half-days fit), each class's week with subject, teacher and room; a teacher can never be put in two classes at once, "copy a day" fills a week fast, and changing a bell time keeps every lesson in place. Parents see what their child has now and next and the week day by day (holidays from the school calendar are marked); teachers see their next lesson on the home screen and open the class from it; the office prints any class's or teacher's week and can tell a class's parents about a new timetable. **Cover:** a teacher is marked away (whole days, or only some periods) by the office or by the teacher in the Staff app; every lesson that needs cover is listed with the teachers free at that time, best first (fewest covers this week, then someone who teaches the subject or knows the class), and "fill fairly" shares them out with no more than two covers a teacher a day. A teacher can never be given two classes at once; if a cover teacher is then away too, their cover is dropped so the office can find someone else. Cover teachers are alerted (in Urdu if they chose it) and see the lesson in their timetable; the absent teacher sees who covers each lesson; parents see the cover teacher's name; the dashboard shows when lessons still need cover. |
| **Help centre** | 25 built-in guides for parents, teachers, the gate, the canteen and the office, written to match the screens word for word, with short silent screen recordings for the common tasks (pay fees, message a teacher, health notes, the register, homework, marks). A "?" on the busiest screens opens the right guide. The school can use its own video (YouTube, Vimeo, Drive), hide guides and add its own; "Was this helpful?" answers show the office what to improve. |
| **Urdu** | The parent and staff apps in English or Urdu, chosen on the sign-in screen or in Account (one tap in the staff app bar). Urdu turns the whole layout right to left and uses Noto Naskh Arabic, with English names and numbers kept in Plus Jakarta Sans; dates and times read the Urdu way (10 دسمبر، صبح 7:52); amounts stay "Rs 1,500"; emails, phone numbers, marks and percentages stay left to right. Alerts are written in English and Urdu (fees, payments, canteen, gate and bus scans with the right verb ending for a boy or a girl, register, homework, messages, results) and each person sees their own language; the standard help guides come in Urdu too. A test fails if any text on screen has no Urdu. The office portal stays in English. |
| **Security** | Role-based access (admin, accountant, teacher, parent, canteen, gate), parents only see their own children, scrypt-hashed passwords and PINs, multi-tenant (`school_id` on every table), audit log. |

## Admin portal

React + Vite web app for admin and accounts staff (`portal/`):

- **Dashboard:** students, attendance today, fees outstanding and collected, sibling discounts given, canteen sales
- **Families:** search; new admissions start with a guardian CNIC check so siblings land in the same family; per-family discount override; live fee preview for any month
- **Student profiles:** official details (name, date of birth, gender, B-Form number, address, previous school), health notes and the family's emergency contacts with who may collect the children; shows when a parent last changed something
- **Students & ID cards:** issue or replace cards (the old card stops working at once) and print them at standard ID-card size (CR80)
- **Fee vouchers:** generate a month's vouchers, filter by status, record cash/cheque payments, printable voucher with payment QR
- **Fee setup:** fee grid by class, which fee types get the sibling discount, classes
- **Sibling discount:** the full rule editor with a live 4-child example and history
- **Exams & results:** create exams, see marking progress class by class, publish results to parents (or unpublish to correct), and print report cards for a whole class (one A4 page each, with the school logo and signature lines) or download the whole class as one PDF
- **Classes & teachers:** who teaches each class and who is the class teacher (ticks and one radio button), add a teacher account, and a warning for any class without a class teacher
- **Timetable:** set the bell times once (day by day, with breaks), then click any period of a class to set the subject, teacher and room. Teachers busy in another class at that time are shown as busy, "Copy a day" fills the week fast, "By teacher" shows anyone's week, "Tell parents" sends the class an alert, and Print gives a clean page for the classroom wall
- **Cover:** day by day ("Today", or step to any day): who is away and why, each lesson that needs cover with a list of free teachers (best first), "Fill all fairly", and Print for a cover sheet for the staff room
- **Grading scale:** start from the Pakistani board scale (A1 from 80%, pass 33%) or set the school's own grades and pass mark; problems are shown while typing and a "Try it" box shows the grade for any score
- **School calendar:** holidays, exams, meetings and events by month; parents see them in their app
- **Notice board:** send a notice to the whole school or one class, pin important ones to the top, remove old ones
- **Messages:** every parent–teacher conversation, searchable, read only. The office can look into a concern without asking for screenshots; reading does not mark anything as read, and nothing can be edited or deleted
- **Help guides:** what the apps show under Help, by audience. Swap in your own video (for example in Urdu), hide a guide, write your own, and see which guides people found helpful
- **Canteen items** and the **audit log**

## Run it

Needs Node.js 22+ and PostgreSQL 14+.

```bash
cd backend
npm install
cp .env.example .env        # then fill secrets with:
npm run keys                # prints JWT_SECRET, PAYMENT_WEBHOOK_SECRET, CARD_SIGNING_KEY_B64
npm run seed                # demo school, users (password: Password123!), Khan family with 3 children
npm run dev                 # API on http://localhost:3000/api
npm test                    # 74 tests (needs a test DB, see TEST_DATABASE_URL in test/api.test.ts)

cd ../portal
npm install
npm run dev                 # portal on http://localhost:5173 (forwards /api to :3000)
npm run build               # production build in portal/dist, served by the backend at http://localhost:3000
```

Sign in with `admin@demo.school` / `Password123!`.

Money is stored in paisa (minor units): `1_000_000` = Rs 10,000.

## API overview

All routes are under `/api`.

| Area | Endpoints |
|---|---|
| Auth | `POST /auth/login`, `GET /auth/me`, `GET /auth/config`, `PUT /me/language` (`en` or `ur`; alerts and help guides also follow the app's `Accept-Language`) |
| Setup (admin) | `POST /users`, `POST /classes`, `POST /fee-types`, `PATCH /fee-types/:id`, `GET /fee-structures`, `PUT /fee-structures`, `POST /pos/items`, `GET /audit-log` |
| Dashboard | `GET /dashboard/summary` |
| Families | `GET /families`, `POST /families`, `GET /families/lookup?nationalId=`, `GET /families/:id`, `PUT /families/:id/sibling-discount` |
| Students | `GET /students`, `GET /students/:id`, `POST /students`, `PATCH /students/:id`, `POST /scholarships` |
| Discount policy | `GET /settings/sibling-discount`, `PUT /settings/sibling-discount` |
| Billing | `GET /billing/preview`, `POST /billing/generate`, `GET /invoices`, `GET /invoices/:id`, `GET /invoices/:id/qr.png`, `POST /invoices/:id/void` |
| Payments | `POST /payments/webhook/:provider`, `POST /payments/manual` |
| Cards | `POST /students/:id/cards`, `POST /cards/:id/revoke`, `GET /cards/:id/qr.png`, `GET /cards/public-key`, `GET /cards/revoked` |
| School branding | `GET /settings/school`, `PUT /settings/school` (name, short name, motto, brand colour, contact), `PUT /settings/school/logo`, `GET /schools/:id/logo` (public) |
| Student photos | `PUT /students/:id/photo`, `DELETE /students/:id/photo`, `GET /students/:id/photo` |
| Scans | `POST /scan`, `POST /scan/sync` (offline uploads), `GET /scanner/roster`, `GET /students/:id/scans` |
| Wallet / POS | `GET /wallets/:id`, `PUT /wallets/:id/controls`, `POST /wallets/:id/topups`, `GET /pos/items`, `POST /pos/purchase`, `POST /pos/sync` |
| Parent app | `GET /me/children`, `GET /me/invoices`, `POST /me/payments` (pay all), `GET /me/payments/:reference`, `GET /me/canteen-items`, `GET /me/notifications`, `POST /me/notifications/read`, `POST /me/devices`, `DELETE /me/devices/:token`, `POST /me/password` |
| Teachers & classes | `GET /users?role=`, `GET /classes/:id/teachers`, `PUT /classes/:id/teachers` (admin), `GET /class-teachers` (admin overview), `GET /teacher/classes` |
| Grading scale | `GET /settings/grading`, `PUT /settings/grading` (admin; `scale: null` returns to the board scale) |
| Class register | `GET /classes/:id/attendance?date=`, `PUT /classes/:id/attendance`, `GET /students/:id/attendance?month=` |
| Homework | `GET /classes/:id/homework`, `POST /classes/:id/homework`, `DELETE /homework/:id`, `GET /me/homework` |
| Notices | `GET /notices`, `POST /notices`, `PATCH /notices/:id` (pin, admin), `DELETE /notices/:id`, `GET /me/notices` |
| Exams & results | `GET /exams`, `POST /exams`, `GET /exams/:id/progress`, `POST /exams/:id/publish`, `POST /exams/:id/unpublish`, `DELETE /exams/:id`, `GET /classes/:id/exams/:examId`, `POST /classes/:id/exams/:examId/papers`, `DELETE /papers/:id`, `GET /papers/:id/marks`, `PUT /papers/:id/marks`, `PUT /exams/:id/remarks/:studentId` |
| Messages | `GET /messages/contacts`, `GET /messages/unread`, `GET /conversations?q=` (office sees all), `POST /conversations` (open or start), `GET /conversations/:id`, `POST /conversations/:id/messages` |
| Student profiles | `GET /students/:id/profile` (parents, office, the child's teachers), `PUT /students/:id/profile/details` (office), `PUT /students/:id/profile/health` and `PUT /students/:id/contacts` (office and parents), `GET /classes/:id/health` (teachers) |
| Help centre | `GET /help?audience=&all=` (each person sees their own role's guides), `POST /help/:key/feedback`, `PUT /help/builtin/:slug` (own video, hide), `POST /help/guides`, `PUT /help/guides/:id`, `DELETE /help/guides/:id` (office); videos at `/media/help/*.mp4` |
| Report cards | `GET /students/:id/report-cards`, `GET /students/:id/report-cards/:examId` (parents see published ones only); `POST /students/:id/report-cards/:examId/pdf-link` gives a 10-minute signed link to `GET /report-cards/pdf?token=` (A4 PDF, access re-checked on open); `GET /exams/:examId/classes/:classId/report-cards.pdf` (office, whole class) |
| Syllabus | `GET /classes/:id/syllabus`, `POST /classes/:id/syllabus`, `PATCH /syllabus/:id`, `DELETE /syllabus/:id`, `GET /students/:id/syllabus` |
| Timetable | `GET /timetable/bells`, `PUT /timetable/bells` (office), `GET /timetable/classes`, `GET /timetable/subjects`, `GET /classes/:id/timetable`, `PUT /classes/:id/timetable/:weekday/:period`, `DELETE /classes/:id/timetable/:weekday/:period`, `POST /classes/:id/timetable/copy-day`, `POST /classes/:id/timetable/notify`, `GET /teacher/timetable` (`?userId=` for the office; includes covers and absences), `GET /students/:id/timetable` (includes cover teachers) |
| Cover | `GET /cover?date=` (office: absences, lessons needing cover, free teachers), `GET /cover/summary`, `POST /cover/absences` (office, or a teacher for themselves), `DELETE /cover/absences/:id`, `PUT /cover/:date/:classId/:period`, `DELETE /cover/:date/:classId/:period`, `POST /cover/fill` |
| School calendar | `GET /calendar?from=&to=`, `POST /calendar` (admin), `DELETE /calendar/:id` |
| Demo only | `POST /dev/simulate-payment` (only when `ALLOW_DEMO_PAYMENTS=true`) |

## Project layout

```
backend/
  migrations/*.sql             database schema (001 init … 013 cover)
  src/domain/siblingDiscount.ts discount engine (pure, fully unit-tested)
  src/domain/billing.ts        invoices + payments
  src/domain/wallet.ts         wallet + canteen purchase rules
  src/domain/results.ts        grades, totals and class positions
  src/domain/cover.ts          who is free to cover, fair sharing (pure, unit-tested)
  src/domain/helpGuides.ts     the built-in help guides
  src/lib/cardToken.ts         QR card signing / verification
  src/lib/linkToken.ts         short-lived signed download links
  src/lib/reportCardPdf.ts     report card PDF (A4, same layout as the printed card)
  assets/fonts/*               fonts embedded in PDFs (OFL)
  src/routes/*                 HTTP API
  test/*                       unit + end-to-end tests
  media/help/*.mp4             help videos (screen recordings, about 30 seconds each)
portal/
  src/pages/*                  one file per screen
  src/lib/api.ts               API client
  src/styles.css               all styling (incl. print layouts for vouchers and ID cards)
docs/screenshots/              screenshots used in this README
```

## Not done yet (next phases)

- Real gateway adapters (Raast merchant QR / 1Bill / JazzCash / Easypaisa accounts are needed from the school's bank)
- Push worker delivering the `notifications` outbox via FCM, SMS or WhatsApp
- Push notifications through Firebase
- Student photo upload; bulk import of students from Excel
- Academics: transport GPS; HR and payroll
