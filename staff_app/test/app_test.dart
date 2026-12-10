import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:staff_app/api/api_client.dart';
import 'package:staff_app/app.dart';
import 'package:staff_app/core/session.dart';
import 'package:staff_app/core/station.dart';
import 'package:staff_app/core/storage.dart';
import 'package:staff_app/l10n/l10n.dart';

import 'fake_server.dart';

class Harness {
  Harness(this.server, this.station);
  final FakeServer server;
  final StaffStation station;
}

Future<Harness> startApp(WidgetTester tester, {String role = 'gate'}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final server = FakeServer()..role = role;
  final api = ApiClient(httpClient: server.client, baseUrl: 'http://test/api');
  final station = StaffStation(api: api, store: MemoryStore());
  await tester.pumpWidget(StaffApp(session: Session(api: api, store: MemoryStore()), station: station, autoTimers: false));
  await tester.pumpAndSettle();
  return Harness(server, station);
}

/// Crypto runs on real futures, so give it real time.
Future<void> settle(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  await tester.pumpAndSettle();
}

Future<void> signIn(WidgetTester tester, [String password = 'Password123!']) async {
  await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'staff@demo.school');
  await tester.enterText(find.widgetWithText(TextFormField, 'Password'), password);
  await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
  await settle(tester);
}

Future<void> scanCard(WidgetTester tester, String token) async {
  await tester.enterText(find.widgetWithText(TextField, 'Card code'), token);
  await tester.testTextInput.receiveAction(TextInputAction.go);
  await settle(tester);
  await settle(tester);
}

