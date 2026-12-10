import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:parent_app/api/api_client.dart';
import 'package:parent_app/api/parent_repository.dart';
import 'package:parent_app/app.dart';
import 'package:parent_app/l10n/l10n.dart';
import 'package:parent_app/state/session.dart';
import 'package:parent_app/widgets/common.dart';

import 'fake_server.dart';

Future<FakeServer> startApp(
  WidgetTester tester, {
  bool signedIn = false,
}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  final server = FakeServer();
  final api = ApiClient(httpClient: server.client, baseUrl: 'http://test/api');
  final store = MemoryTokenStore();
  if (signedIn) {
    store.data['token'] = 'tok';
    store.data['user'] = '{"id":"u1","name":"Imran Khan","role":"parent"}';
  }
  await tester.pumpWidget(
    ParentApp(
      session: Session(api: api, store: store),
      repo: ParentRepository(api),
    ),
  );
  await tester.pumpAndSettle();
  return server;
}

Future<void> signIn(WidgetTester tester, String password) async {
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Email'),
    'parent@demo.school',
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Password'),
    password,
  );
  await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('wrong password shows the server message', (tester) async {
    await startApp(tester);
    await signIn(tester, 'nope');
    expect(find.text('Invalid email or password'), findsOneWidget);
    expect(find.text('Parent sign in'), findsOneWidget);
  });

  testWidgets('staff accounts are turned away', (tester) async {
    final server = await startApp(tester);
    server.role = 'accountant';
    await signIn(tester, 'Password123!');
    expect(find.textContaining('This app is for parents'), findsOneWidget);
  });

  testWidgets('sign in shows children, attendance, wallet and fees due', (
    tester,
  ) async {
    await startApp(tester);
    await signIn(tester, 'Password123!');
    expect(find.text('Imran'), findsOneWidget); // greeting
    expect(
      find.text('Demo School'),
      findsWidgets,
    ); // branding from /auth/config
    expect(find.text('Rs 18,500'), findsOneWidget);
    expect(
      find.textContaining('Sibling discount saves you', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('Pay Rs 18,500'), findsOneWidget);
    expect(find.text('Ahmed Khan'), findsOneWidget);
    expect(find.textContaining('In school since'), findsOneWidget); // Ahmed
    expect(find.text('Not arrived yet'), findsOneWidget); // Sara
    expect(
      find.textContaining('Canteen Rs 500', findRichText: true),
      findsOneWidget,
    ); // Ahmed's wallet
  });

  testWidgets('pay all fees in one payment (demo)', (tester) async {
    final server = await startApp(tester, signedIn: true);
    await tester.tap(find.text('Fees').last);
    await tester.pumpAndSettle();
    expect(find.text('2nd child · saves Rs 1,500'), findsOneWidget);

    await tester.tap(find.text('Pay all in one payment'));
    await tester.pumpAndSettle();
    expect(find.text('Ref. BAT-ABCDEF123456'), findsOneWidget);
    expect(find.text('2 vouchers'), findsOneWidget);

    await tester.tap(find.text('Demo: mark as paid'));
    await tester.pumpAndSettle();
    expect(server.calls('POST', '/dev/simulate-payment'), hasLength(1));
    expect(find.text('Payment received. Thank you!'), findsOneWidget);
    expect(find.text('Nothing to pay. All vouchers are paid.'), findsOneWidget);
  });

  testWidgets('parent sets a daily limit and blocks soft drinks', (
    tester,
  ) async {
    final server = await startApp(tester, signedIn: true);
    await tester.tap(find.text('Sara Khan'));
    await tester.pumpAndSettle();
    expect(find.text('1× Juice'), findsOneWidget);

    await tester.tap(find.text('Rules'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Daily spending limit'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Limit per day'),
      '250',
    );
    await tester.tap(find.text('Soft drinks'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save rules'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save rules'));
    await tester.pumpAndSettle();

    expect(server.lastControls, {
      'blockedCategories': ['soft_drinks'],
      'blockedItemIds': <String>[],
      'dailyLimitMinor': 25000,
    });
    expect(find.text('Canteen rules saved.'), findsOneWidget);
  });

  testWidgets('blocking a lost card asks first, then blocks it', (
    tester,
  ) async {
    final server = await startApp(tester, signedIn: true);
    await tester.tap(find.text('Sara Khan'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Block lost card'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Block lost card'));
    await tester.pumpAndSettle();
    expect(find.text("Block Sara's card?"), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Block card'));
    await tester.pumpAndSettle();
    expect(server.cardBlocked, isTrue);
    expect(find.text('BLOCKED'), findsOneWidget);
    expect(find.text('Block lost card'), findsNothing);
  });

  testWidgets('sign out returns to the login screen', (tester) async {
    await startApp(tester, signedIn: true);
    await tester.tap(find.text('Account').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Sign out'), 200);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Parent sign in'), findsOneWidget);
  });

  testWidgets('main screens fit with large phone text (130%)', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await startApp(tester, signedIn: true);
    for (final tab in ['Fees', 'Messages', 'Alerts', 'Account', 'Home']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(find.text('Sara Khan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sara Khan'));
    await tester.pumpAndSettle();
    // Layout overflows are reported as test exceptions, so reaching here is the check.
    expect(find.text('Canteen balance'), findsOneWidget);
  });

  testWidgets('home shows homework due and the pinned notice', (tester) async {
    await startApp(tester, signedIn: true);
    expect(find.text('Exercise 4.2, Q1–Q10'), findsOneWidget);
    expect(
      find.text('Old essay'),
      findsNothing,
    ); // past homework stays off home
    await tester.ensureVisible(find.text('Winter vacation'));
    expect(find.text('Winter vacation'), findsOneWidget);
    expect(find.text('Sports day'), findsOneWidget);
  });

  testWidgets('homework screen groups by due day and filters by child', (
    tester,
  ) async {
    await startApp(tester, signedIn: true);
    await tester.ensureVisible(find.text('Homework').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Homework').first);
    await tester.pumpAndSettle();
    expect(find.text('Due today'), findsOneWidget);
    expect(find.text('Due tomorrow'), findsOneWidget);
    expect(find.text('Earlier'), findsOneWidget);

    await tester.tap(find.text('Ahmed'));
    await tester.pumpAndSettle();
    expect(find.text('Exercise 4.2, Q1–Q10'), findsOneWidget);
    expect(find.text('Label the parts of a plant cell'), findsNothing);
  });

  testWidgets('attendance shows the year and the days to note', (tester) async {
    await startApp(tester, signedIn: true);
    await tester.ensureVisible(find.text('Attendance').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Attendance').first);
    await tester.pumpAndSettle();
    expect(find.text('95%'), findsOneWidget);
    expect(find.text('In class 19 of 20 days'), findsOneWidget);
    await tester.ensureVisible(find.text('Fever'));
    expect(find.text('Fever'), findsOneWidget);
    expect(find.text('Absent'), findsWidgets);
  });

  testWidgets('academic screens fit with large phone text (130%)', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await startApp(tester, signedIn: true);
    for (final screen in [
      'Results',
      'Homework',
      'Attendance',
      'Syllabus',
      'Calendar',
      'Notices',
    ]) {
      await tester.ensureVisible(find.text(screen).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(screen).first);
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('results: latest card, then the full report card', (
    tester,
  ) async {
    final server = await startApp(tester, signedIn: true);
    await tester.ensureVisible(find.text('Results').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Results').first);
    await tester.pumpAndSettle();
    expect(find.text('First term'), findsOneWidget);
    expect(find.text('87.1%'), findsOneWidget);
    expect(find.text('2nd of 8'), findsOneWidget);

    await tester.tap(find.text('Open report card'));
    await tester.pumpAndSettle();
    expect(find.text('Ahmed Khan'), findsOneWidget);
    expect(find.text('106.5 out of 175 marks'), findsOneWidget);
    expect(find.text('Needs a retake in some subjects'), findsOneWidget);
    expect(find.text('86.5 / 100'), findsOneWidget);
    expect(find.text('“Lovely essay”'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('A keen and thoughtful student.'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('— Ayesha Malik'), findsOneWidget);

    // The PDF opens in the phone's viewer through a short-lived link.
    Uri? opened;
    openExternal = (uri) async {
      opened = uri;
      return true;
    };
    await tester.tap(find.byTooltip('Download PDF'));
    await tester.pumpAndSettle();
    expect(opened?.path, '/api/report-cards/pdf');
    expect(opened?.queryParameters['token'], 'abc.def');
    expect(server.requests.where((r) => r.method == 'POST' && r.url.path.endsWith('/pdf-link')), hasLength(1));
  });

  testWidgets('syllabus: progress per subject, topics on tap', (tester) async {
    await startApp(tester, signedIn: true);
    await tester.ensureVisible(find.text('Syllabus').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Syllabus').first);
    await tester.pumpAndSettle();
    expect(find.text('3 of 5 topics'), findsOneWidget);
    expect(find.text('2 of 3 topics · Next: Factorisation'), findsOneWidget);
    expect(find.text('Logarithms'), findsNothing);
    await tester.tap(find.text('Mathematics'));
    await tester.pumpAndSettle();
    expect(find.text('Logarithms'), findsOneWidget);
    expect(find.textContaining('Up next'), findsOneWidget);
  });

  testWidgets('timetable: what is on now, then day by day', (tester) async {
    await startApp(tester, signedIn: true);
    await tester.ensureVisible(find.text('Timetable').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Timetable').first);
    await tester.pumpAndSettle();
    // Now: the second period, with what comes next.
    expect(find.text('Now · until 9:20'), findsOneWidget);
    expect(find.text('Next: Physics at 9:50'), findsOneWidget);
    expect(find.text('Saima Anwar'), findsOneWidget);
    expect(find.text('Now'), findsOneWidget);
    expect(find.text('Break'), findsOneWidget);
    expect(find.text('30 min'), findsOneWidget);
    // A teacher is away: the cover teacher is shown instead.
    expect(find.text('Hina Saleem (cover teacher)'), findsOneWidget);
    expect(find.text('Kamran Ali'), findsNothing);
    // Tuesday is a holiday this week.
    await tester.tap(find.text('Tue'));
    await tester.pumpAndSettle();
    expect(find.text('Holiday: Quaid-e-Azam Day. No lessons on this day.'), findsOneWidget);
    expect(find.text('Urdu'), findsOneWidget);
  });

  testWidgets('messages: unread badge, read the thread and reply', (tester) async {
    final server = await startApp(tester, signedIn: true);
    // The Messages tab shows one unread message.
    expect(find.text('1'), findsWidgets);
    await tester.tap(find.text('Messages').last);
    await tester.pumpAndSettle();
    expect(find.text('Ayesha Malik'), findsOneWidget);
    expect(find.text('About Ahmed · class teacher'), findsOneWidget);

    await tester.tap(find.text('Ayesha Malik'));
    await tester.pumpAndSettle();
    expect(find.text('Of course. He can do it on Thursday in the 5th period.'), findsOneWidget);
    expect(find.text('Yesterday'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);

    // Send stays off until something is written.
    final send = find.widgetWithIcon(IconButton, Icons.send_rounded);
    expect(tester.widget<IconButton>(send).onPressed, isNull);
    await tester.enterText(find.byType(TextField), '  Thank you, he will be there.  ');
    await tester.pump();
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(server.calls('POST', '/conversations/conv1/messages').single.body, contains('Thank you, he will be there.'));
    expect(find.text('Thank you, he will be there.'), findsOneWidget);
    expect(find.text('Sent'), findsOneWidget);

    // Back on the list the badge has gone and the last message is ours.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('You: Thank you, he will be there.'), findsOneWidget);
  });

  testWidgets("messages: write to a child's teacher for the first time", (tester) async {
    final server = await startApp(tester, signedIn: true);
    await tester.tap(find.text('Messages').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('New message'));
    await tester.pumpAndSettle();
    expect(find.text("Ahmed's teachers · Grade 9"), findsOneWidget);
    await tester.tap(find.text('Usman Tariq'));
    await tester.pumpAndSettle();
    expect(server.calls('POST', '/conversations').single.body, contains('"teacherId":"t2"'));
    // An empty conversation offers ready-made starts.
    expect(find.text('Write to Usman Tariq'), findsOneWidget);
    await tester.tap(find.text('My child will be absent tomorrow.'));
    await tester.pump();
    expect(find.widgetWithText(TextField, 'My child will be absent tomorrow.'), findsOneWidget);
  });

  testWidgets('profile: parent adds health notes and an emergency contact', (tester) async {
    final server = await startApp(tester, signedIn: true);
    await tester.ensureVisible(find.text('Sara Khan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sara Khan'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Profile & health'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profile & health'));
    await tester.pumpAndSettle();
    expect(find.text('Peanuts'), findsOneWidget);
    expect(find.text('Can collect'), findsOneWidget);
    expect(find.text('35202-2222222-2'), findsOneWidget);

    // Health: add an allergy with one tap, a condition, and the blood group.
    await tester.tap(find.text('Edit').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, 'Dust'));
    await tester.pump();
    await tester.enterText(find.widgetWithText(TextField, 'Conditions'), 'Wears glasses');
    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'O+'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'O+'));
    await tester.pump();
    await tester.ensureVisible(find.text('Save health notes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save health notes'));
    await tester.pumpAndSettle();
    expect(server.health, containsPair('allergies', ['peanuts', 'dust']));
    expect(server.health, containsPair('conditions', 'Wears glasses'));
    expect(server.health, containsPair('bloodGroup', 'O+'));
    expect(find.text('Wears glasses'), findsOneWidget);
    // Let the "saved" message go before using the next form.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();

    // Contacts: a wrong phone number is caught before saving.
    await tester.tap(find.text('Edit').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add another contact'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(3), 'Asad Khan');
    await tester.enterText(fields.at(4), 'uncle');
    await tester.enterText(fields.at(5), 'call me');
    await tester.scrollUntilVisible(find.text('Save contacts'), 200, scrollable: find.ancestor(of: find.text('Contact 1'), matching: find.byType(Scrollable)).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save contacts'));
    await tester.pumpAndSettle();
    expect(find.text('Use a number like 0300 1234567'), findsOneWidget);
    await tester.enterText(fields.at(5), '0321 7654321');
    await tester.scrollUntilVisible(find.text('Save contacts'), 200, scrollable: find.ancestor(of: find.text('Contact 1'), matching: find.byType(Scrollable)).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save contacts'));
    await tester.pumpAndSettle();
    expect(server.contacts.map((c) => (c as Map)['name']), ['Imran Khan', 'Asad Khan']);
    expect(find.text('Asad Khan · uncle'), findsOneWidget);
  });

  testWidgets('help: search the guides, read one and say it helped', (tester) async {
    final server = await startApp(tester, signedIn: true);
    await tester.tap(find.text('Account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Help & guides'));
    await tester.pumpAndSettle();
    expect(find.text('How can we help?'), findsOneWidget);
    expect(find.text('Watch and learn'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'uniform');
    await tester.pumpAndSettle();
    expect(find.text('Our school uniform'), findsOneWidget); // the school's own guide
    expect(find.text('Pay school fees'), findsNothing);
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('Nothing found'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'voucher');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pay school fees'));
    await tester.pumpAndSettle();
    expect(find.text('Watch the video'), findsOneWidget);
    expect(find.text('Tap Pay now.'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Yes'), 200, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();
    expect(find.text('Thank you! Glad it helped.'), findsOneWidget);
    expect(server.helpAnswers, [true]);
  });

  testWidgets("help: a screen's ? button opens its own guide", (tester) async {
    await startApp(tester, signedIn: true);
    await tester.tap(find.text('Fees').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Help'));
    await tester.pumpAndSettle();
    expect(find.text('Pay school fees'), findsOneWidget);
    expect(find.text('Confirm in your payment app.'), findsOneWidget);
    await tester.ensureVisible(find.text('See all help guides'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('See all help guides'));
    await tester.pumpAndSettle();
    expect(find.text('How can we help?'), findsOneWidget);
  });

  testWidgets('language: switch to Urdu in Account, the app turns right to left', (tester) async {
    addTearDown(() => Lang.code = 'en');
    final server = await startApp(tester, signedIn: true);
    await tester.tap(find.text('Account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اردو'));
    await tester.pumpAndSettle();
    expect(find.text('اکاؤنٹ'), findsWidgets); // tab and title, in place
    expect(find.text('مدد اور رہنمائی'), findsOneWidget);
    expect(Directionality.of(tester.element(find.text('مدد اور رہنمائی'))), TextDirection.rtl);
    expect(server.language, 'ur'); // the school sends alerts in Urdu from now on
    await tester.tap(find.text('ہوم'));
    await tester.pumpAndSettle();
    expect(find.text('Rs 18,500'), findsOneWidget); // amounts stay as they are
    await tester.tap(find.text('اکاؤنٹ').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Help & guides'), findsOneWidget);
    expect(Directionality.of(tester.element(find.text('Help & guides'))), TextDirection.ltr);
  });

  testWidgets('language: chosen on the sign-in screen and remembered', (tester) async {
    addTearDown(() => Lang.code = 'en');
    final server = await startApp(tester);
    await tester.tap(find.text('اردو'));
    await tester.pumpAndSettle();
    expect(find.text('والدین سائن اِن'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'ای میل'), 'parent@demo.school');
    await tester.enterText(find.widgetWithText(TextFormField, 'پاس ورڈ'), 'nope');
    await tester.tap(find.widgetWithText(FilledButton, 'سائن اِن'));
    await tester.pumpAndSettle();
    expect(find.text('ای میل یا پاس ورڈ غلط ہے'), findsOneWidget); // server message, translated
    expect(server.language, isNull); // not signed in yet
  });
}
