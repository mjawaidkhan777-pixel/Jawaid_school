import '../api/api_client.dart';

DateTime _date(Object v) => DateTime.parse(v as String).toLocal();

/// A conversation with a child's family, as listed for the teacher.
class FamilyConversation {
  FamilyConversation({
    required this.id,
    required this.studentName,
    required this.className,
    required this.guardianName,
    required this.lastBody,
    required this.lastAt,
    required this.lastMine,
    required this.unread,
  });
  final String id;
  final String studentName;
  final String? className;
  final String guardianName;
  final String lastBody;
  final DateTime lastAt;
  final bool lastMine;
  final int unread;

  factory FamilyConversation.fromJson(Map<String, dynamic> j) {
    final s = j['student'] as Map<String, dynamic>;
    final l = j['last'] as Map<String, dynamic>;
    return FamilyConversation(
      id: j['id'] as String,
      studentName: s['name'] as String,
      className: s['className'] as String?,
      guardianName: j['guardianName'] as String,
      lastBody: l['body'] as String,
      lastAt: _date(l['at']),
      lastMine: l['mine'] as bool? ?? false,
      unread: (j['unread'] as num).toInt(),
    );
  }
}

class Message {
  Message({required this.id, required this.body, required this.createdAt, required this.mine, required this.senderName});
  final String id;
  final String body;
  final DateTime createdAt;
  final bool mine;
  final String senderName;

  factory Message.fromJson(Map<String, dynamic> j) => Message(
        id: j['id'] as String,
        body: j['body'] as String,
        createdAt: _date(j['createdAt']),
        mine: j['mine'] as bool? ?? false,
        senderName: j['senderName'] as String? ?? '',
      );
}

class Thread {
  Thread({
    required this.id,
    required this.studentName,
    required this.studentFirstName,
    required this.className,
    required this.guardians,
    required this.canReply,
    required this.blockedReason,
    required this.seenAt,
    required this.messages,
  });
  final String id;
  final String studentName;
  final String studentFirstName;
  final String? className;
  final List<String> guardians; // "Imran Khan (father)"
  final bool canReply;
  final String? blockedReason;
  final DateTime? seenAt;
  final List<Message> messages;

  factory Thread.fromJson(Map<String, dynamic> j) {
    final s = j['student'] as Map<String, dynamic>;
    return Thread(
      id: j['id'] as String,
      studentName: s['name'] as String,
      studentFirstName: s['firstName'] as String,
      className: s['className'] as String?,
      guardians: [
        for (final g in j['guardians'] as List)
          '${(g as Map)['name']}${g['relation'] == null || g['relation'] == 'guardian' ? '' : ' (${g['relation']})'}',
      ],
      canReply: j['canReply'] as bool? ?? false,
      blockedReason: j['replyBlockedReason'] as String?,
      seenAt: j['seenAt'] == null ? null : _date(j['seenAt']),
      messages: [for (final m in j['messages'] as List) Message.fromJson(m as Map<String, dynamic>)],
    );
  }
}

class StudentContact {
  StudentContact({required this.id, required this.name, required this.guardianName, this.conversationId});
  final String id;
  final String name;
  final String guardianName;
  final String? conversationId;
}

class ClassContacts {
  ClassContacts({required this.className, required this.students});
  final String className;
  final List<StudentContact> students;
}

/// Calls for parent–teacher messages.
class Messaging {
  Messaging(this.api);
  final ApiClient api;

  Future<List<FamilyConversation>> conversations() async =>
      [for (final j in await api.get('/conversations') as List) FamilyConversation.fromJson(j as Map<String, dynamic>)];

  Future<int> unread() async => ((await api.get('/messages/unread') as Map<String, dynamic>)['count'] as num).toInt();

  Future<List<ClassContacts>> contacts() async {
    final r = await api.get('/messages/contacts') as Map<String, dynamic>;
    return [
      for (final c in r['classes'] as List)
        ClassContacts(
          className: (c as Map)['className'] as String,
          students: [
            for (final s in c['students'] as List)
              StudentContact(
                id: (s as Map)['id'] as String,
                name: s['name'] as String,
                guardianName: s['guardianName'] as String,
                conversationId: s['conversationId'] as String?,
              ),
          ],
        ),
    ];
  }

  Future<String> open(String studentId) async =>
      ((await api.post('/conversations', {'studentId': studentId})) as Map<String, dynamic>)['id'] as String;

  Future<Thread> thread(String id) async => Thread.fromJson(await api.get('/conversations/$id') as Map<String, dynamic>);

  Future<void> send(String id, String body) => api.post('/conversations/$id/messages', {'body': body});
}