void main() {
  setUpAll(Cards.make);

  testWidgets('parents are turned away; a gate guard sees only attendance', (tester) async {
    final h = await startApp(tester, role: 'parent');
    await signIn(tester);
    expect(find.textContaining('Parents should use the School Parent app'), findsOneWidget);

    h.server.role = 'gate';
    await signIn(tester);
    expect(find.text('Hello, Rashid Ali'), findsOneWidget);
    expect(find.text('Gate & bus attendance'), findsOneWidget);
    expect(find.text('Canteen till'), findsNothing);
    expect(find.textContaining('2 student cards on this device'), findsOneWidget);
  });

  testWidgets('gate scans online: name and class, repeats, blocked and fake cards', (tester) async {
    final h = await startApp(tester);
    await signIn(tester);
    await tester.tap(find.text('Gate & bus attendance'));
    await tester.pumpAndSettle();

    await scanCard(tester, Cards.ahmed);
    expect(find.text('Ahmed Khan'), findsOneWidget);
    expect(find.text('Grade 9'), findsOneWidget);
    expect(find.text('OK'), findsOneWidget);
    expect(h.server.calls('POST', '/scan').single.body, contains('"location":"Main gate"'));

    await scanCard(tester, Cards.ahmed);
    expect(find.text('ALREADY SCANNED'), findsOneWidget);

    await scanCard(tester, Cards.lost);
    expect(find.text('This card has been blocked'), findsOneWidget);

    await scanCard(tester, 'hello');
    expect(find.text('Not a school card'), findsWidgets);
    expect(find.textContaining('This session: 1 recorded · 1 repeats · 2 refused'), findsOneWidget);
  });

  testWidgets('gate works offline with the downloaded list, then uploads', (tester) async {
    final h = await startApp(tester);
    await signIn(tester);
    await tester.tap(find.text('Gate & bus attendance'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Boarded bus'));
    await tester.pumpAndSettle();

    h.server.offline = true;
    await scanCard(tester, Cards.bilal);
    expect(find.text('SAVED OFFLINE'), findsOneWidget);
    expect(find.text('Bilal Khan'), findsOneWidget);
    expect(find.textContaining('Offline · 1 saved on this device'), findsOneWidget);

    await scanCard(tester, Cards.bilal);
    expect(find.text('ALREADY SCANNED'), findsOneWidget);
    await scanCard(tester, Cards.lost);
    expect(find.text('This card has been blocked'), findsOneWidget);
    await scanCard(tester, Cards.forged);
    expect(find.text('Not a genuine school card'), findsOneWidget);
    await scanCard(tester, Cards.fresh);
    expect(find.text('New card (name after sync)'), findsOneWidget);
    expect(h.station.pendingScans, hasLength(2));

    h.server.offline = false;
    await tester.tap(find.text('Sync now'));
    await settle(tester);
    expect(h.server.syncedScans.map((s) => s['kind']), ['bus_board', 'bus_board']);
    expect(h.server.syncedScans.first['occurredAt'], isNotNull);
    expect(h.station.pendingCount, 0);
    expect(h.station.problems.single.error, 'Card not recognised');
    expect(find.textContaining('Online · everything uploaded'), findsOneWidget);
  });

  testWidgets('canteen sale with PIN, then allergy and balance refusals', (tester) async {
    final h = await startApp(tester, role: 'canteen');
    await signIn(tester);
    expect(find.text('Gate & bus attendance'), findsNothing);
    await tester.tap(find.text('Canteen till'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sandwich'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Charge Rs 150'));
    await tester.pumpAndSettle();
    await scanCard(tester, Cards.bilal);
    expect(find.text('Student PIN'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'PIN'), '1111');
    await tester.tap(find.text('OK'));
    await settle(tester);
    expect(find.text('Wrong PIN, try again'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'PIN'), '4321');
    await tester.tap(find.text('OK'));
    await settle(tester);
    expect(find.text('Bilal Khan'), findsOneWidget);
    expect(find.text('Paid Rs 150 · balance Rs 50'), findsOneWidget);
    final ids = h.server.calls('POST', '/pos/purchase').map((r) => RegExp(r'"clientTxnId":"([^"]+)"').firstMatch(r.body)!.group(1)).toSet();
    expect(ids, hasLength(1), reason: 'PIN retries reuse the same sale id, so nothing is charged twice');
    await tester.tap(find.text('Next customer'));
    await tester.pumpAndSettle();
    expect(find.text('Tap items to add them'), findsOneWidget);

    await tester.tap(find.text('Peanut cookie'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Charge Rs 50'));
    await tester.pumpAndSettle();
    await scanCard(tester, Cards.bilal);
    expect(find.text('Allergy: this child must not have Peanut cookie'), findsOneWidget);
    await tester.tap(find.text('Back to order'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Remove one Peanut cookie'));
    await tester.tap(find.text('Juice'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Charge Rs 80'));
    await tester.pumpAndSettle();
    await scanCard(tester, Cards.bilal);
    expect(find.text('Not enough balance (balance Rs 50)'), findsOneWidget);
  });

  testWidgets('daily limit refusal says how much is left today', (tester) async {
    await startApp(tester, role: 'canteen');
    await signIn(tester);
    await tester.tap(find.text('Canteen till'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Party tray'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Charge Rs 600'));
    await tester.pumpAndSettle();
    await scanCard(tester, Cards.ahmed);
    expect(find.text('Daily spending limit reached (limit Rs 300, Rs 80 left today)'), findsOneWidget);
  });

  testWidgets('canteen offline: small sales saved, allergies and big sales refused', (tester) async {
    final h = await startApp(tester, role: 'canteen');
    await signIn(tester);
    await tester.tap(find.text('Canteen till'));
    await tester.pumpAndSettle();
    h.server.offline = true;

    await tester.tap(find.text('Peanut cookie'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Charge Rs 50'));
    await tester.pumpAndSettle();
    await scanCard(tester, Cards.bilal);
    expect(find.text('Allergy: Bilal Khan must not have Peanut cookie'), findsOneWidget);
    await tester.tap(find.text('Back to order'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Party tray'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Charge Rs 600'));
    await tester.pumpAndSettle();
    await scanCard(tester, Cards.ahmed);
    expect(find.text('No internet: sales above Rs 500 need a connection'), findsOneWidget);
    await tester.tap(find.text('Back to order'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Juice'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Charge Rs 80'));
    await tester.pumpAndSettle();
    await scanCard(tester, Cards.ahmed);
    expect(find.text('Rs 80 saved · balance is checked when back online'), findsOneWidget);
    await tester.tap(find.text('Next customer'));
    await tester.pumpAndSettle();

    h.server.offline = false;
    await h.station.sync();
    await tester.pumpAndSettle();
    expect(h.server.syncedSales.single['items'], [{'itemId': 'i-juice', 'qty': 1}]);
    expect(h.station.problems.single.error, 'Recorded, but flagged: Not enough balance');
  });

  testWidgets('cannot sign out while records are waiting to upload', (tester) async {
    final h = await startApp(tester);
    await signIn(tester);
    h.server.offline = true;
    await h.station.scan(Cards.ahmed, 'gate_in');
    await tester.tap(find.byTooltip('This device'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Upload the 1 saved records before signing out.'), findsOneWidget);

    h.server.offline = false;
    await tester.tap(find.text('Upload 1'));
    await settle(tester);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Gate, bus and canteen scanner'), findsOneWidget);
  });

  testWidgets('teacher takes the register, pre-filled from the gate', (tester) async {
    final h = await startApp(tester, role: 'teacher');
    await signIn(tester);
    expect(find.text('My classes'), findsOneWidget);
    expect(find.textContaining('register not taken'), findsOneWidget);

    await tester.tap(find.text('Grade 9'));
    await settle(tester);
    expect(find.textContaining('1 child scanned in at the gate'), findsOneWidget);
    expect(find.text('Mark 2 more to save'), findsOneWidget);

    // Zainab is absent; everyone else present.
    final zainab = find.ancestor(of: find.text('Zainab Noor'), matching: find.byType(Padding)).first;
    await tester.ensureVisible(find.descendant(of: zainab, matching: find.text('Absent')));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: zainab, matching: find.text('Absent')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Mark the other 1 present'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark the other 1 present'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save register'));
    await settle(tester);

    final records = {for (final r in h.server.savedRegister!['records'] as List) (r as Map)['studentId']: r['status']};
    expect(records, {'s1': 'present', 's2': 'present', 's3': 'absent'});
    expect(find.text('Register saved. 1 family was told.'), findsOneWidget);
  });

  testWidgets('teacher sees the lesson now and their week', (tester) async {
    await startApp(tester, role: 'teacher');
    await signIn(tester);
    expect(find.text('Now: Grade 9'), findsOneWidget);
    expect(find.text('English until 9:20 · Next: Grade 6 at 9:50'), findsOneWidget);

    await tester.tap(find.text('Now: Grade 9'));
    await settle(tester);
    expect(find.text('Today · 2 lessons · 8:00 – 10:30'), findsOneWidget);
    expect(find.text('Now'), findsOneWidget);
    expect(find.text('Free'), findsOneWidget);
    expect(find.text('Break'), findsOneWidget);
    // A lesson opens its class.
    await tester.tap(find.text('Grade 9'));
    await settle(tester);
    expect(find.text('Register'), findsWidgets);
  });

  testWidgets('teacher sees cover lessons and tells the office they will be away', (tester) async {
    final h = await startApp(tester, role: 'teacher');
    await signIn(tester);
    await tester.tap(find.text('Now: Grade 9'));
    await settle(tester);

    // Monday: away for period 1 with Saima covering, and covering Kamran's lesson in period 2.
    await tester.tap(find.text('Mon'));
    await settle(tester);
    expect(find.text('You are away'), findsOneWidget);
    expect(find.text('Period 1 · Doctor'), findsOneWidget);
    expect(find.text('Saima Anwar is covering'), findsOneWidget);
    expect(find.text('Cover for Kamran Ali · Maths'), findsOneWidget);
    expect(find.text('Cover'), findsOneWidget);
    expect(find.text('Monday · 1 lesson · 8:00 – 10:30'), findsOneWidget);

    await tester.tap(find.text('I will be away'));
    await settle(tester);
    await tester.tap(find.text('Next school day'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Family wedding');
    await tester.tap(find.text('Tell the office'));
    await settle(tester);
    // Tuesday 8 Dec is today, so the next school day is Monday 14 Dec.
    expect(h.server.reportedAway, {'startsOn': '2026-12-14', 'endsOn': '2026-12-14', 'reason': 'Family wedding'});
    expect(find.text('The office has been told and will arrange cover for 2 lessons.'), findsOneWidget);
  });

  testWidgets('teacher sets homework and sends a class notice', (tester) async {
    final h = await startApp(tester, role: 'teacher');
    await signIn(tester);
    await tester.tap(find.text('Grade 9'));
    await settle(tester);

    await tester.tap(find.text('Homework'));
    await settle(tester);
    await tester.tap(find.text('Set homework'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mathematics'));
    await tester.enterText(find.widgetWithText(TextField, 'What to do'), 'Exercise 4.2');
    await tester.tap(find.textContaining('Send to parents'));
    await settle(tester);
    expect(h.server.postedHomework, containsPair('subject', 'Mathematics'));
    expect(h.server.postedHomework, containsPair('title', 'Exercise 4.2'));
    expect(find.text('Homework set. Parents have been told.'), findsOneWidget);
    await settle(tester);
    expect(find.text('Exercise 4.2'), findsOneWidget);

    await tester.tap(find.byTooltip('Send a notice to parents'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Title'), 'Museum trip');
    await tester.enterText(find.widgetWithText(TextField, 'Message'), 'Friday, bring a packed lunch.');
    await tester.tap(find.text('Send notice'));
    await settle(tester);
    expect(h.server.postedNotice, {'classId': 'g9', 'title': 'Museum trip', 'body': 'Friday, bring a packed lunch.'});
  });

  testWidgets('teacher enters exam marks with checks', (tester) async {
    final h = await startApp(tester, role: 'teacher');
    await signIn(tester);
    await tester.tap(find.text('Grade 9'));
    await settle(tester);
    await tester.tap(find.text('Marks'));
    await settle(tester);

    // The exam still being marked is chosen; the published one is locked.
    expect(find.text('December test'), findsOneWidget);
    expect(find.text('1 of 3 marks entered.'), findsOneWidget);
    expect(find.text('1 of 3 marked'), findsOneWidget);

    await tester.tap(find.text('Enter marks'));
    await settle(tester);
    expect(find.text('English · Grade 9'), findsOneWidget);
    expect(find.text('Save marks · 1 of 3 entered'), findsOneWidget);

    await tester.enterText(find.bySemanticsLabel('Bilal Shah marks'), '30');
    await tester.pump();
    expect(find.text('More than 25'), findsOneWidget);
    await tester.tap(find.textContaining('Save marks'));
    await settle(tester);
    expect(h.server.savedMarks, isNull); // refused until fixed

    await tester.enterText(find.bySemanticsLabel('Bilal Shah marks'), '18.5');
    await tester.tap(find.text('Absent').last); // Zainab missed the paper
    await tester.pump();
    expect(find.text('Save marks · 3 of 3 entered'), findsOneWidget);
    await tester.tap(find.textContaining('Save marks'));
    await settle(tester);
    expect(h.server.savedMarks!['marks'], [
      {'studentId': 's1', 'obtained': 22.0, 'absent': false},
      {'studentId': 's2', 'obtained': 18.5, 'absent': false},
      {'studentId': 's3', 'obtained': null, 'absent': true},
    ]);
    expect(find.text('English marks saved.'), findsOneWidget);
    expect(find.text('All 3 marked'), findsOneWidget);
  });

  testWidgets('teacher ticks off syllabus topics', (tester) async {
    final h = await startApp(tester, role: 'teacher');
    await signIn(tester);
    await tester.tap(find.text('Grade 9'));
    await settle(tester);
    await tester.tap(find.text('Syllabus'));
    await settle(tester);
    expect(find.text('1 of 2 topics taught'), findsOneWidget);
    await tester.tap(find.text('Physics'));
    await settle(tester);
    await tester.tap(find.text('Dynamics'));
    await settle(tester);
    expect(h.server.topicDone['t2'], isTrue);
    expect(find.text('2 of 2 topics taught'), findsOneWidget);
  });

  testWidgets("teacher reads a parent's message and replies with one tap", (tester) async {
    final h = await startApp(tester, role: 'teacher');
    await signIn(tester);
    expect(find.text('Messages · 1 new'), findsOneWidget);
    await tester.tap(find.text('Messages · 1 new'));
    await settle(tester);
    expect(find.text('Imran Khan · Grade 9'), findsOneWidget);

    await tester.tap(find.text('Ahmed Khan'));
    await settle(tester);
    expect(find.text('Ahmed was unwell on Tuesday. Can he do the practical later?'), findsOneWidget);
    expect(find.text('Imran Khan (father) · Grade 9'), findsOneWidget);
    await tester.tap(find.text('Thank you, noted.'));
    await settle(tester);
    expect(h.server.sentMessages.single['body'], 'Thank you, noted.');
    expect(find.text('Sent'), findsOneWidget);

    // Back home, nothing is waiting any more.
    await tester.tap(find.byType(BackButton));
    await settle(tester);
    expect(find.text('You: Thank you, noted.'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await settle(tester);
    expect(find.text('Messages'), findsOneWidget);
  });

  testWidgets('teacher finds a student and writes to the family', (tester) async {
    final h = await startApp(tester, role: 'teacher');
    await signIn(tester);
    await tester.tap(find.text('Messages · 1 new'));
    await settle(tester);
    await tester.tap(find.text('Message a family'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'noor');
    await tester.pumpAndSettle();
    expect(find.text('Ahmed Khan'), findsNothing);
    await tester.tap(find.text('Zainab Noor'));
    await settle(tester);
    expect(h.server.openedFor, ['s3']);
    expect(find.text("Write to Zainab's family"), findsOneWidget);
    expect(find.text('Your message goes to Imran Khan (father).'), findsOneWidget);
  });

  testWidgets('teacher sees the class health notes and a child\'s emergency contacts', (tester) async {
    await startApp(tester, role: 'teacher');
    await signIn(tester);
    await tester.tap(find.text('Grade 9'));
    await settle(tester);
    await tester.tap(find.byTooltip('Health notes'));
    await settle(tester);
    expect(find.text('1 child needs care. Tap a name for their emergency contacts.'), findsOneWidget);
    expect(find.text('Peanuts'), findsOneWidget);
    await tester.tap(find.text('Zainab Noor'));
    await settle(tester);
    expect(find.text('Allergic to peanuts'), findsOneWidget);
    expect(find.text('Mild asthma'), findsWidgets);
    expect(find.byTooltip('Call Sadia Noor'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Only Sadia Noor may take Zainab home.'),
      200,
      scrollable: find.ancestor(of: find.text('Allergic to peanuts'), matching: find.byType(Scrollable)).first,
    );
    expect(find.text('Only Sadia Noor may take Zainab home.'), findsOneWidget);

    // From the register too: tap a child's name.
    Navigator.of(tester.element(find.text('Allergic to peanuts'))).pop();
    await settle(tester);
    await tester.tap(find.byType(BackButton));
    await settle(tester);
    await tester.ensureVisible(find.text('Zainab Noor'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zainab Noor'));
    await settle(tester);
    expect(find.text('Allergic to peanuts'), findsOneWidget);
  });

  testWidgets('help: a gate guard sees only their guides, and the gate screen has its own', (tester) async {
    final h = await startApp(tester);
    await signIn(tester);
    await tester.tap(find.byTooltip('Help & guides'));
    await settle(tester);
    expect(find.text('Scan students at the gate or on the bus'), findsOneWidget);
    expect(find.text('Take the class register'), findsNothing); // not a teacher
    expect(find.text('Sell at the canteen till'), findsNothing);
    expect(find.text('Pay school fees'), findsNothing); // parents' guides never show here
    await tester.tap(find.byType(BackButton));
    await settle(tester);

    await tester.tap(find.text('Gate & bus attendance'));
    await settle(tester);
    await tester.tap(find.byTooltip('Help'));
    await settle(tester);
    expect(find.text('Hold the card up to the camera.'), findsOneWidget);
    await tester.tap(find.text('Yes'));
    await settle(tester);
    expect(find.text('Thank you! Glad it helped.'), findsOneWidget);
    expect(h.server.helpAnswers, [true]);
  });

  testWidgets('help: a teacher sees the register guide with its video', (tester) async {
    await startApp(tester, role: 'teacher');
    await signIn(tester);
    await tester.tap(find.byTooltip('Help & guides'));
    await settle(tester);
    expect(find.text('Classes'), findsOneWidget);
    expect(find.text('Scan students at the gate or on the bus'), findsOneWidget); // teachers scan too
    await tester.enterText(find.byType(TextField), 'register');
    await tester.pumpAndSettle();
    expect(find.text('Scan students at the gate or on the bus'), findsNothing);
    await tester.tap(find.text('Take the class register'));
    await settle(tester);
    expect(find.text('Watch the video'), findsOneWidget);
    expect(find.text('Tap Save register.'), findsOneWidget);
  });

  testWidgets('language: a teacher switches to Urdu and takes the register in Urdu', (tester) async {
    addTearDown(() => Lang.code = 'en');
    final h = await startApp(tester, role: 'teacher');
    await tester.tap(find.text('اردو')); // on the sign-in screen
    await tester.pumpAndSettle();
    expect(find.text('اسکول اسٹاف'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'ای میل'), 'staff@demo.school');
    await tester.enterText(find.widgetWithText(TextFormField, 'پاس ورڈ'), 'Password123!');
    await tester.tap(find.widgetWithText(FilledButton, 'سائن اِن'));
    await settle(tester);
    expect(h.server.language, 'ur'); // sent once signed in
    expect(find.text('میری کلاسیں'), findsOneWidget);
    expect(Directionality.of(tester.element(find.text('میری کلاسیں'))), TextDirection.rtl);

    await tester.tap(find.text('Grade 9'));
    await settle(tester);
    expect(find.textContaining('1 بچہ گیٹ پر اسکین ہو چکا ہے'), findsOneWidget);
    expect(find.text('باقی 2 کو حاضر لگائیں'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await settle(tester);

    // One tap in the app bar goes back to English.
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('My classes'), findsOneWidget);
    expect(h.server.language, 'en');
  });
}
