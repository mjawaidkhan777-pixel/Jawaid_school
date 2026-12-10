import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../core/teaching.dart';
import '../core/timetable.dart';
import '../l10n/l10n.dart';
import '../widgets/common.dart';
import 'class_screen.dart';

const _palette = [
  Color(0xFF2563EB),
  Color(0xFF059669),
  Color(0xFFD97706),
  Color(0xFF7C3AED),
  Color(0xFFDB2777),
  Color(0xFF0891B2),
  Color(0xFFCA8A04),
  Color(0xFF4F46E5),
];

/// One colour per class, in a steady order.
Color Function(String) _classColors(Iterable<String> names) {
  final order = names.toSet().toList()..sort();
  return (n) => _palette[order.indexOf(n).clamp(0, 99) % _palette.length];
}

String _lessonLine(TeachingSlot l) => [l.className, l.subject, if (l.room != null) l.room!].join(' · ');

/// On the home screen: what the teacher is teaching now, or next.
class TodayLessonsCard extends StatefulWidget {
  const TodayLessonsCard({super.key, required this.teaching});
  final Teaching teaching;

  @override
  State<TodayLessonsCard> createState() => _TodayLessonsCardState();
}

class _TodayLessonsCardState extends State<TodayLessonsCard> {
  late final TimetableService _svc = TimetableService(AppScope.of(context).session.api);
  TeacherWeek? _week;
  Timer? _tick;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_tick == null) {
      _load();
      _tick = Timer.periodic(const Duration(minutes: 1), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  Future<void> _load() async {
    try {
      final w = await _svc.myWeek();
      if (mounted) setState(() => _week = w);
    } catch (_) {
      // The timetable is extra: without it the home screen still works.
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = _week;
    if (w == null || w.slots.isEmpty) return const SizedBox.shrink();
    final now = w.current;
    final next = w.next;
    final left = w.periodsOn(w.weekday).where((p) => p.lesson != null && p.bell.endMin > w.nowMin).length;
    final (IconData icon, Color color, String title, String text) = switch (now) {
      final Period p => (
          Icons.co_present_outlined,
          okGreen,
          tr('Now: {0}', [p.lesson!.className]),
          [
            tr('{0} until {1}', [p.lesson!.subject, bellTime(p.bell.endsAt)]),
            if (next != null) tr('Next: {0} at {1}', [next.lesson!.className, bellTime(next.bell.startsAt)]),
          ].join(' · '),
        ),
      null when next != null => (
          Icons.schedule,
          accent,
          tr('Next: {0} at {1}', [next.lesson!.className, bellTime(next.bell.startsAt)]),
          [
            _lessonLine(next.lesson!),
            plural(left, '{0} lesson left today', '{0} lessons left today'),
          ].join(' · '),
        ),
      _ => (
          Icons.event_available_outlined,
          Colors.blueGrey,
          w.schoolToday && w.lessonsOn(w.weekday) > 0 ? tr('No more lessons today') : tr('No lessons today'),
          tr('See your week'),
        ),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => MyTimetableScreen(teaching: widget.teaching)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(children: [
              CircleAvatar(radius: 28, backgroundColor: color.withValues(alpha: 0.12), child: Icon(icon, color: color, size: 28)),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('My timetable'), style: const TextStyle(color: Colors.black54, fontWeight: FontWeight.w700, fontSize: 13)),
                  const SizedBox(height: 2),
                  Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(text, style: const TextStyle(color: Colors.black54)),
                ]),
              ),
              const Icon(Icons.chevron_right),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The teacher's week, day by day. Tapping a lesson opens that class.
class MyTimetableScreen extends StatefulWidget {
  const MyTimetableScreen({super.key, required this.teaching});
  final Teaching teaching;

  @override
  State<MyTimetableScreen> createState() => _MyTimetableScreenState();
}

class _MyTimetableScreenState extends State<MyTimetableScreen> {
  late final TimetableService _svc = TimetableService(AppScope.of(context).session.api);
  Future<(TeacherWeek, List<TeacherClass>)>? _data;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _data ??= _load();
  }

  Future<(TeacherWeek, List<TeacherClass>)> _load() async {
    final r = await Future.wait([_svc.myWeek(), widget.teaching.classes()]);
    return (r[0] as TeacherWeek, (r[1] as ({String today, List<TeacherClass> classes})).classes);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('My timetable'))),
      body: FutureBuilder(
        future: _data,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.wifi_off, size: 48, color: badRed),
                  const SizedBox(height: 12),
                  Text(errorText(snap.error!), textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: () => setState(() => _data = _load()), child: Text(tr('Retry'))),
                ]),
              ),
            );
          }
          final d = snap.data;
          if (d == null) return const Center(child: CircularProgressIndicator());
          final (week, classes) = d;
          if (week.slots.isEmpty || week.schoolDays.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  CircleAvatar(radius: 36, backgroundColor: accent.withValues(alpha: 0.12), child: const Icon(Icons.schedule, size: 36, color: accent)),
                  const SizedBox(height: 16),
                  Text(tr('No lessons yet'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  Text(tr('The school office fills in the timetable. Your lessons will show here.'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
                ]),
              ),
            );
          }
          return _Week(week: week, classes: classes, teaching: widget.teaching);
        },
      ),
    );
  }
}

