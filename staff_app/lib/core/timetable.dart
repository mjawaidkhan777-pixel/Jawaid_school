import '../api/api_client.dart';
import '../l10n/l10n.dart';

/// "08:40" -> 520
int minutesOf(String hhmm) {
  final p = hhmm.split(':');
  return int.parse(p[0]) * 60 + int.parse(p[1]);
}

/// A bell time, "13:10" -> "1:10": 12-hour without AM/PM, as school timetables are printed.
String bellTime(String hhmm) {
  final p = hhmm.split(':');
  final h = int.parse(p[0]) % 12;
  return ltr('${h == 0 ? 12 : h}:${p[1]}');
}

List<String> get weekdayNames =>
    [tr('Monday'), tr('Tuesday'), tr('Wednesday'), tr('Thursday'), tr('Friday'), tr('Saturday'), tr('Sunday')];

class Bell {
  Bell({required this.position, this.label, required this.startsAt, required this.endsAt, required this.isBreak});
  final int position;
  final String? label;
  final String startsAt;
  final String endsAt;
  final bool isBreak;

  int get startMin => minutesOf(startsAt);
  int get endMin => minutesOf(endsAt);

  factory Bell.fromJson(Map<String, dynamic> j) => Bell(
        position: j['position'] as int,
        label: j['label'] as String?,
        startsAt: j['startsAt'] as String,
        endsAt: j['endsAt'] as String,
        isBreak: j['isBreak'] as bool? ?? false,
      );
}

/// A lesson this teacher gives: their own, or one they cover for an absent teacher ([coverFor] set).
class TeachingSlot {
  TeachingSlot({
    required this.weekday,
    required this.position,
    required this.subject,
    required this.classId,
    required this.className,
    this.room,
    this.isCover = false,
    this.coverFor,
  });
  final int weekday;
  final int position;
  final String subject;
  final String classId;
  final String className;
  final String? room;
  final bool isCover;
  final String? coverFor;

  factory TeachingSlot.fromJson(Map<String, dynamic> j) => TeachingSlot(
        weekday: j['weekday'] as int,
        position: j['position'] as int,
        subject: j['subject'] as String,
        classId: j['classId'] as String,
        className: j['className'] as String,
        room: j['room'] as String?,
      );
}

class Period {
  Period(this.bell, this.lesson, {this.away = false, this.coveredBy});
  final Bell bell;
  final TeachingSlot? lesson;

  /// The teacher is away for this period; [coveredBy] is who takes their lesson, once the office has arranged it.
  final bool away;
  final String? coveredBy;

  /// A lesson this teacher actually teaches (not one they are away for).
  bool get teaching => lesson != null && !away;
}

/// A time the teacher is away from school.
class Absence {
  Absence({required this.id, required this.startsOn, required this.endsOn, this.periods, this.reason, required this.selfReported});
  final String id;
  final String startsOn;
  final String endsOn;
  final List<int>? periods;
  final String? reason;
  final bool selfReported;

  bool covers(String isoDate, int position) =>
      startsOn.compareTo(isoDate) <= 0 && endsOn.compareTo(isoDate) >= 0 && (periods == null || periods!.contains(position));
  bool onDay(String isoDate) => startsOn.compareTo(isoDate) <= 0 && endsOn.compareTo(isoDate) >= 0;

  factory Absence.fromJson(Map<String, dynamic> j) => Absence(
        id: j['id'] as String,
        startsOn: j['startsOn'] as String,
        endsOn: j['endsOn'] as String,
        periods: (j['periods'] as List?)?.cast<int>(),
        reason: j['reason'] as String?,
        selfReported: j['selfReported'] as bool? ?? false,
      );
}

/// A lesson on a given date: one this teacher covers.
typedef DatedCover = ({String date, TeachingSlot lesson});

/// The teacher's week, with the school's "now" so the app can show the current and next lesson.
class TeacherWeek {
  TeacherWeek({
    required this.weekday,
    required this.time,
    required this.date,
    required this.days,
    required this.slots,
    required this.holidays,
    this.covers = const [],
    this.coveredBy = const [],
    this.away = const [],
    DateTime? loadedAt,
  }) : loadedAt = loadedAt ?? DateTime.now();
  final int weekday;
  final String time;
  final String date;
  final Map<int, List<Bell>> days;
  final List<TeachingSlot> slots;
  final List<({String title, String startsOn, String endsOn})> holidays;

  /// Lessons this teacher covers for absent colleagues, by date.
  final List<DatedCover> covers;

  /// Who covers this teacher's own lessons while they are away.
  final List<({String date, int position, String classId, String teacherName})> coveredBy;
  final List<Absence> away;
  final DateTime loadedAt;

