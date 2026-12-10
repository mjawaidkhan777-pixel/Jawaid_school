# School Parent app (Flutter)

The parents' app for the school platform. One codebase for Android, iOS and the web.

| Sign in | Home | Child | Fees | Voucher |
|---|---|---|---|---|
| ![](../docs/screenshots/parent-app/01-login.png) | ![](../docs/screenshots/parent-app/02-home.png) | ![](../docs/screenshots/parent-app/04-child.png) | ![](../docs/screenshots/parent-app/07-fees.png) | ![](../docs/screenshots/parent-app/08-voucher.png) |

| Attendance | Student card | Alerts | Account |
|---|---|---|---|
| ![](../docs/screenshots/parent-app/05-child-attendance.png) | ![](../docs/screenshots/parent-app/06-child-card.png) | ![](../docs/screenshots/parent-app/09-alerts.png) | ![](../docs/screenshots/parent-app/10-account.png) |

| Homework | Class attendance | School calendar | Notice board |
|---|---|---|---|
| ![](../docs/screenshots/parent-app/11-homework.png) | ![](../docs/screenshots/parent-app/12-attendance.png) | ![](../docs/screenshots/parent-app/13-calendar.png) | ![](../docs/screenshots/parent-app/14-notices.png) |

Timetable: what is on now and next, then the week day by day (in English and Urdu)

| Timetable | In Urdu |
|---|---|
| ![](../docs/screenshots/parent-app/31-timetable.png) | ![](../docs/screenshots/parent-app/32-urdu-timetable.png) |

| A teacher is away: the cover teacher |
|---|
| ![](../docs/screenshots/parent-app/34-cover-teacher.png) |

| Results | Report card | Syllabus |
|---|---|---|
| ![](../docs/screenshots/parent-app/15-results.png) | ![](../docs/screenshots/parent-app/16-report-card.png) | ![](../docs/screenshots/parent-app/17-syllabus.png) |

| Report card: Download PDF | The PDF |
|---|---|
| ![](../docs/screenshots/parent-app/33-report-card-pdf.png) | ![](../docs/screenshots/19-report-card-pdf.png) |

| Messages | Talking to a teacher | Write to a teacher |
|---|---|---|
| ![](../docs/screenshots/parent-app/18-messages.png) | ![](../docs/screenshots/parent-app/19-chat.png) | ![](../docs/screenshots/parent-app/20-write-to-teacher.png) |

| Profile & health | Health notes | Emergency contacts |
|---|---|---|
| ![](../docs/screenshots/parent-app/21-profile.png) | ![](../docs/screenshots/parent-app/22-edit-health.png) | ![](../docs/screenshots/parent-app/23-emergency-contacts.png) |

Help & guides: search, short videos, step-by-step guides

| Help | Guide | Video playing |
|---|---|---|
| ![](../docs/screenshots/parent-app/24-help.png) | ![](../docs/screenshots/parent-app/25-guide.png) | ![](../docs/screenshots/parent-app/26-guide-video.png) |

In Urdu: the same app, right to left

| Sign in | Home | Report card | Guide |
|---|---|---|---|
| ![](../docs/screenshots/parent-app/27-urdu-login.png) | ![](../docs/screenshots/parent-app/28-urdu-home.png) | ![](../docs/screenshots/parent-app/29-urdu-report-card.png) | ![](../docs/screenshots/parent-app/30-urdu-guide.png) |

## Design

- **The school's own look.** The school's name, logo, motto and brand colour come from the server (`GET /api/auth/config`), so each school sees its own app. The colour is set in the admin settings; there is nothing to change in the app. It is cached, so the app still shows the right branding offline.
- **Each child has a colour** (by birth order: indigo, pink, amber, …), used for their avatar, their page header and their vouchers. Parents with several children can tell them apart at a glance.
- **Answer first.** Home shows what a parent checks every day: fees due (with the due date and sibling savings) and where each child is right now ("In school since 7:45", "On the bus"). Everything else is one tap away.
- **Few, big, plain actions.** Five tabs; buttons say what they do ("Pay Rs 29,500", "Block lost card"); preset top-up amounts; dangerous actions ask first.
- **Readable.** Plus Jakarta Sans (bundled, OFL), money in tabular figures, soft cards on a light background. Layouts are tested at 130% phone text size.
- **English or Urdu.** "English | اردو" on the sign-in screen and in Account switches the whole app at once, without losing the page you are on. Urdu is right to left, in Noto Naskh Arabic (bundled, OFL) drawn slightly larger, with no letter spacing so the letters stay joined. Names and numbers stay in Jakarta; amounts stay "Rs 1,500"; emails, passwords, phone numbers, marks and percentages stay left to right. The choice is kept on the phone and sent to the school, so alerts arrive in the same language.
- Design tokens live in `lib/ui/` (`tokens.dart`, `theme.dart`, `kit.dart`).

