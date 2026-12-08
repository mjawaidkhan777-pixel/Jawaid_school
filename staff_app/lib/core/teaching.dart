import '../api/api_client.dart';

/// A class this teacher teaches, with today's register progress.
class TeacherClass {
  TeacherClass({
    required this.id,
    required this.name,
    required this.isClassTeacher,
    required this.studentCount,
    required this.markedToday,
    required this.absentToday,
  });
  final String id;
  final String name;
  final bool isClassTeacher;
  final int studentCount;
  final int markedToday;
  final int absentToday;

  bool get registerDone => studentCount > 0 && markedToday >= studentCount;

  factory TeacherClass.fromJson(Map<String, dynamic> j) => TeacherClass(
        id: j['id'] as String,
        name: j['name'] as String,
        isClassTeacher: j['is_class_teacher'] as bool? ?? false,
        studentCount: (j['student_count'] as num).toInt(),
        markedToday: (j['marked_today'] as num).toInt(),
        absentToday: (j['absent_today'] as num).toInt(),
      );
}

class RegisterStudent {
  RegisterStudent({required this.id, required this.name, required this.admissionNo, this.status, this.suggested, this.arrivedAt, this.note});
  final String id;
  final String name;
  final String admissionNo;
  final String? status; // saved status
  final String? suggested; // from the gate
  final DateTime? arrivedAt;
  final String? note;

  String get initials => name.split(' ').where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join();

  factory RegisterStudent.fromJson(Map<String, dynamic> j) => RegisterStudent(
        id: j['id'] as String,
        name: j['name'] as String,
        admissionNo: j['admission_no'] as String,
        status: j['status'] as String?,
        suggested: j['suggested'] as String?,
        arrivedAt: j['arrived_at'] == null ? null : DateTime.parse(j['arrived_at'] as String).toLocal(),
        note: j['note'] as String?,
      );
}

class Register {
  Register({required this.date, required this.className, required this.taken, required this.students, this.holiday});
  final String date;
  final String className;
  final bool taken;
  final String? holiday;
  final List<RegisterStudent> students;

  factory Register.fromJson(Map<String, dynamic> j) => Register(
        date: j['date'] as String,
        className: j['className'] as String,
        taken: j['taken'] as bool,
        holiday: j['holiday'] as String?,
        students: (j['students'] as List).map((e) => RegisterStudent.fromJson(e as Map<String, dynamic>)).toList(),
      );
}

class ClassHomework {
  ClassHomework({required this.id, required this.subject, required this.title, this.details, required this.dueOn, required this.mine, this.teacherName});
  final String id;
  final String subject;
  final String title;
  final String? details;
  final String dueOn;
  final bool mine;
  final String? teacherName;

  factory ClassHomework.fromJson(Map<String, dynamic> j) => ClassHomework(
        id: j['id'] as String,
        subject: j['subject'] as String,
        title: j['title'] as String,
        details: j['details'] as String?,
        dueOn: j['due_on'] as String,
        mine: j['mine'] as bool? ?? false,
        teacherName: j['teacher_name'] as String?,
      );
}

/// Calls for the teacher screens.
class Teaching {
  Teaching(this.api);
  final ApiClient api;

  Future<({String today, List<TeacherClass> classes})> classes() async {
    final r = await api.get('/teacher/classes') as Map<String, dynamic>;
    return (
      today: r['today'] as String,
      classes: (r['classes'] as List).map((e) => TeacherClass.fromJson(e as Map<String, dynamic>)).toList(),
    );
  }

  Future<Register> register(String classId, {String? date}) async =>
      Register.fromJson(await api.get('/classes/$classId/attendance', query: {'date': date}) as Map<String, dynamic>);

  /// Returns how many families were alerted.
  Future<int> saveRegister(String classId, String date, Map<String, String> statuses, Map<String, String> notes) async {
    final r = await api.put('/classes/$classId/attendance', {
      'date': date,
      'records': [
        for (final e in statuses.entries)
          {'studentId': e.key, 'status': e.value, if ((notes[e.key] ?? '').isNotEmpty) 'note': notes[e.key]},
      ],
    }) as Map<String, dynamic>;
    return (r['parentsNotified'] as num).toInt();
  }

  Future<List<ClassHomework>> homework(String classId) async =>
      (await api.get('/classes/$classId/homework') as List).map((e) => ClassHomework.fromJson(e as Map<String, dynamic>)).toList();

  Future<void> addHomework(String classId, {required String subject, required String title, String? details, required String dueOn}) =>
      api.post('/classes/$classId/homework', {'subject': subject, 'title': title, if (details != null && details.isNotEmpty) 'details': details, 'dueOn': dueOn});

  Future<void> deleteHomework(String id) => api.delete('/homework/$id');

  Future<void> sendNotice(String classId, String title, String body) => api.post('/notices', {'classId': classId, 'title': title, 'body': body});
}

const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String isoDay(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// "Tue 8 Dec"
String dayLabel(String iso) {
  final d = DateTime.parse(iso);
  return '${weekdays[d.weekday - 1]} ${d.day} ${months[d.month - 1]}';
}
