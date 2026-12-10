import '../api/api_client.dart';
import '../l10n/l10n.dart';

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

  // ---------------------------------------------------------------- exams & marks

  Future<List<Exam>> exams() async =>
      (await api.get('/exams') as List).map((e) => Exam.fromJson(e as Map<String, dynamic>)).toList();

  Future<ClassExam> classExam(String classId, String examId) async =>
      ClassExam.fromJson(await api.get('/classes/$classId/exams/$examId') as Map<String, dynamic>);

  Future<void> addPaper(String classId, String examId, {required String subject, required double maxMarks, double? passMarks}) =>
      api.post('/classes/$classId/exams/$examId/papers', {
        'subject': subject,
        'maxMarks': maxMarks,
        'passMarks': ?passMarks,
      });

  Future<void> deletePaper(String paperId) => api.delete('/papers/$paperId');

  Future<PaperMarks> paperMarks(String paperId) async =>
      PaperMarks.fromJson(await api.get('/papers/$paperId/marks') as Map<String, dynamic>);

  Future<int> saveMarks(String paperId, List<MarkEntry> marks) async {
    final r = await api.put('/papers/$paperId/marks', {
      'marks': [
        for (final m in marks) {'studentId': m.studentId, 'obtained': m.absent ? null : m.obtained, 'absent': m.absent},
      ],
    }) as Map<String, dynamic>;
    return (r['saved'] as num).toInt();
  }

  Future<void> saveRemark(String examId, String studentId, String remark) =>
      api.put('/exams/$examId/remarks/$studentId', {'remark': remark});

  // ---------------------------------------------------------------- syllabus

  Future<List<SyllabusSubject>> syllabus(String classId) async {
    final r = await api.get('/classes/$classId/syllabus') as Map<String, dynamic>;
    return (r['subjects'] as List).map((e) => SyllabusSubject.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> addTopic(String classId, {required String subject, required String title, String? term}) =>
      api.post('/classes/$classId/syllabus', {'subject': subject, 'title': title, if (term != null && term.isNotEmpty) 'term': term});

  Future<void> setTopicDone(String topicId, bool done) => api.patch('/syllabus/$topicId', {'done': done});

  Future<void> deleteTopic(String topicId) => api.delete('/syllabus/$topicId');
}

double? _d(Object? v) => v == null ? null : (v as num).toDouble();

/// "86.5" or "86"
String marksText(double n) => n == n.roundToDouble() ? n.toInt().toString() : n.toStringAsFixed(1);

class Exam {
  Exam({required this.id, required this.name, required this.startsOn, required this.endsOn, required this.published});
  final String id;
  final String name;
  final String startsOn;
  final String endsOn;
  final bool published;

  factory Exam.fromJson(Map<String, dynamic> j) => Exam(
        id: j['id'] as String,
        name: j['name'] as String,
        startsOn: (j['starts_on'] ?? j['startsOn']) as String,
        endsOn: (j['ends_on'] ?? j['endsOn']) as String,
        published: j['published_at'] != null || j['published'] == true,
      );
}

class ExamPaper {
  ExamPaper({required this.id, required this.subject, required this.maxMarks, required this.passMarks, required this.entered});
  final String id;
  final String subject;
  final double maxMarks;
  final double? passMarks;
  final int entered;
}

class ExamStudent {
  ExamStudent({
    required this.id,
    required this.name,
    required this.percent,
    required this.grade,
    required this.position,
    required this.passed,
    required this.complete,
    required this.remark,
  });
  final String id;
  final String name;
  final double? percent;
  final String? grade;
  final int? position;
  final bool? passed;
  final bool complete;
  final String? remark;

  String get initials => name.split(' ').where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join();
}

class ClassExam {
  ClassExam({required this.exam, required this.isClassTeacher, required this.papers, required this.students});
  final Exam exam;
  final bool isClassTeacher;
  final List<ExamPaper> papers;
  final List<ExamStudent> students;

  factory ClassExam.fromJson(Map<String, dynamic> j) => ClassExam(
        exam: Exam.fromJson(j['exam'] as Map<String, dynamic>),
        isClassTeacher: j['isClassTeacher'] as bool? ?? false,
        papers: [
          for (final p in (j['papers'] as List).cast<Map<String, dynamic>>())
            ExamPaper(
              id: p['id'] as String,
              subject: p['subject'] as String,
              maxMarks: _d(p['maxMarks'])!,
              passMarks: _d(p['passMarks']),
              entered: (p['entered'] as num).toInt(),
            ),
        ],
        students: [
          for (final s in (j['students'] as List).cast<Map<String, dynamic>>())
            ExamStudent(
              id: s['id'] as String,
              name: s['name'] as String,
              percent: _d(s['percent']),
              grade: s['grade'] as String?,
              position: (s['position'] as num?)?.toInt(),
              passed: s['passed'] as bool?,
              complete: s['complete'] as bool? ?? false,
              remark: s['remark'] as String?,
            ),
        ],
      );
}

class MarkEntry {
  MarkEntry({required this.studentId, required this.name, required this.admissionNo, this.obtained, this.absent = false});
  final String studentId;
  final String name;
  final String admissionNo;
  double? obtained;
  bool absent;

  bool get entered => absent || obtained != null;
  String get initials => name.split(' ').where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join();
}

class PaperMarks {
  PaperMarks({required this.id, required this.subject, required this.maxMarks, required this.published, required this.students});
  final String id;
  final String subject;
  final double maxMarks;
  final bool published;
  final List<MarkEntry> students;

  factory PaperMarks.fromJson(Map<String, dynamic> j) {
    final p = j['paper'] as Map<String, dynamic>;
    return PaperMarks(
      id: p['id'] as String,
      subject: p['subject'] as String,
      maxMarks: _d(p['maxMarks'])!,
      published: p['published'] as bool? ?? false,
      students: [
        for (final s in (j['students'] as List).cast<Map<String, dynamic>>())
          MarkEntry(
            studentId: s['id'] as String,
            name: s['name'] as String,
            admissionNo: s['admission_no'] as String,
            obtained: _d(s['obtained']),
            absent: s['absent'] as bool? ?? false,
          ),
      ],
    );
  }
}

class SyllabusTopic {
  SyllabusTopic({required this.id, required this.title, required this.term, required this.doneOn});
  final String id;
  final String title;
  final String? term;
  final String? doneOn;
}

class SyllabusSubject {
  SyllabusSubject({required this.subject, required this.done, required this.total, required this.topics});
  final String subject;
  final int done;
  final int total;
  final List<SyllabusTopic> topics;

  factory SyllabusSubject.fromJson(Map<String, dynamic> j) => SyllabusSubject(
        subject: j['subject'] as String,
        done: (j['done'] as num).toInt(),
        total: (j['total'] as num).toInt(),
        topics: [
          for (final t in (j['topics'] as List).cast<Map<String, dynamic>>())
            SyllabusTopic(id: t['id'] as String, title: t['title'] as String, term: t['term'] as String?, doneOn: t['doneOn'] as String?),
        ],
      );
}

List<String> get weekdays => [tr('Mon'), tr('Tue'), tr('Wed'), tr('Thu'), tr('Fri'), tr('Sat'), tr('Sun')];
List<String> get months => [tr('Jan'), tr('Feb'), tr('Mar'), tr('Apr'), tr('May'), tr('Jun'), tr('Jul'), tr('Aug'), tr('Sep'), tr('Oct'), tr('Nov'), tr('Dec')];

String isoDay(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// "Tue 8 Dec"
String dayLabel(String iso) {
  final d = DateTime.parse(iso);
  return '${weekdays[d.weekday - 1]} ${d.day} ${months[d.month - 1]}';
}
