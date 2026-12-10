import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const ahmedCard = '11111111-1111-4111-8111-111111111111';
const bilalCard = '22222222-2222-4222-8222-222222222222';
const lostCard = '33333333-3333-4333-8333-333333333333';
const newCard = '44444444-4444-4444-8444-444444444444';

/// Real Ed25519 keys and signed card codes, made once per test run.
class Cards {
  static late String publicKeyPem;
  static late String ahmed, bilal, lost, fresh, forged;

  static Future<void> make() async {
    final ed = Ed25519();
    final kp = await ed.newKeyPair();
    final pk = (await kp.extractPublicKey()).bytes;
    publicKeyPem = '-----BEGIN PUBLIC KEY-----\n${base64.encode([0x30, 0x2a, 0x30, 0x05, 0x06, 0x03, 0x2b, 0x65, 0x70, 0x03, 0x21, 0x00, ...pk])}\n-----END PUBLIC KEY-----\n';
    Future<String> sign(String id, SimpleKeyPair k) async {
      final payload = 'SC1.$id';
      final sig = await ed.sign(utf8.encode(payload), keyPair: k);
      return '$payload.${base64Url.encode(sig.bytes).replaceAll('=', '')}';
    }

    ahmed = await sign(ahmedCard, kp);
    bilal = await sign(bilalCard, kp);
    lost = await sign(lostCard, kp);
    fresh = await sign(newCard, kp);
    forged = await sign(ahmedCard, await ed.newKeyPair());
  }
}

/// An in-memory stand-in for the school API.
class FakeServer {
  final List<http.Request> requests = [];
  Map<String, dynamic>? reportedAway;
  String role = 'gate';
  String? language;
  bool offline = false;
  int bilalBalance = 20000;
  final Set<String> scanned = {};
  final List<Map<String, dynamic>> syncedScans = [];
  final List<Map<String, dynamic>> syncedSales = [];
  Map<String, dynamic>? savedRegister;
  Map<String, dynamic>? postedHomework;
  Map<String, dynamic>? postedNotice;
  Map<String, dynamic>? savedMarks;
  final Map<String, bool> topicDone = {'t1': true, 't2': false};
  final List<Map<String, dynamic>> sentMessages = [];
  final List<String> openedFor = [];
  bool convRead = false;
  final List<bool> helpAnswers = [];

  List<http.Request> calls(String method, String path) => requests.where((r) => r.method == method && r.url.path == '/api$path').toList();

  static const items = [
    {'id': 'i-sand', 'name': 'Sandwich', 'category': 'meals', 'price_minor': 15000, 'allergens': []},
    {'id': 'i-juice', 'name': 'Juice', 'category': 'drinks', 'price_minor': 8000, 'allergens': []},
    {'id': 'i-cookie', 'name': 'Peanut cookie', 'category': 'snacks', 'price_minor': 5000, 'allergens': ['peanuts']},
    {'id': 'i-tray', 'name': 'Party tray', 'category': 'meals', 'price_minor': 60000, 'allergens': []},
  ];