  factory TeacherWeek.fromJson(Map<String, dynamic> j) {
    final now = j['now'] as Map<String, dynamic>;
    return TeacherWeek(
      weekday: now['weekday'] as int,
      time: now['time'] as String,
      date: now['date'] as String,
      days: {
        for (final d in (j['days'] as List).cast<Map<String, dynamic>>())
          d['weekday'] as int: [for (final b in (d['bells'] as List).cast<Map<String, dynamic>>()) Bell.fromJson(b)],
      },
      slots: [for (final s in (j['slots'] as List).cast<Map<String, dynamic>>()) TeachingSlot.fromJson(s)],
      holidays: [
        for (final h in (j['holidays'] as List? ?? const []).cast<Map<String, dynamic>>())
          (title: h['title'] as String, startsOn: h['startsOn'] as String, endsOn: h['endsOn'] as String),
      ],
      covers: [
        for (final c in (j['covers'] as List? ?? const []).cast<Map<String, dynamic>>())
          (
            date: c['date'] as String,
            lesson: TeachingSlot(
              weekday: DateTime.parse('${c['date']}T00:00:00Z').weekday,
              position: c['position'] as int,
              subject: c['subject'] as String,
              classId: c['classId'] as String,
              className: c['className'] as String,
              room: c['room'] as String?,
              isCover: true,
              coverFor: c['absentTeacherName'] as String?,
            ),
          ),
      ],
      coveredBy: [
        for (final c in (j['coveredBy'] as List? ?? const []).cast<Map<String, dynamic>>())
          (date: c['date'] as String, position: c['position'] as int, classId: c['classId'] as String, teacherName: c['teacherName'] as String),
      ],
      away: [for (final a in (j['away'] as List? ?? const []).cast<Map<String, dynamic>>()) Absence.fromJson(a)],
    );
  }

  /// Anything to show: the teacher's own lessons or a cover.
  bool get hasLessons => slots.isNotEmpty || covers.isNotEmpty;

  /// The absence that takes in this date, if any.
  Absence? awayOn(String isoDate) => away.where((a) => a.onDay(isoDate)).firstOrNull;

  /// Absences that are not over yet, soonest first.
  List<Absence> get upcomingAway => away.where((a) => a.endsOn.compareTo(date) >= 0).toList();

  List<int> get schoolDays => days.keys.toList()..sort();
  int get nowMin => minutesOf(time) + DateTime.now().difference(loadedAt).inMinutes;

  /// The day's periods on this week's date for [wd]: the teacher's own lessons, marked when they are away,
  /// and lessons they cover for others.
  List<Period> periodsOn(int wd) {
    final d = dateOf(wd);
    return [
      for (final b in days[wd] ?? const <Bell>[])
        if (b.isBreak)
          Period(b, null)
        else
          _period(b, wd, d),
    ];
  }

  Period _period(Bell b, int wd, String d) {
    final own = slots.where((s) => s.weekday == wd && s.position == b.position).firstOrNull;
    final isAway = away.any((a) => a.covers(d, b.position));
    if (own != null && isAway) {
      final by = coveredBy.where((c) => c.date == d && c.position == b.position && c.classId == own.classId).firstOrNull;
      return Period(b, own, away: true, coveredBy: by?.teacherName);
    }
    if (own != null) return Period(b, own);
    final cover = covers.where((c) => c.date == d && c.lesson.position == b.position).firstOrNull;
    return Period(b, cover?.lesson, away: isAway);
  }

  /// Lessons the teacher actually teaches that day, covers included.
  int lessonsOn(int wd) => periodsOn(wd).where((p) => p.teaching).length;

  String dateOf(int wd) =>
      DateTime.parse('${date}T00:00:00Z').add(Duration(days: wd - weekday)).toIso8601String().substring(0, 10);

  String? holidayOn(String isoDate) {
    for (final h in holidays) {
      if (h.startsOn.compareTo(isoDate) <= 0 && h.endsOn.compareTo(isoDate) >= 0) return h.title;
    }
    return null;
  }

  bool get schoolToday => (days[weekday]?.isNotEmpty ?? false) && holidayOn(date) == null;

  /// The lesson being taught now, today only.
  Period? get current {
    if (!schoolToday) return null;
    final m = nowMin;
    for (final p in periodsOn(weekday)) {
      if (p.teaching && p.bell.startMin <= m && m < p.bell.endMin) return p;
    }
    return null;
  }

  /// The teacher's next lesson today.
  Period? get next {
    if (!schoolToday) return null;
    final m = nowMin;
    for (final p in periodsOn(weekday)) {
      if (p.teaching && p.bell.startMin > m) return p;
    }
    return null;
  }

  /// Today while lessons are still ahead, otherwise the next school day.
  int get openingDay {
    final today = days[weekday];
    if (schoolToday && today != null && nowMin < today.last.endMin) return weekday;
    for (var i = 1; i <= 7; i++) {
      final wd = (weekday - 1 + i) % 7 + 1;
      if (days[wd]?.isNotEmpty ?? false) return wd;
    }
    return schoolDays.firstOrNull ?? weekday;
  }
}

class TimetableService {
  TimetableService(this.api);
  final ApiClient api;

  Future<TeacherWeek> myWeek() async => TeacherWeek.fromJson(await api.get('/teacher/timetable') as Map<String, dynamic>);

  /// Tells the office the teacher will be away (whole days). Returns how many of their lessons need cover.
  Future<int> reportAway({required String startsOn, required String endsOn, String? reason}) async {
    final r = await api.post('/cover/absences', {
      'startsOn': startsOn,
      'endsOn': endsOn,
      if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
    }) as Map<String, dynamic>;
    return r['lessons'] as int? ?? 0;
  }

  Future<void> cancelAway(String id) => api.delete('/cover/absences/$id');
}

/// A break's name as the school wrote it, in Urdu when it is one of the usual words.
String breakName(String? label) => switch (label?.trim().toLowerCase()) {
  null || '' || 'break' => tr('Break'),
  'lunch' || 'lunch break' => tr('Lunch break'),
  'assembly' => tr('Assembly'),
  _ => label!,
};
