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

String _lessonLine(TeachingSlot l) => [
  l.className,
  if (l.isCover) l.coverFor != null ? tr('Cover for {0}', [l.coverFor!]) : tr('Cover'),
  l.subject,
  if (l.room != null) l.room!,
].join(' · ');

/// "2026-12-10" + 1 day
String _addDays(String iso, int n) => DateTime.parse('${iso}T00:00:00Z').add(Duration(days: n)).toIso8601String().substring(0, 10);

/// "Thu 10 Dec"
String _shortDate(String iso) => dayLabel(iso);

/// "Whole day" / "Periods 6, 7 and 8", with the dates when it is more than one day.
String _absenceText(Absence a) {
  final when = a.periods == null
      ? tr('Whole day')
      : a.periods!.length == 1
      ? tr('Period {0}', [ltr('${a.periods!.first}')])
      : tr('Periods {0}', [ltr(a.periods!.join(', '))]);
  return [
    when,
    if (a.startsOn != a.endsOn) tr('{0} to {1}', [_shortDate(a.startsOn), _shortDate(a.endsOn)]),
    if (a.reason != null) a.reason!,
  ].join(' · ');
}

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
    if (w == null || (!w.hasLessons && w.awayOn(w.date) == null)) return const SizedBox.shrink();
    final now = w.current;
    final next = w.next;
    final today = w.periodsOn(w.weekday);
    final left = today.where((p) => p.teaching && p.bell.endMin > w.nowMin).length;
    final awayToday = w.schoolToday ? w.awayOn(w.date) : null;
    final mine = today.where((p) => p.away && p.lesson != null).toList();
    final (IconData icon, Color color, String title, String text) = switch (now) {
      _ when awayToday != null && awayToday.periods == null => (
        Icons.event_busy_outlined,
        warnAmber,
        tr('You are away today'),
        mine.isEmpty
            ? tr('You have no lessons today')
            : tr('{0} of {1} lessons have a cover teacher', [ltr('${mine.where((p) => p.coveredBy != null).length}'), ltr('${mine.length}')]),
      ),
      final Period p => (
        Icons.co_present_outlined,
        okGreen,
        tr('Now: {0}', [p.lesson!.className]),
        [
          if (p.lesson!.isCover) tr('Cover'),
          tr('{0} until {1}', [p.lesson!.subject, bellTime(p.bell.endsAt)]),
          if (next != null) tr('Next: {0} at {1}', [next.lesson!.className, bellTime(next.bell.startsAt)]),
        ].join(' · '),
      ),
      null when next != null => (
        Icons.schedule,
        accent,
        tr('Next: {0} at {1}', [next.lesson!.className, bellTime(next.bell.startsAt)]),
        [_lessonLine(next.lesson!), plural(left, '{0} lesson left today', '{0} lessons left today')].join(' · '),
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
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MyTimetableScreen(teaching: widget.teaching))),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: color.withValues(alpha: 0.12),
                  child: Icon(icon, color: color, size: 28),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('My timetable'),
                        style: const TextStyle(color: Colors.black54, fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                      const SizedBox(height: 2),
                      Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      Text(text, style: const TextStyle(color: Colors.black54)),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right),
              ],
            ),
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

  Future<void> _reportAway(TeacherWeek week) async {
    final lessons = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AwaySheet(week: week, svc: _svc),
    );
    if (lessons == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          lessons == 0
              ? tr('The office has been told.')
              : plural(
                  lessons,
                  'The office has been told and will arrange cover for {0} lesson.',
                  'The office has been told and will arrange cover for {0} lessons.',
                ),
        ),
      ),
    );
    setState(() {
      _data = _load();
    });
  }

  Future<void> _cancelAway(Absence a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Cancel this absence?')),
        content: Text(tr('The office is told, and any cover arranged for you is cancelled.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Keep it'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Cancel absence'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _svc.cancelAway(a.id);
      if (!mounted) return;
      setState(() {
        _data = _load();
      });
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('My timetable')),
        actions: [
          FutureBuilder(
            future: _data,
            builder: (context, snap) => snap.data == null
                ? const SizedBox.shrink()
                : TextButton.icon(
                    onPressed: () => _reportAway(snap.data!.$1),
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    icon: const Icon(Icons.event_busy_outlined),
                    label: Text(tr('I will be away')),
                  ),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: FutureBuilder(
        future: _data,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.wifi_off, size: 48, color: badRed),
                    const SizedBox(height: 12),
                    Text(errorText(snap.error!), textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => setState(() {
                        _data = _load();
                      }),
                      child: Text(tr('Retry')),
                    ),
                  ],
                ),
              ),
            );
          }
          final d = snap.data;
          if (d == null) return const Center(child: CircularProgressIndicator());
          final (week, classes) = d;
          if ((!week.hasLessons && week.away.isEmpty) || week.schoolDays.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 36,
                      backgroundColor: accent.withValues(alpha: 0.12),
                      child: const Icon(Icons.schedule, size: 36, color: accent),
                    ),
                    const SizedBox(height: 16),
                    Text(tr('No lessons yet'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    Text(
                      tr('The school office fills in the timetable. Your lessons will show here.'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.black54),
                    ),
                  ],
                ),
              ),
            );
          }
          return _Week(week: week, classes: classes, teaching: widget.teaching, onCancelAway: _cancelAway);
        },
      ),
    );
  }
}

