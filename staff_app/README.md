# School Staff app (Flutter)

The app for school staff: the gate, the school bus and the canteen scan the QR code on the
student ID card, and teachers take the class register, set homework and send notices. One codebase for Android phones and tablets, iPhone/iPad and the web.

| Gate | Gate, no internet | Canteen: allergy | Canteen: daily limit | Canteen: paid |
|---|---|---|---|---|
| ![](../docs/screenshots/staff-app/1-gate.png) | ![](../docs/screenshots/staff-app/2-gate-offline.png) | ![](../docs/screenshots/staff-app/3-till-allergy.png) | ![](../docs/screenshots/staff-app/4-till-limit.png) | ![](../docs/screenshots/staff-app/5-till-paid.png) |

| Teacher: my classes | Register (filled from gate scans) | Register saved | Set homework |
|---|---|---|---|
| ![](../docs/screenshots/staff-app/6-teacher-home.png) | ![](../docs/screenshots/staff-app/7-register.png) | ![](../docs/screenshots/staff-app/8-register-saved.png) | ![](../docs/screenshots/staff-app/9-set-homework.png) |

| Teacher: lesson now and next | My timetable |
|---|---|
| ![](../docs/screenshots/staff-app/24-teacher-timetable-home.png) | ![](../docs/screenshots/staff-app/25-my-timetable.png) |

| A cover lesson | Away: who covers each lesson | "I will be away" |
|---|---|---|
| ![](../docs/screenshots/staff-app/26-cover-lesson.png) | ![](../docs/screenshots/staff-app/27-away.png) | ![](../docs/screenshots/staff-app/28-i-will-be-away.png) |

| Exam marks | Entering marks | Syllabus |
|---|---|---|
| ![](../docs/screenshots/staff-app/10-marks.png) | ![](../docs/screenshots/staff-app/11-enter-marks.png) | ![](../docs/screenshots/staff-app/12-syllabus.png) |

| Home: new messages | Messages | Chat with quick replies |
|---|---|---|
| ![](../docs/screenshots/staff-app/13-messages-home.png) | ![](../docs/screenshots/staff-app/14-messages.png) | ![](../docs/screenshots/staff-app/15-chat-quick-replies.png) |

| Class health notes | A child's profile |
|---|---|
| ![](../docs/screenshots/staff-app/16-class-health.png) | ![](../docs/screenshots/staff-app/17-student-profile.png) |

Help & guides

| Guides for this person | A guide | Its video |
|---|---|---|
| ![](../docs/screenshots/staff-app/18-help.png) | ![](../docs/screenshots/staff-app/19-guide.png) | ![](../docs/screenshots/staff-app/20-guide-video.png) |

In Urdu (one tap on "اردو" in the app bar or on the sign-in screen)

| Home | Class register | Guide |
|---|---|---|
| ![](../docs/screenshots/staff-app/21-urdu-home.png) | ![](../docs/screenshots/staff-app/22-urdu-register.png) | ![](../docs/screenshots/staff-app/23-urdu-guide.png) |

## What it does