## What parents can do

- **Home:** every child with today's gate/bus status and canteen balance; total fees due and how much the sibling discount saves
- **Fees:** vouchers by month with the sibling-discount line; **pay everything in one payment** (or a single voucher); payment QR for paying at a bank
- **Child:** canteen wallet, top-up, recent purchases (offline sales and flags shown), gate and bus history
- **Wallet controls:** daily limit, PIN above an amount, block whole categories (e.g. soft drinks) or single items; shows allergy protection
- **Lost card:** block it instantly; it stops working at the gate, bus and canteen
- **Homework:** what is due, grouped by day ("Due today", "Due tomorrow", …), per child or all children; last week's work stays visible
- **Class attendance:** the year's attendance % with present / absent / late / leave counts, a month calendar coloured by day, and the days to note with the teacher's remarks
- **Results:** each child's latest result (grade, score, position in class) and earlier exams; the full report card shows every subject with a bar against the class average, the highest mark, teacher notes, the class teacher's remarks, attendance and how grades work; **Download PDF** opens the printed report card in the phone's PDF viewer to save, share (e.g. on WhatsApp) or print
- **Timetable:** on Home and on each child's page ("Now: Biology · until 9:20"). A card shows the lesson now with a progress bar and what is next, or when school starts, or that it is over and what the next school day begins with. Below, one tab per school day (swipe between them), opening on today: each period with its times, subject, teacher and room; breaks with their length; finished lessons fade; holidays from the school calendar are marked; when a teacher is away, the lesson shows the cover teacher ("Hina Saleem (cover teacher)")
- **Syllabus:** how much of each subject has been covered, the next topic, and every topic with the date it was taught
- **Profile & health:** allergies (one tap for common ones), conditions, medicines at school, blood group and family doctor, which the child's teachers see at once. Emergency contacts in calling order, shared by all the children, each marked whether they may collect the children from school. Official details (date of birth, B-Form, address) are shown and changed by the office
- **Messages:** write to any teacher of a child (class teacher first). One conversation per teacher and child, shared by both parents; unread badge on the tab; "Sent" / "Seen"; ready-made starts ("My child will be absent tomorrow."); new replies appear while the chat is open; a message alert opens the conversation
- **School calendar:** holidays, exams, events and parent–teacher meetings
- **Notice board:** school-wide and class notices, pinned ones first
- **Alerts:** attendance (gate and class register), homework, results, purchases, vouchers and payments
- **Help & guides:** search; short silent videos (play in the app, full screen if wanted) with numbered steps underneath; a "?" on Fees, Messages, Profile & health and the canteen rules opens the guide for that screen; "Was this helpful?" goes to the office. The school's own guides (uniform, bus routes, …) show here too
- **Account:** app language (English or Urdu), call or email the school office, change password, Help & guides, sign out

Security: the login token is kept in the phone's secure storage (Android Keystore / iOS Keychain); staff accounts are refused; signing out clears it.

## Run

Needs Flutter 3.50+ and the backend running (see the main README).

```bash
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000/api      # Android emulator, backend on your PC
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:3000/api
flutter test                                                           # 11 tests, no backend needed
```

For the web build, start the backend with `CORS_ORIGINS=http://localhost:<port>`.
To try payments before a gateway account exists, start the backend with `ALLOW_DEMO_PAYMENTS=true`;
the pay sheet then shows a "Demo: mark as paid" button. **Never enable this in production.**

## Release builds

```bash
flutter build appbundle --dart-define=API_BASE_URL=https://your-school-domain/api   # Google Play
flutter build ipa       --dart-define=API_BASE_URL=https://your-school-domain/api   # App Store (on a Mac)
flutter build web --no-web-resources-cdn --dart-define=API_BASE_URL=https://your-school-domain/api
```

Before publishing: set the app ID (`pk.school.parent_app`) to the school's own, add the school logo as the app icon, and sign the Android build with the school's key.

## Translations

Every piece of text on screen goes through `tr('English text', [args])` (`lib/l10n/l10n.dart`); the Urdu is in `lib/l10n/ur.dart`, keyed by the English. `test/l10n_test.dart` fails if any `tr(...)` text has no Urdu, or if a translation drops a `{0}` placeholder. To add a language, add its code to `Lang.supported` and a map like `ur.dart`.

## Not done yet

- Push notifications (Firebase): the backend already stores device tokens (`POST /api/me/devices`) and keeps an outbox of alerts; the app needs a Firebase project to register for them.