class _Week extends StatefulWidget {
  const _Week({required this.week, required this.classes, required this.teaching, required this.onCancelAway});
  final TeacherWeek week;
  final List<TeacherClass> classes;
  final Teaching teaching;
  final void Function(Absence) onCancelAway;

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
    final colorOf = _classColors([...w.slots.map((s) => s.className), ...w.covers.map((c) => c.lesson.className)]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: Colors.white,
          child: TabBar(
            controller: _tabs,
            labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
            tabs: [
              for (final wd in w.schoolDays)
                Tab(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(weekdays[wd - 1]),
                      const SizedBox(height: 3),
                      Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: wd == w.weekday ? accent : Colors.transparent),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(controller: _tabs, children: [for (final wd in w.schoolDays) _day(context, w, wd, colorOf)]),
        ),
      ],
    );
  }

  Widget _day(BuildContext context, TeacherWeek w, int wd, Color Function(String) colorOf) {
    final periods = w.periodsOn(wd);
    final holiday = w.holidayOn(w.dateOf(wd));
    final isToday = wd == w.weekday;
    final now = w.nowMin;
    final lessons = w.lessonsOn(wd);
    final away = holiday == null ? w.awayOn(w.dateOf(wd)) : null;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      children: [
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
        if (away != null) _awayBanner(context, w, away),
        for (final p in periods)
          Opacity(
            opacity: holiday != null || (isToday && p.bell.endMin <= now) ? 0.5 : 1,
            child: _row(context, p, colorOf, holiday == null && isToday && p.bell.startMin <= now && now < p.bell.endMin),
          ),
      ],
    );
  }

  Widget _awayBanner(BuildContext context, TeacherWeek w, Absence a) {
    return Card(
      color: const Color(0xFFFFF8E6),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 8, 12),
        child: Row(
          children: [
            const Icon(Icons.event_busy_outlined, color: warnAmber),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr('You are away'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                  const SizedBox(height: 2),
                  Text(_absenceText(a), style: const TextStyle(color: Colors.black54)),
                ],
              ),
            ),
            if (a.selfReported && a.endsOn.compareTo(w.date) >= 0) TextButton(onPressed: () => widget.onCancelAway(a), child: Text(tr('Cancel'))),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, Period p, Color Function(String) colorOf, bool isNow) {
    final times = SizedBox(
      width: 50,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(bellTime(p.bell.startsAt), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          Text(
            bellTime(p.bell.endsAt),
            style: const TextStyle(color: Colors.black45, fontWeight: FontWeight.w600, fontSize: 12.5),
          ),
        ],
      ),
    );
    if (p.bell.isBreak) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            times,
            const SizedBox(width: 8),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(color: const Color(0xFFEFF2F5), borderRadius: BorderRadius.circular(12)),
                child: Row(
                  children: [
                    const Icon(Icons.free_breakfast_outlined, size: 18, color: Colors.black45),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        breakName(p.bell.label),
                        style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.black54),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }
    final l = p.lesson;
    if (l == null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            times,
            const SizedBox(width: 8),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFDDE2E8)),
                ),
                child: Text(
                  tr('Free'),
                  style: const TextStyle(color: Colors.black38, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      );
    }
    final color = p.away
        ? Colors.blueGrey
        : l.isCover
        ? warnAmber
        : colorOf(l.className);
    final cls = p.away ? null : widget.classes.where((c) => c.id == l.classId).firstOrNull;
    final detail = p.away
        ? (p.coveredBy != null ? tr('{0} is covering', [p.coveredBy!]) : tr('The office is arranging cover'))
        : [
            if (l.isCover && l.coverFor != null) tr('Cover for {0}', [l.coverFor!]),
            l.subject,
            if (l.room != null) l.room!,
          ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.only(top: 12), child: times),
          const SizedBox(width: 8),
          Expanded(
            child: Material(
              color: color.withValues(alpha: 0.07),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: isNow && !p.away ? accent : color.withValues(alpha: 0.25), width: isNow && !p.away ? 2 : 1),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: cls == null
                    ? null
                    : () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ClassScreen(teaching: widget.teaching, cls: cls),
                        ),
                      ),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(width: 5, color: color),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 8, 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      p.away ? '${l.className} · ${l.subject}' : l.className,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 16.5,
                                        color: p.away ? Colors.black45 : null,
                                        decoration: p.away ? TextDecoration.lineThrough : null,
                                      ),
                                    ),
                                  ),
                                  if (l.isCover) _chip(tr('Cover'), warnAmber),
                                  if (p.away) _chip(tr('Away'), Colors.blueGrey),
                                  if (isNow && !p.away)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                      decoration: BoxDecoration(color: okGreen.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(99)),
                                      child: Text(
                                        tr('Now'),
                                        style: const TextStyle(color: okGreen, fontWeight: FontWeight.w800, fontSize: 12.5),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                detail,
                                style: TextStyle(color: p.away ? Colors.black54 : Colors.black87, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (cls != null)
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 6),
                          child: Icon(Icons.chevron_right, color: Colors.black38),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Widget _chip(String text, Color color) => Container(
  margin: const EdgeInsetsDirectional.only(start: 6),
  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
  decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(99)),
  child: Text(
    text,
    style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12.5),
  ),
);