  late final MockClient client = MockClient((req) async {
    if (offline) throw http.ClientException('no network');
    requests.add(req);
    final path = req.url.path.replaceFirst('/api', '');
    final body = req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>;
    http.Response json(Object data, [int status = 200]) => http.Response(jsonEncode(data), status, headers: {'content-type': 'application/json; charset=utf-8'});
    http.Response decline(String code, String msg, [Object? details]) => json({'error': code, 'message': msg, 'details': details}, 422);
    String? card(String? token) => token == Cards.ahmed ? ahmedCard : token == Cards.bilal ? bilalCard : token == Cards.lost ? lostCard : null;

    switch ((req.method, path)) {
      case ('GET', '/auth/config'):
        return json({'schoolId': 'school-1'});
      case ('POST', '/auth/login'):
        if (body['password'] != 'Password123!') return json({'error': 'unauthorized', 'message': 'Invalid email or password'}, 401);
        return json({'token': 'tok', 'user': {'id': 'u-$role', 'name': 'Rashid Ali', 'role': role}});
      case ('GET', '/cards/public-key'):
        return json({'alg': 'Ed25519', 'publicKeyPem': Cards.publicKeyPem});
      case ('GET', '/scanner/roster'):
        return json({
          'cards': [
            {'card_id': ahmedCard, 'student_id': 's1', 'name': 'Ahmed Khan', 'class_name': 'Grade 9', 'allergies': []},
            {'card_id': bilalCard, 'student_id': 's3', 'name': 'Bilal Khan', 'class_name': 'Grade 2', 'allergies': ['peanuts']},
          ],
        });
      case ('GET', '/cards/revoked'):
        return json({'revoked': [{'id': lostCard}]});
      case ('GET', '/pos/items'):
        return json(items);
      case ('POST', '/scan'):
        final id = card(body['cardToken'] as String?);
        if (id == null) return decline('card_invalid', 'Card is not genuine');
        if (id == lostCard) return decline('card_revoked', 'This card has been blocked');
        final key = '$id/${body['kind']}';
        final dup = !scanned.add(key);
        return json({'duplicate': dup, 'student': {'name': id == ahmedCard ? 'Ahmed Khan' : 'Bilal Khan', 'className': id == ahmedCard ? 'Grade 9' : 'Grade 2'}});
      case ('POST', '/scan/sync'):
        final scans = (body['scans'] as List).cast<Map<String, dynamic>>();
        syncedScans.addAll(scans);
        return json({
          'results': [
            for (final s in scans)
              s['cardToken'] == Cards.fresh
                  ? {'clientScanId': s['clientScanId'], 'ok': false, 'error': 'card_unknown'}
                  : {'clientScanId': s['clientScanId'], 'ok': true, 'duplicate': false},
          ],
        });
      case ('POST', '/pos/purchase'):
        final id = card(body['cardToken'] as String?);
        if (id == null) return decline('card_invalid', 'Card is not genuine');
        final lines = (body['items'] as List).cast<Map<String, dynamic>>();
        final total = lines.fold<int>(0, (s, l) => s + (items.firstWhere((i) => i['id'] == l['itemId'])['price_minor'] as int) * (l['qty'] as int));
        if (lines.any((l) => l['itemId'] == 'i-cookie') && id == bilalCard) return decline('allergy', 'Contains an allergen for this student', ['Peanut cookie']);
        if (total > 10000 && id == bilalCard) {
          if (body['pin'] == null) return decline('pin_required', 'PIN required for this amount');
          if (body['pin'] != '4321') return decline('pin_incorrect', 'Incorrect PIN');
        }
        if (id == ahmedCard && total > 30000) return decline('daily_limit', 'Daily spending limit reached', {'limitMinor': 30000, 'spentMinor': 22000});
        if (total > bilalBalance) return decline('insufficient_balance', 'Not enough balance', {'balanceMinor': bilalBalance});
        bilalBalance -= total;
        return json({'transactionId': 't1', 'studentName': id == ahmedCard ? 'Ahmed Khan' : 'Bilal Khan', 'totalMinor': total, 'balanceAfter': bilalBalance, 'duplicate': false, 'flags': []});
      case ('POST', '/pos/sync'):
        final sales = (body['purchases'] as List).cast<Map<String, dynamic>>();
        syncedSales.addAll(sales);
        return json({
          'results': [for (final s in sales) {'clientTxnId': s['clientTxnId'], 'ok': true, 'studentName': 'Ahmed Khan', 'flags': ['insufficient_balance']}],
        });
      case ('GET', '/teacher/timetable'):
        Map<String, dynamic> bell(int pos, String a, String b, [String? label]) =>
            {'position': pos, 'label': label, 'startsAt': a, 'endsAt': b, 'isBreak': label != null};
        final bells = [bell(1, '08:00', '08:40'), bell(2, '08:40', '09:20'), bell(3, '09:20', '09:50', 'Break'), bell(4, '09:50', '10:30')];
        return json({
          // Tuesday, during the second period.
          'now': {'weekday': 2, 'time': '08:50', 'date': '2026-12-08'},
          'days': [
            {'weekday': 1, 'bells': bells},
            {'weekday': 2, 'bells': bells},
          ],
          'slots': [
            {'weekday': 2, 'position': 2, 'subject': 'English', 'room': 'Room 9', 'classId': 'g9', 'className': 'Grade 9'},
            {'weekday': 2, 'position': 4, 'subject': 'English', 'room': null, 'classId': 'g6', 'className': 'Grade 6'},
            {'weekday': 1, 'position': 1, 'subject': 'English', 'room': null, 'classId': 'g9', 'className': 'Grade 9'},
          ],
          'holidays': [],
          // Monday: away in period 1 (Saima covers), and covering Kamran's Grade 7 Maths in period 2.
          'covers': [
            {'date': '2026-12-07', 'position': 2, 'classId': 'g7', 'className': 'Grade 7', 'subject': 'Maths', 'room': null, 'absentTeacherName': 'Kamran Ali'},
          ],
          'coveredBy': [
            {'date': '2026-12-07', 'position': 1, 'classId': 'g9', 'teacherName': 'Saima Anwar'},
          ],
          'away': [
            {'id': 'ab1', 'startsOn': '2026-12-07', 'endsOn': '2026-12-07', 'periods': [1], 'reason': 'Doctor', 'selfReported': true},
          ],
        });
      case ('POST', '/cover/absences'):
        reportedAway = body;
        return json({'id': 'ab2', 'lessons': 2, 'droppedCovers': 0}, 201);
      case ('GET', '/teacher/classes'):
        return json({
          'today': '2026-12-08',
          'classes': [
            {'id': 'g9', 'name': 'Grade 9', 'level': 9, 'is_class_teacher': true, 'student_count': 3, 'marked_today': savedRegister == null ? 0 : 3, 'absent_today': savedRegister == null ? 0 : 1},
          ],
        });
      case ('GET', '/classes/g9/attendance'):
        return json({
          'classId': 'g9',
          'className': 'Grade 9',
          'date': '2026-12-08',
          'holiday': null,
          'taken': false,
          'students': [
            {'id': 's1', 'name': 'Ahmed Khan', 'admission_no': 'A-1', 'status': null, 'suggested': 'present', 'arrived_at': '2026-12-08T02:45:00Z', 'note': null},
            {'id': 's2', 'name': 'Bilal Shah', 'admission_no': 'A-2', 'status': null, 'suggested': null, 'arrived_at': null, 'note': null},
            {'id': 's3', 'name': 'Zainab Noor', 'admission_no': 'A-3', 'status': null, 'suggested': null, 'arrived_at': null, 'note': null},
          ],
        });
      case ('PUT', '/me/language'):
        language = body['language'] as String?;
        return json({'language': language});
      case ('PUT', '/classes/g9/attendance'):
        savedRegister = body;
        final absent = (body['records'] as List).where((r) => (r as Map)['status'] != 'present').length;
        return json({'date': body['date'], 'saved': (body['records'] as List).length, 'parentsNotified': absent});
      case ('GET', '/classes/g9/homework'):
        return json([
          if (postedHomework != null)
            {'id': 'h1', 'subject': postedHomework!['subject'], 'title': postedHomework!['title'], 'details': null, 'assigned_on': '2026-12-08', 'due_on': postedHomework!['dueOn'], 'teacher_name': 'Rashid Ali', 'mine': true},
        ]);
      case ('POST', '/classes/g9/homework'):
        postedHomework = body;
        return json({'id': 'h1'}, 201);
      case ('GET', '/exams'):
        return json([
          {'id': 'e2', 'name': 'December test', 'starts_on': '2026-12-01', 'ends_on': '2026-12-05', 'published_at': null},
          {'id': 'e1', 'name': 'First term', 'starts_on': '2026-10-01', 'ends_on': '2026-10-08', 'published_at': '2026-10-20T10:00:00Z'},
        ]);
      case ('GET', '/classes/g9/exams/e2'):
        final entered = savedMarks == null ? 1 : (savedMarks!['marks'] as List).length;
        return json({
          'exam': {'id': 'e2', 'name': 'December test', 'startsOn': '2026-12-01', 'endsOn': '2026-12-05', 'published': false},
          'className': 'Grade 9',
          'isClassTeacher': true,
          'papers': [
            {'id': 'p1', 'subject': 'English', 'maxMarks': 25, 'passMarks': null, 'heldOn': null, 'entered': entered},
          ],
          'students': [
            {'id': 's1', 'name': 'Ahmed Khan', 'obtained': 22, 'maxMarks': 25, 'percent': 88, 'grade': 'A1', 'position': 1, 'passed': true, 'complete': true, 'remark': null},
            {'id': 's2', 'name': 'Bilal Shah', 'obtained': 0, 'maxMarks': 0, 'percent': null, 'grade': null, 'position': null, 'passed': null, 'complete': false, 'remark': null},
            {'id': 's3', 'name': 'Zainab Noor', 'obtained': 0, 'maxMarks': 0, 'percent': null, 'grade': null, 'position': null, 'passed': null, 'complete': false, 'remark': null},
          ],
        });
      case ('GET', '/papers/p1/marks'):
        return json({
          'paper': {'id': 'p1', 'subject': 'English', 'maxMarks': 25, 'examId': 'e2', 'published': false},
          'students': [
            {'id': 's1', 'name': 'Ahmed Khan', 'admission_no': 'A-1', 'photo_url': null, 'obtained': 22, 'absent': false, 'remark': null},
            {'id': 's2', 'name': 'Bilal Shah', 'admission_no': 'A-2', 'photo_url': null, 'obtained': null, 'absent': false, 'remark': null},
            {'id': 's3', 'name': 'Zainab Noor', 'admission_no': 'A-3', 'photo_url': null, 'obtained': null, 'absent': false, 'remark': null},
          ],
        });
      case ('PUT', '/papers/p1/marks'):
        savedMarks = body;
        return json({'saved': (body['marks'] as List).length});
      case ('GET', '/classes/g9/syllabus'):
        return json({
          'total': 2,
          'done': topicDone.values.where((v) => v).length,
          'percent': 50,
          'subjects': [
            {
              'subject': 'Physics', 'total': 2, 'done': 1, 'percent': 50, 'next': 'Dynamics',
              'topics': [
                {'id': 't1', 'title': 'Kinematics', 'term': 'First term', 'doneOn': topicDone['t1']! ? '2026-11-20' : null},
                {'id': 't2', 'title': 'Dynamics', 'term': 'Mid-term', 'doneOn': topicDone['t2']! ? '2026-12-08' : null},
              ],
            },
          ],
        });
      case ('PATCH', final p) when p.startsWith('/syllabus/'):
        final id = p.split('/').last;
        topicDone[id] = body['done'] as bool;
        return json({'id': id, 'doneOn': topicDone[id]! ? '2026-12-08' : null});
      case ('POST', '/notices'):
        postedNotice = body;
        return json({'id': 'n1'}, 201);
    }
    final now = DateTime.now().toUtc();
    Map<String, dynamic> msg(String id, String text, Duration ago, bool mine) => {
          'id': id,
          'body': text,
          'createdAt': now.subtract(ago).toIso8601String(),
          'senderName': mine ? 'Ayesha Malik' : 'Imran Khan',
          'fromTeacher': mine,
          'mine': mine,
        };
    final thread = [
      msg('m1', 'Ahmed was unwell on Tuesday. Can he do the practical later?', const Duration(minutes: 30), false),
      for (final (i, m) in sentMessages.indexed) msg('x$i', m['body'] as String, Duration.zero, true),
    ];
    Map<String, dynamic> threadJson(String id, String first, List<Map<String, dynamic>> messages) => {
          'id': id,
          'student': {'id': 's', 'name': '$first Khan', 'firstName': first, 'className': 'Grade 9'},
          'teacher': {'id': 't1', 'name': 'Ayesha Malik', 'isClassTeacher': true},
          'guardians': [
            {'name': 'Imran Khan', 'relation': 'father'},
          ],
          'canReply': true,
          'replyBlockedReason': null,
          'seenAt': null,
          'messages': messages,
        };
    switch ((req.method, path)) {
      case ('GET', '/classes/g9/health'):
        return json([
          {'id': 's3', 'name': 'Zainab Noor', 'allergies': ['peanuts'], 'conditions': 'Mild asthma', 'medications': 'Inhaler in her bag', 'bloodGroup': 'B+', 'firstContact': 'Sadia Noor (mother) 0300 1112223'},
        ]);
      case ('GET', '/students/s3/profile'):
        return json({
          'student': {'id': 's3', 'firstName': 'Zainab', 'lastName': 'Noor', 'admissionNo': 'A-3', 'className': 'Grade 9', 'dateOfBirth': '2012-05-01'},
          'health': {'allergies': ['peanuts'], 'bloodGroup': 'B+', 'conditions': 'Mild asthma', 'medications': 'Inhaler in her bag', 'doctorName': null, 'doctorPhone': null},
          'family': {'guardians': [{'name': 'Sadia Noor', 'relation': 'mother', 'phone': null, 'email': 'x'}]},
          'contacts': [
            {'name': 'Sadia Noor', 'relation': 'mother', 'phone': '0300 1112223', 'canCollect': true},
            {'name': 'Kamal Noor', 'relation': 'grandfather', 'phone': '051 4445556', 'canCollect': false},
          ],
          'canEdit': {'details': false, 'health': false, 'contacts': false},
        });
      case ('GET', '/help'):
        Map<String, dynamic> g(String key, String audience, String topic, String title, List<String> steps, [String? video]) =>
            {'key': key, 'builtIn': true, 'audience': audience, 'topic': topic, 'title': title, 'summary': null, 'steps': steps, 'videoUrl': video, 'myAnswer': null};
        return json({
          'guides': [
            g('take-register', 'teacher', 'Classes', 'Take the class register', ['Tap your class.', 'Tap Save register.'], '/media/help/take-register.mp4'),
            g('gate-scan', 'gate', 'Scanning', 'Scan students at the gate or on the bus', ['Tap Gate & bus attendance.', 'Hold the card up to the camera.']),
            g('canteen-till', 'canteen', 'Canteen', 'Sell at the canteen till', ['Tap items.', 'Tap Charge.']),
            g('pay-fees', 'parent', 'Fees', 'Pay school fees', ['Open Fees.']),
          ],
        });
      case ('POST', '/help/gate-scan/feedback'):
        helpAnswers.add(body['helpful'] as bool);
        return json({'ok': true});
      case ('GET', '/messages/unread'):
        return json({'count': convRead ? 0 : 1});
      case ('GET', '/conversations'):
        return json([
          {
            'id': 'c1',
            'student': {'id': 's1', 'name': 'Ahmed Khan', 'className': 'Grade 9'},
            'teacher': {'id': 't1', 'name': 'Ayesha Malik', 'isClassTeacher': true},
            'guardianName': 'Imran Khan',
            'last': {'body': thread.last['body'], 'at': thread.last['createdAt'], 'mine': thread.last['mine'], 'fromTeacher': thread.last['mine']},
            'unread': convRead ? 0 : 1,
            'messageCount': thread.length,
          },
        ]);
      case ('GET', '/conversations/c1'):
        convRead = true;
        return json(threadJson('c1', 'Ahmed', thread));
      case ('POST', '/conversations/c1/messages'):
        sentMessages.add(body);
        return json({'id': 'x', 'body': body['body']}, 201);
      case ('GET', '/messages/contacts'):
        return json({
          'classes': [
            {
              'classId': 'g9',
              'className': 'Grade 9',
              'students': [
                {'id': 's1', 'name': 'Ahmed Khan', 'guardianName': 'Imran Khan', 'conversationId': 'c1'},
                {'id': 's3', 'name': 'Zainab Noor', 'guardianName': 'Noor family', 'conversationId': null},
              ],
            },
          ],
        });
      case ('POST', '/conversations'):
        openedFor.add(body['studentId'] as String);
        return json({'id': 'c2'});
      case ('GET', '/conversations/c2'):
        return json(threadJson('c2', 'Zainab', []));
    }
    return json({'error': 'not_found', 'message': 'No route ${req.method} $path'}, 404);
  });
}