**Teaching** (teachers, admin)
- "My classes" on the home screen: each class with its size and whether today's register is done (and how many are absent)
- **Register:** one row per child with Present / Late / Absent / Leave and an optional note. Children who scanned in at the gate are already marked present, so the teacher only checks the rest; "Mark the other N present" does the common case in one tap. Past days can be opened and corrected; holidays are shown
- Saving tells the parents of every child newly marked absent, late or on leave
- **My timetable:** the home screen says what the teacher is teaching now and where they go next ("Next: Grade 6 at 10:30 · English · Room 6"). Tapping it opens the week, one tab per school day with each lesson's class, subject and room, free periods and breaks; tapping a lesson opens that class (register, homework, marks)
- **Cover:** lessons the teacher covers for an absent colleague show in their week and on the home screen, marked "Cover for Kamran Ali". **I will be away** (top of My timetable) tells the office about today, the next school day or several days, with an optional reason; the office arranges cover. On days away the week shows each lesson crossed out with who is covering it, and an absence the teacher reported can be cancelled
- **Homework:** pick a subject, write what to do, choose the due day ("Next school day", a weekday or any date). Parents of the class are told straight away. Teachers can remove their own homework
- **Notice to parents:** a short notice to every family in the class
- **Marks:** pick the exam, add each subject paper (e.g. English out of 100), then type the marks in one list per paper. The app refuses marks above the total and anything that is not a whole or half mark, and has an "Absent" button. A progress bar per subject shows how many are marked; the class list shows each student's percentage, grade and position. Once the office publishes the results, marks are locked
- **Report card remarks:** the class teacher taps a student to write the remark that appears on the report card
- **Syllabus:** add topics per subject (one after another) and tick them off as they are taught; parents see the progress
- **Health & emergency contacts:** a "Health notes" button on each class lists every child with allergies, conditions or medicines (for trips and sports day). Tapping a child's name in the register opens their profile: a red allergy warning, health notes, and who to call, with a call button and who may collect the child
- **Messages:** the home screen shows how many parents are waiting for a reply. Teachers read and answer parents, or find any student in their classes (search by child or parent) and write to the family. One-tap quick replies ("Thank you, noted.", "I will check and get back to you."). Replies close if the teacher stops teaching the class; the history stays
- **Help & guides:** the "?" on the home screen lists the guides for what this person does (teachers, gate staff and the canteen each see their own), with search, short silent videos that play in the app or full screen, and numbered steps. The gate, the canteen till, a class and Messages each have a "?" for their own guide

**Gate & bus** (gate staff, teachers, admin)
- Arrived / Left / Boarded bus / Got off bus, with the scanner's place (e.g. "Main gate", "Bus 4")
- Big green / amber / red result with the child's name and class, so staff can check the card belongs to the child
- Repeat scans within 2 minutes are counted once; blocked (lost) cards and fake cards are refused
- Parents get the alert straight away in the School Parent app

**Canteen till** (canteen staff, admin)
- Menu by category, cart, "Charge"; the child scans their card
- The server checks the parent's rules on every sale: blocked items or categories, allergies, daily limit, balance, and the PIN above an amount (the child types it; retries never charge twice)

**Works without internet**
- Cards are checked on the device: each QR code carries an Ed25519 signature. The device holds only the school's public key, so it can check cards but can never make one
- The device keeps the card list (names, classes, allergies), the blocked-card list and the menu
- Offline scans and sales are saved and uploaded automatically when the connection returns (or press "Sync now"). They keep their real time, and uploading twice never doubles anything
- Offline canteen sales are still refused for allergies and blocked cards, and are capped at Rs 500 each, because the balance can't be checked offline. Anything the server flags later is listed under "This device → Needs checking"
- Staff cannot sign out while records are still waiting to upload

**English or Urdu:** "English | اردو" on the sign-in screen, and a one-tap switch in the home screen's app bar. Urdu turns the layout right to left (Noto Naskh Arabic, bundled, OFL); card codes, marks and PINs stay left to right. Subject and exam names are the school's own and are not translated. The help guides follow the app's language. Text lives in `lib/l10n/ur.dart`; `test/l10n_test.dart` fails if any text on screen has no Urdu.

**Reading cards:** the phone camera, a USB/Bluetooth handheld scanner (these type the code and press Enter, which is the fastest option at a busy gate), or typing the code.

## Run

```bash
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000/api       # Android emulator, backend on your PC
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:3000/api
flutter test                                                            # 13 tests, no backend needed
```

Demo logins (password `Password123!`): `gate@demo.school`, `canteen@demo.school`, `admin@demo.school` (both modes), `teacher@demo.school` (Grade 9 teacher; also `usman@` Grade 6 and `hina@` Grade 2).

For the web build: `flutter build web --no-web-resources-cdn ...` and start the backend with `CORS_ORIGINS=http://localhost:<port>`.

## Release

```bash
flutter build apk --release --dart-define=API_BASE_URL=https://your-school-domain/api   # install directly on school devices
flutter build ipa           --dart-define=API_BASE_URL=https://your-school-domain/api   # on a Mac
```

Camera permission is already declared for Android and iOS.