/// "I will be away": today, tomorrow or several days, with an optional reason for the office.
class _AwaySheet extends StatefulWidget {
  const _AwaySheet({required this.week, required this.svc});
  final TeacherWeek week;
  final TimetableService svc;

  @override
  State<_AwaySheet> createState() => _AwaySheetState();
}

class _AwaySheetState extends State<_AwaySheet> {
  late String _from = _firstChoice;
  late String _to = _from;
  int _choice = 0; // 0 today, 1 next school day, 2 several days
  final _reason = TextEditingController();
  bool _busy = false;
  String? _error;

  String get _today => widget.week.date;

  /// The next day with bells after today.
  String get _nextSchoolDay {
    for (var i = 1; i <= 7; i++) {
      final d = _addDays(_today, i);
      if (widget.week.days[DateTime.parse('${d}T00:00:00Z').weekday]?.isNotEmpty ?? false) return d;
    }
    return _addDays(_today, 1);
  }

  String get _firstChoice => _today;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _pickRange() async {
    final first = DateTime.parse('${_today}T00:00:00');
    final r = await showDateRangePicker(
      context: context,
      firstDate: first,
      lastDate: first.add(const Duration(days: 120)),
      initialDateRange: DateTimeRange(start: DateTime.parse('${_from}T00:00:00'), end: DateTime.parse('${_to}T00:00:00')),
      helpText: tr('Days you will be away'),
    );
    if (r == null) return;
    String iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    setState(() {
      _choice = 2;
      _from = iso(r.start);
      _to = iso(r.end);
    });
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final n = await widget.svc.reportAway(startsOn: _from, endsOn: _to, reason: _reason.text);
      if (mounted) Navigator.pop(context, n);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tomorrow = _nextSchoolDay;
    Widget option(int i, String label, String sub, VoidCallback onTap) {
      final on = _choice == i;
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: on ? accent.withValues(alpha: 0.08) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: on ? accent : const Color(0xFFDDE2E8), width: on ? 2 : 1),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Icon(on ? Icons.radio_button_checked : Icons.radio_button_off, color: on ? accent : Colors.black38),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        Text(sub, style: const TextStyle(color: Colors.black54)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(tr('I will be away'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(tr('The office is told and arranges cover for your lessons.'), style: const TextStyle(color: Colors.black54)),
            const SizedBox(height: 16),
            option(
              0,
              tr('Today'),
              _shortDate(_today),
              () => setState(() {
                _choice = 0;
                _from = _to = _today;
              }),
            ),
            option(
              1,
              tr('Next school day'),
              _shortDate(tomorrow),
              () => setState(() {
                _choice = 1;
                _from = _to = tomorrow;
              }),
            ),
            option(2, tr('Several days'), _choice == 2 ? tr('{0} to {1}', [_shortDate(_from), _shortDate(_to)]) : tr('Choose the days'), _pickRange),
            const SizedBox(height: 8),
            TextField(
              controller: _reason,
              maxLength: 200,
              decoration: InputDecoration(labelText: tr('Reason (optional)'), helperText: tr('Only the office sees this')),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(_error!, style: const TextStyle(color: badRed)),
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _busy ? null : _send,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              icon: _busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.send_outlined),
              label: Text(tr('Tell the office')),
            ),
          ],
        ),
      ),
    );
  }
}
