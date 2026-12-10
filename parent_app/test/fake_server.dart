import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// An in-memory stand-in for the school API, so widget tests run without a backend.
class FakeServer {
  final List<http.Request> requests = [];
  String role = 'parent';
  bool paid = false;
  bool cardBlocked = false;
  Map<String, dynamic>? lastControls;
  String? language;

  /// The conversation with Ahmed's class teacher.
  final List<Map<String, dynamic>> messages = [
    {
      'id': 'm1',
      'body': 'Ahmed was unwell on Tuesday. Can he do the practical later?',
      'createdAt': DateTime.now().subtract(const Duration(days: 1, hours: 2)).toUtc().toIso8601String(),
      'senderName': 'Imran Khan',
      'fromTeacher': false,
      'mine': true,
    },
    {
      'id': 'm2',
      'body': 'Of course. He can do it on Thursday in the 5th period.',
      'createdAt': DateTime.now().subtract(const Duration(minutes: 40)).toUtc().toIso8601String(),
      'senderName': 'Ayesha Malik',
      'fromTeacher': true,
      'mine': false,
    },
  ];
  bool messagesRead = false;

  Map<String, dynamic> health = {
    'allergies': ['peanuts'],
    'bloodGroup': null,
    'conditions': null,
    'medications': null,
    'doctorName': null,
    'doctorPhone': null,
  };
  final helpAnswers = <bool>[];
  List<dynamic> contacts = [
    {'name': 'Imran Khan', 'relation': 'father', 'phone': '+92 300 1234567', 'canCollect': true},
  ];

  List<http.Request> calls(String method, String path) => requests
      .where((r) => r.method == method && r.url.path == '/api$path')
      .toList();