class _Week extends StatefulWidget {
  const _Week({required this.week, required this.classes, required this.teaching});
  final TeacherWeek week;
  final List<TeacherClass> classes;
  final Teaching teaching;

  @override
  State<_Week> createState() => _WeekState();
}

class _WeekState extends State<_Week> with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    final days = widget.week.schoolDays;
    _tabs = TabController(length: days.length, vsync: this, initialIndex: days.indexOf(widget.week.openingDay).clamp(0, days.length - 1));
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.week;
    final colorOf = _classColors(w.slots.map((s) => s.className));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Material(
        color: Colors.white,
        child: TabBar(
          controller: _tabs,
          labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
          tabs: [
            for (final wd in w.schoolDays)
              Tab(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(weekdays[wd - 1]),
                  const SizedBox(height: 3),
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: wd == w.weekday ? accent : Colors.transparent),
                  ),
                ]),
              ),
          ],
        ),
      ),
      Expanded(
        child: TabBarView(controller: _tabs, children: [
          for (final wd in w.schoolDays) _day(context, w, wd, colorOf),
        ]),
      ),
    ]);
  }

  Widget _day(BuildContext context, TeacherWeek w, int wd, Color Function(String) colorOf) {
    final periods = w.periodsOn(wd);
    final holiday = w.holidayOn(w.dateOf(wd));
    final isToday = wd == w.weekday;
    final now = w.nowMin;
    final lessons = w.lessonsOn(wd);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 40), children: [
      Text(
        [
          isToday ? tr('Today') : weekdayNames[wd - 1],
          plural(lessons, '{0} lesson', '{0} lessons'),
          if (periods.isNotEmpty) ltr('${bellTime(periods.first.bell.startsAt)} – ${bellTime(periods.last.bell.endsAt)}'),
        ].join(' · '),
        style: const TextStyle(color: Colors.black54, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 12),
      if (holiday != null)
        Card(
          color: const Color(0xFFFFF8E6),
          child: ListTile(
            leading: const Icon(Icons.beach_access, color: warnAmber),
            title: Text(tr('Holiday: {0}. No lessons on this day.', [holiday]), style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ),
      for (final p in periods)
        Opacity(
          opacity: holiday != null || (isToday && p.bell.endMin <= now) ? 0.5 : 1,
          child: _row(context, p, colorOf, holiday == null && isToday && p.bell.startMin <= now && now < p.bell.endMin),
        ),
    ]);
  }

  Widget _row(BuildContext context, Period p, Color Function(String) colorOf, bool isNow) {
    final times = SizedBox(
      width: 50,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(bellTime(p.bell.startsAt), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        Text(bellTime(p.bell.endsAt), style: const TextStyle(color: Colors.black45, fontWeight: FontWeight.w600, fontSize: 12.5)),
      ]),
    );
    if (p.bell.isBreak) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          times,
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(color: const Color(0xFFEFF2F5), borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                const Icon(Icons.free_breakfast_outlined, size: 18, color: Colors.black45),
                const SizedBox(width: 8),
                Expanded(child: Text(breakName(p.bell.label), style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.black54))),
              ]),
            ),
          ),
        ]),
      );
    }
    final l = p.lesson;
    if (l == null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          times,
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFDDE2E8)),
              ),
              child: Text(tr('Free'), style: const TextStyle(color: Colors.black38, fontWeight: FontWeight.w700)),
            ),
          ),
        ]),
      );
    }
    final color = colorOf(l.className);
    final cls = widget.classes.where((c) => c.id == l.classId).firstOrNull;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 12), child: times),
        const SizedBox(width: 8),
        Expanded(
          child: Material(
            color: color.withValues(alpha: 0.07),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: isNow ? accent : color.withValues(alpha: 0.25), width: isNow ? 2 : 1),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: cls == null
                  ? null
                  : () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ClassScreen(teaching: widget.teaching, cls: cls))),
              child: IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Container(width: 5, color: color),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 8, 10),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text(l.className, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5))),
                          if (isNow)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                              decoration: BoxDecoration(color: okGreen.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(99)),
                              child: Text(tr('Now'), style: const TextStyle(color: okGreen, fontWeight: FontWeight.w800, fontSize: 12.5)),
                            ),
                        ]),
                        const SizedBox(height: 2),
                        Text([l.subject, if (l.room != null) l.room!].join(' · '), style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.w600)),
                      ]),
                    ),
                  ),
                  if (cls != null) const Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Icon(Icons.chevron_right, color: Colors.black38)),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
