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

/// A lesson this teacher gives.
class TeachingSlot {
  TeachingSlot({required this.weekday, required this.position, required this.subject, required this.classId, required this.className, this.room});
  final int weekday;
  final int position;
  final String subject;
  final String classId;
  final String className;
  final String? room;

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
  Period(this.bell, this.lesson);
  final Bell bell;
  final TeachingSlot? lesson;
}

/// The teacher's week, with the school's "now" so the app can show the current and next lesson.
class TeacherWeek {
  TeacherWeek({
    required this.weekday,
    required this.time,
    required this.date,
    required this.days,
    required this.slots,
    required this.holidays,
    DateTime? loadedAt,
  }) : loadedAt = loadedAt ?? DateTime.now();
  final int weekday;
  final String time;
  final String date;
  final Map<int, List<Bell>> days;
  final List<TeachingSlot> slots;
  final List<({String title, String startsOn, String endsOn})> holidays;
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
    );
  }

  List<int> get schoolDays => days.keys.toList()..sort();
  int get nowMin => minutesOf(time) + DateTime.now().difference(loadedAt).inMinutes;

  List<Period> periodsOn(int wd) => [
        for (final b in days[wd] ?? const <Bell>[])
          Period(b, b.isBreak ? null : slots.where((s) => s.weekday == wd && s.position == b.position).firstOrNull),
      ];

  int lessonsOn(int wd) => slots.where((s) => s.weekday == wd).length;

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
      if (p.lesson != null && p.bell.startMin <= m && m < p.bell.endMin) return p;
    }
    return null;
  }

  /// The teacher's next lesson today.
  Period? get next {
    if (!schoolToday) return null;
    final m = nowMin;
    for (final p in periodsOn(weekday)) {
      if (p.lesson != null && p.bell.startMin > m) return p;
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
}

/// A break's name as the school wrote it, in Urdu when it is one of the usual words.
String breakName(String? label) => switch (label?.trim().toLowerCase()) {
  null || '' || 'break' => tr('Break'),
  'lunch' || 'lunch break' => tr('Lunch break'),
  'assembly' => tr('Assembly'),
  _ => label!,
};