  late final MockClient client = MockClient((req) async {
    requests.add(req);
    final path = req.url.path.replaceFirst('/api', '');
    final body = req.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(req.body) as Map<String, dynamic>;
    http.Response json(Object data, [int status = 200]) => http.Response(
      jsonEncode(data),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

    switch ((req.method, path)) {
      case ('GET', '/auth/config'):
        return json({
          'schoolId': 'school-1',
          'schoolName': 'Demo School',
          'shortName': 'DS',
          'motto': 'Learn and grow',
          'brandColor': '#0B6E5F',
          'phone': '+92 51 1234567',
          'email': 'office@demo.school',
          'address': 'Street 1, Islamabad',
          'logoUrl': null,
        });
      case ('POST', '/auth/login'):
        if (body['password'] != 'Password123!') {
          return json({
            'error': 'unauthorized',
            'message': 'Invalid email or password',
          }, 401);
        }
        return json({
          'token': 'tok',
          'user': {'id': 'u1', 'name': 'Imran Khan', 'role': role},
        });
      case ('GET', '/me/children'):
        return json([
          _child('c1', 'Ahmed', 'Grade 9', 'A-1001', 50000, scan: 'gate_in'),
          _child('c2', 'Sara', 'Grade 6', 'A-1002', 5000),
        ]);
      case ('GET', '/me/invoices'):
        return json({
          'outstandingMinor': paid ? 0 : 1850000,
          'nextDueDate': paid ? null : '2027-01-10',
          'invoices': [
            _invoice(
              'i1',
              'c1',
              'Ahmed Khan',
              1,
              1000000,
              0,
              paid ? 'paid' : 'unpaid',
            ),
            _invoice(
              'i2',
              'c2',
              'Sara Khan',
              2,
              850000,
              150000,
              paid ? 'paid' : 'unpaid',
            ),
          ],
        });
      case ('POST', '/me/payments'):
        return json({
          'reference': 'BAT-ABCDEF123456',
          'amountMinor': 1850000,
          'checkoutUrl': 'https://pay.example/v/BAT-ABCDEF123456',
          'demoPayments': true,
          'invoices': [
            {'id': 'i1'},
            {'id': 'i2'},
          ],
        }, 201);
      case ('POST', '/dev/simulate-payment'):
        paid = true;
        return json({'status': 'applied', 'kind': 'batch'}, 201);
      case ('GET', '/wallets/c2'):
        return json({
          'balance_minor': 5000,
          'daily_limit_minor': null,
          'pin_threshold_minor': null,
          'pin_set': false,
          'blocked_categories': [],
          'blocked_item_ids': [],
          'transactions': [
            {
              'id': 't1',
              'type': 'purchase',
              'amount_minor': -8000,
              'balance_after': 5000,
              'items': [
                {'name': 'Juice', 'qty': 1},
              ],
              'offline': false,
              'flagged': null,
              'occurred_at': '2027-01-05T07:30:00Z',
            },
          ],
        });
      case ('PUT', '/me/language'):
        language = body['language'] as String?;
        return json({'language': language});
      case ('PUT', '/wallets/c2/controls'):
        lastControls = body;
        return json({
          'balance_minor': 5000,
          'pin_set': body['pin'] != null,
          'blocked_categories': body['blockedCategories'],
          'blocked_item_ids': [],
          'transactions': [],
        });
      case ('GET', '/students/c2/scans'):
        return json([]);
      case ('GET', '/me/canteen-items'):
        return json([
          {
            'id': 'p1',
            'name': 'Cola',
            'category': 'soft_drinks',
            'price_minor': 10000,
            'allergens': [],
          },
          {
            'id': 'p2',
            'name': 'Sandwich',
            'category': 'meals',
            'price_minor': 15000,
            'allergens': [],
          },
        ]);
      case ('POST', '/cards/card-c2/revoke'):
        cardBlocked = true;
        return json({'id': 'card-c2', 'status': 'revoked'});
      case ('GET', '/students/c2/profile'):
        return json(_profile(health, contacts));
      case ('PUT', '/students/c2/profile/health'):
        health = body;
        return json(_profile(health, contacts));
      case ('PUT', '/students/c2/contacts'):
        contacts = body['contacts'] as List;
        return json(_profile(health, contacts));
      case ('GET', '/help'):
        return json({
          'guides': [
            {
              'key': 'pay-fees', 'builtIn': true, 'audience': 'parent', 'topic': 'Fees', 'title': 'Pay school fees',
              'summary': 'Pay a fee voucher from your phone.', 'myAnswer': null,
              'steps': ['Open the Fees tab and tap the voucher marked Due.', 'Tap Pay now.', 'Confirm in your payment app.'],
              'videoUrl': '/media/help/pay-fees.mp4',
            },
            {
              'key': 'message-teacher', 'builtIn': true, 'audience': 'parent', 'topic': 'Messages',
              'title': 'Message a teacher', 'summary': null, 'myAnswer': null,
              'steps': ['Open the Messages tab and tap New message.', 'Choose your child.', 'Type and send.'],
              'videoUrl': 'https://www.youtube.com/watch?v=abc',
            },
            {
              'key': 'g-uniform', 'builtIn': false, 'audience': 'parent', 'topic': 'School life',
              'title': 'Our school uniform', 'summary': 'What to wear.', 'myAnswer': null,
              'steps': ['White shirt, grey trousers or shalwar.'], 'videoUrl': null,
            },
          ],
        });
      case ('POST', '/help/pay-fees/feedback'):
        helpAnswers.add(body['helpful'] as bool);
        return json({'ok': true});
      case ('GET', '/messages/unread'):
        return json({'count': messagesRead ? 0 : 1});
      case ('GET', '/conversations'):
        final last = messages.last;
        return json([
          {
            'id': 'conv1',
            'student': {'id': 'c1', 'name': 'Ahmed Khan', 'className': 'Grade 9'},
            'teacher': {'id': 't1', 'name': 'Ayesha Malik', 'isClassTeacher': true},
            'guardianName': 'Imran Khan',
            'last': {'body': last['body'], 'at': last['createdAt'], 'mine': last['mine'], 'fromTeacher': last['fromTeacher']},
            'unread': messagesRead ? 0 : 1,
            'messageCount': messages.length,
          },
        ]);
      case ('GET', '/messages/contacts'):
        return json({
          'children': [
            {
              'studentId': 'c1',
              'studentName': 'Ahmed Khan',
              'className': 'Grade 9',
              'teachers': [
                {'id': 't1', 'name': 'Ayesha Malik', 'isClassTeacher': true, 'conversationId': 'conv1'},
              ],
            },
            {
              'studentId': 'c2',
              'studentName': 'Sara Khan',
              'className': 'Grade 6',
              'teachers': [
                {'id': 't2', 'name': 'Usman Tariq', 'isClassTeacher': true, 'conversationId': null},
              ],
            },
          ],
        });
      case ('POST', '/conversations'):
        return json({'id': 'conv2'});
      case ('GET', '/conversations/conv1'):
        messagesRead = true;
        return json(_thread('conv1', 'c1', 'Ahmed', 'Grade 9', 'Ayesha Malik', messages));
      case ('GET', '/conversations/conv2'):
        return json(_thread('conv2', 'c2', 'Sara', 'Grade 6', 'Usman Tariq', []));
      case ('POST', '/conversations/conv1/messages'):
        messages.add({
          'id': 'm${messages.length + 1}',
          'body': body['body'],
          'createdAt': DateTime.now().toUtc().toIso8601String(),
          'senderName': 'Imran Khan',
          'fromTeacher': false,
          'mine': true,
        });
        return json(messages.last, 201);
      case ('GET', '/me/notifications'):
        return json([]);
      case ('GET', '/me/homework'):
        return json([
          _homework('h1', 'Mathematics', 'Exercise 4.2, Q1–Q10', 0, ['c1']),
          _homework('h2', 'Science', 'Label the parts of a plant cell', 1, [
            'c2',
          ]),
          _homework('h3', 'English', 'Old essay', -3, ['c2']),
        ]);
      case ('GET', '/me/notices'):
        return json([
          {
            'id': 'n1',
            'class_id': null,
            'class_name': null,
            'title': 'Winter vacation',
            'body': 'School is closed from 22 December.',
            'pinned': true,
            'created_at': DateTime.now().toUtc().toIso8601String(),
            'author': 'School Admin',
          },
        ]);
      case ('GET', '/calendar'):
        return json([
          {
            'id': 'e1',
            'title': 'Sports day',
            'kind': 'event',
            'starts_on': _day(3),
            'ends_on': _day(3),
            'details': null,
          },
        ]);
      case ('POST', final p) when p.endsWith('/pdf-link'):
        return json({'url': '/api/report-cards/pdf?token=abc.def', 'fileName': 'Ahmed Khan - First term report card.pdf', 'expiresInSeconds': 600});
      case ('GET', final p) when p.endsWith('/report-cards'):
        return json([
          {
            'id': 'x1',
            'name': 'First term',
            'startsOn': _day(-70),
            'endsOn': _day(-63),
            'published': true,
            'percent': 87.1,
            'grade': 'A1',
            'gradeLabel': 'Outstanding',
            'passed': true,
            'position': 2,
            'classSize': 8,
            'subjects': 2,
          },
        ]);
      case ('GET', final p) when p.contains('/report-cards/'):
        return json({
          'exam': {
            'id': 'x1',
            'name': 'First term',
            'startsOn': _day(-70),
            'endsOn': _day(-63),
            'published': true,
          },
          'school': {'name': 'Demo School', 'motto': null},
          'student': {
            'id': 'c1',
            'name': 'Ahmed Khan',
            'firstName': 'Ahmed',
            'admissionNo': 'A-1001',
            'photoUrl': null,
            'className': 'Grade 9',
          },
          'classTeacher': 'Ayesha Malik',
          'subjects': [
            {
              'paperId': 'p1',
              'subject': 'English',
              'maxMarks': 100,
              'obtained': 86.5,
              'absent': false,
              'percent': 86.5,
              'grade': 'A1',
              'passed': true,
              'classAverage': 72.4,
              'highest': 95,
              'remark': 'Lovely essay',
            },
            {
              'paperId': 'p2',
              'subject': 'Physics',
              'maxMarks': 75,
              'obtained': 20,
              'absent': false,
              'percent': 26.7,
              'grade': 'F',
              'passed': false,
              'classAverage': 61,
              'highest': 70,
              'remark': null,
            },
          ],
          'total': {
            'obtained': 106.5,
            'maxMarks': 175,
            'percent': 60.9,
            'grade': 'B',
            'gradeLabel': 'Very good',
            'passed': false,
            'complete': true,
          },
          'position': 2,
          'positionText': '2nd',
          'classSize': 8,
          'classAverage': 70.2,
          'remark': {
            'text': 'A keen and thoughtful student.',
            'by': 'Ayesha Malik',
          },
          'attendance': {
            'days': 40,
            'present': 37,
            'absent': 2,
            'late': 1,
            'leave': 0,
            'percent': 95,
          },
          'gradingScale': [
            {'grade': 'A1', 'min': 80, 'label': 'Outstanding'},
            {'grade': 'A', 'min': 70, 'label': 'Excellent'},
            {'grade': 'B', 'min': 60, 'label': 'Very good'},
            {'grade': 'C', 'min': 50, 'label': 'Good'},
            {'grade': 'D', 'min': 40, 'label': 'Fair'},
            {'grade': 'E', 'min': 33, 'label': 'Pass'},
            {'grade': 'F', 'min': 0, 'label': 'Needs to improve'},
          ],
          'passPercent': 33,
        });
      case ('GET', final p) when p.endsWith('/timetable'):
        Map<String, dynamic> bell(int pos, String a, String b, [String? label]) => {
          'position': pos,
          'label': label,
          'startsAt': a,
          'endsAt': b,
          'isBreak': label != null,
        };
        final bells = [
          bell(1, '08:00', '08:40'),
          bell(2, '08:40', '09:20'),
          bell(3, '09:20', '09:50', 'Break'),
          bell(4, '09:50', '10:30'),
        ];
        return json({
          // A Monday, during the second period.
          'now': {'weekday': 1, 'time': '08:50', 'date': '2026-12-07'},
          'className': 'Grade 9',
          'days': [
            {'weekday': 1, 'bells': bells},
            {'weekday': 2, 'bells': bells},
          ],
          'slots': [
            {'weekday': 1, 'position': 1, 'subject': 'English', 'room': null, 'teacherName': 'Ayesha Malik'},
            {'weekday': 1, 'position': 2, 'subject': 'Mathematics', 'room': 'Room 9', 'teacherName': 'Saima Anwar'},
            {'weekday': 1, 'position': 4, 'subject': 'Physics', 'room': 'Science lab', 'teacherName': 'Kamran Ali'},
            {'weekday': 2, 'position': 1, 'subject': 'Urdu', 'room': null, 'teacherName': 'Bushra Naz'},
          ],
          'holidays': [
            {'title': 'Quaid-e-Azam Day', 'startsOn': '2026-12-08', 'endsOn': '2026-12-08'},
          ],
          // Kamran Ali is away today: Hina Saleem takes Physics.
          'covers': [
            {'date': '2026-12-07', 'position': 4, 'teacherName': 'Hina Saleem'},
          ],
        });
      case ('GET', final p) when p.endsWith('/syllabus'):
        return json({
          'total': 5,
          'done': 3,
          'percent': 60,
          'subjects': [
            {
              'subject': 'Mathematics',
              'total': 3,
              'done': 2,
              'percent': 67,
              'next': 'Factorisation',
              'topics': [
                {
                  'id': 't1',
                  'title': 'Matrices',
                  'term': 'First term',
                  'doneOn': _day(-30),
                },
                {
                  'id': 't2',
                  'title': 'Logarithms',
                  'term': 'First term',
                  'doneOn': _day(-10),
                },
                {
                  'id': 't3',
                  'title': 'Factorisation',
                  'term': 'Mid-term',
                  'doneOn': null,
                },
              ],
            },
            {
              'subject': 'Physics',
              'total': 2,
              'done': 1,
              'percent': 50,
              'next': 'Dynamics',
              'topics': [
                {
                  'id': 't4',
                  'title': 'Kinematics',
                  'term': 'First term',
                  'doneOn': _day(-20),
                },
                {
                  'id': 't5',
                  'title': 'Dynamics',
                  'term': 'Mid-term',
                  'doneOn': null,
                },
              ],
            },
          ],
        });
      case ('GET', final p) when p.endsWith('/attendance'):
        final today = DateTime.now();
        final month = '${today.year}-${today.month.toString().padLeft(2, '0')}';
        return json({
          'month': req.url.queryParameters['month'] ?? month,
          'days': [
            {'date': _day(0), 'status': 'absent', 'note': 'Fever'},
          ],
          'holidays': <Object>[],
          'summary': {
            'present': 0,
            'absent': 1,
            'late': 0,
            'leave': 0,
            'days': 1,
            'percent': 0,
          },
          'yearSummary': {
            'present': 18,
            'absent': 1,
            'late': 1,
            'leave': 0,
            'days': 20,
            'percent': 95,
          },
        });
    }
    return json({
      'error': 'not_found',
      'message': 'No fake for ${req.method} $path',
    }, 404);
  });

  static String _day(int offset) {
    final d = DateTime.now().add(Duration(days: offset));
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  Map<String, dynamic> _homework(
    String id,
    String subject,
    String title,
    int dueIn,
    List<String> kids,
  ) => {
    'id': id,
    'subject': subject,
    'title': title,
    'details': null,
    'assigned_on': _day(dueIn - 2),
    'due_on': _day(dueIn),
    'class_name': kids.first == 'c1' ? 'Grade 9' : 'Grade 6',
    'teacher_name': 'Ayesha Malik',
    'student_ids': kids,
  };

  Map<String, dynamic> _child(
    String id,
    String first,
    String cls,
    String adm,
    int balance, {
    String? scan,
  }) => {
    'id': id,
    'first_name': first,
    'last_name': 'Khan',
    'admission_no': adm,
    'class_name': cls,
    'allergies': <String>[],
    'wallet_balance_minor': balance,
    'daily_limit_minor': null,
    'active_card_id': (id == 'c2' && cardBlocked) ? null : 'card-$id',
    'last_scan_kind': scan,
    'last_scan_at': scan == null ? null : '2027-01-05T02:52:00Z',
  };

  Map<String, dynamic> _invoice(
    String id,
    String studentId,
    String name,
    int pos,
    int total,
    int discount,
    String status,
  ) => {
    'id': id,
    'voucher_no': '20270100000$pos',
    'period': '2027-01-01',
    'status': status,
    'due_date': '2027-01-10',
    'total_minor': total,
    'paid_minor': status == 'paid' ? total : 0,
    'sibling_position': pos,
    'student_id': studentId,
    'student_name': name,
    'sibling_discount_minor': discount,
  };
}

Map<String, dynamic> _thread(
  String id,
  String studentId,
  String first,
  String className,
  String teacher,
  List<Map<String, dynamic>> messages,
) => {
  'id': id,
  'student': {'id': studentId, 'name': '$first Khan', 'firstName': first, 'className': className},
  'teacher': {'id': 't', 'name': teacher, 'isClassTeacher': true},
  'guardians': [
    {'name': 'Imran Khan', 'relation': 'father'},
  ],
  'canReply': true,
  'replyBlockedReason': null,
  'seenAt': null,
  'messages': messages,
};

Map<String, dynamic> _profile(Map<String, dynamic> health, List<dynamic> contacts) => {
  'student': {
    'id': 'c2',
    'firstName': 'Sara',
    'lastName': 'Khan',
    'admissionNo': 'A-1002',
    'className': 'Grade 6',
    'dateOfBirth': '2015-07-02',
    'admittedOn': '2021-04-01',
    'status': 'active',
    'photoUrl': null,
    'gender': 'female',
    'bFormNo': '35202-2222222-2',
    'homeAddress': 'House 12, Street 4, F-7/2, Islamabad',
    'previousSchool': null,
  },
  'health': health,
  'family': {'familyCode': 'FAM-001', 'guardianName': 'Imran Khan', 'guardianPhone': null, 'guardians': []},
  'contacts': contacts,
  'updated': null,
  'canEdit': {'details': false, 'health': true, 'contacts': true},
};
