import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../l10n/l10n.dart';
import '../ui/kit.dart';
import '../ui/tokens.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import 'academics_ui.dart';

/// Soft, clearly different colours for subjects, given in a steady order.
const _subjectColors = [
  Color(0xFF2563EB),
  Color(0xFF059669),
  Color(0xFFD97706),
  Color(0xFF7C3AED),
  Color(0xFFDB2777),
  Color(0xFF0891B2),
  Color(0xFFCA8A04),
  Color(0xFFC026D3),
  Color(0xFF16A34A),
  Color(0xFF4F46E5),
  Color(0xFFEA580C),
  Color(0xFF9333EA),
];

Color Function(String) subjectPalette(Iterable<String> subjects) {
  final order = subjects.toSet().toList()..sort();
  return (s) => _subjectColors[order.indexOf(s).clamp(0, 999) % _subjectColors.length];
}

/// "Tomorrow" or the weekday's name, as seen from today.
String _dayWord(Timetable t, int wd) => wd == t.weekday % 7 + 1 ? tr('Tomorrow') : weekdayName(wd);

/// One line about the child's school day, for the child's page.
String timetableSummary(Timetable t) {
  if (t.isEmpty) return tr('Not added yet');
  final c = t.current;
  if (c?.lesson != null) return tr('Now: {0} · until {1}', [c!.lesson!.subject, ltr(clock(c.bell.endsAt))]);
  if (c != null && c.bell.isBreak) return tr('Break until {0}', [ltr(clock(c.bell.endsAt))]);
  final n = t.nextToday;
  if (n != null) return tr('Next: {0} at {1}', [n.lesson!.subject, ltr(clock(n.bell.startsAt))]);
  final nd = t.nextSchoolDay;
  if (nd == null) return tr('No lessons this week');
  final first = t.periodsOn(nd).where((p) => p.lesson != null).firstOrNull;
  if (first == null) return tr('No lessons this week');
  return tr('{0}: {1} from {2}', [_dayWord(t, nd), first.lesson!.subject, ltr(clock(first.bell.startsAt))]);
}

/// A child's week at school: what is on now, then day by day.
class TimetableScreen extends StatefulWidget {
  const TimetableScreen({super.key, this.childId});
  final String? childId;

  @override
  State<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends State<TimetableScreen> {
  List<Child>? _children;
  String? _child;
  Future<Timetable>? _data;
  Object? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_children == null && _error == null) _loadChildren();
  }

  Future<void> _loadChildren() async {
    try {
      final kids = await AppScope.of(context).repo.children();
      if (!mounted) return;
      setState(() {
        _children = kids;
        _child = widget.childId ?? (kids.isEmpty ? null : kids.first.id);
        _load();
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _load() {
    final c = _child;
    if (c != null) _data = AppScope.of(context).repo.timetable(c);
  }

  @override
  Widget build(BuildContext context) {
    final kids = _children;
    final index = kids?.indexWhere((c) => c.id == _child) ?? -1;
    final child = index < 0 ? null : kids![index];
    final color = index < 0 ? Theme.of(context).colorScheme.primary : AppColors.kid(index);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Timetable'))),
      body: _error != null
          ? Center(
              child: EmptyState(
                icon: Icons.wifi_off_rounded,
                title: tr('Could not load'),
                message: errorText(_error!),
              ),
            )
          : kids == null
          ? const SkeletonList()
          : child == null
          ? Center(
              child: EmptyState(
                icon: Icons.family_restroom_rounded,
                title: tr('No children linked yet'),
                message: tr('Please ask the school office to link your children to this account.'),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (kids.length > 1) ...[
                  const SizedBox(height: 4),
                  ChildSwitcher(
                    children: kids,
                    selected: _child,
                    onSelect: (id) => setState(() {
                      _child = id;
                      _load();
                    }),
                  ),
                ],
                Expanded(
                  child: FutureBuilder<Timetable>(
                    future: _data,
                    builder: (context, snap) {
                      if (snap.hasError) {
                        return Padding(
                          padding: const EdgeInsets.all(Gap.page),
                          child: Surface(
                            child: EmptyState(
                              icon: Icons.wifi_off_rounded,
                              title: tr('Could not load'),
                              message: errorText(snap.error!),
                              action: FilledButton.tonal(
                                onPressed: () => setState(_load),
                                child: Text(tr('Try again')),
                              ),
                            ),
                          ),
                        );
                      }
                      final t = snap.data;
                      if (t == null || snap.connectionState != ConnectionState.done) {
                        return const SkeletonList();
                      }
                      if (t.isEmpty || t.schoolDays.isEmpty) {
                        return ListView(
                          padding: const EdgeInsets.all(Gap.page),
                          children: [
                            Surface(
                              child: EmptyState(
                                icon: Icons.schedule_rounded,
                                title: tr('No timetable yet'),
                                message: tr('The school has not added {0}\'s timetable yet.', [child.firstName]),
                              ),
                            ),
                          ],
                        );
                      }
                      return _Week(key: ValueKey(child.id), t: t, child: child, color: color);
                    },
                  ),
                ),
              ],
            ),
    );
  }
}

class _Week extends StatefulWidget {
  const _Week({super.key, required this.t, required this.child, required this.color});
  final Timetable t;
  final Child child;
  final Color color;

  @override
  State<_Week> createState() => _WeekState();
}

class _WeekState extends State<_Week> with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    final days = widget.t.schoolDays;
    _tabs = TabController(
      length: days.length,
      vsync: this,
      initialIndex: days.indexOf(widget.t.openingDay).clamp(0, days.length - 1),
    );
    // Keep "now" moving while the screen is open.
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
    final t = widget.t;
    final colorOf = subjectPalette(t.lessons.map((l) => l.subject));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.md, Gap.page, Gap.sm),
          child: _NowCard(t: t, child: widget.child, color: widget.color),
        ),
        TabBar(
          controller: _tabs,
          labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
          unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
          tabs: [
            for (final wd in t.schoolDays)
              Tab(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(weekdayShort(wd)),
                    const SizedBox(height: 3),
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: wd == t.weekday ? widget.color : Colors.transparent,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              for (final wd in t.schoolDays) _DayList(t: t, weekday: wd, colorOf: colorOf, accent: widget.color),
            ],
          ),
        ),
      ],
    );
  }
}

/// What is happening at school right now, in the child's colour.
class _NowCard extends StatelessWidget {
  const _NowCard({required this.t, required this.child, required this.color});
  final Timetable t;
  final Child child;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final white = Colors.white;
    final soft = Colors.white.withValues(alpha: 0.82);
    final c = t.current;
    final next = t.nextToday;
    final holiday = t.holidayOn(t.date);
    final today = t.periodsOn(t.weekday);

    String eyebrow;
    String title;
    String? line;
    double? progress;
    IconData icon;

    String upcoming() {
      final nd = t.nextSchoolDay;
      final first = nd == null ? null : t.periodsOn(nd).where((p) => p.lesson != null).firstOrNull;
      if (nd == null || first == null) return '';
      return tr('{0}: {1} at {2}', [_dayWord(t, nd), first.lesson!.subject, ltr(clock(first.bell.startsAt))]);
    }

    if (holiday != null) {
      icon = Icons.beach_access_rounded;
      eyebrow = tr('No school today');
      title = holiday;
      line = upcoming();
    } else if (today.isEmpty) {
      icon = Icons.weekend_rounded;
      eyebrow = tr('No school today');
      title = weekdayName(t.weekday);
      line = upcoming();
    } else if (c != null) {
      progress = ((t.nowMin - c.bell.startMin) / (c.bell.endMin - c.bell.startMin)).clamp(0.0, 1.0);
      if (c.lesson != null) {
        icon = Icons.play_circle_fill_rounded;
        eyebrow = tr('Now · until {0}', [ltr(clock(c.bell.endsAt))]);
        title = c.lesson!.subject;
      } else if (c.bell.isBreak) {
        icon = Icons.free_breakfast_rounded;
        eyebrow = tr('Now · until {0}', [ltr(clock(c.bell.endsAt))]);
        title = breakName(c.bell.label);
      } else {
        icon = Icons.self_improvement_rounded;
        eyebrow = tr('Now · until {0}', [ltr(clock(c.bell.endsAt))]);
        title = tr('Free period');
      }
      line = next == null ? tr('Last lesson of the day') : tr('Next: {0} at {1}', [next.lesson!.subject, ltr(clock(next.bell.startsAt))]);
    } else if (t.nowMin < today.first.bell.startMin) {
      icon = Icons.wb_twilight_rounded;
      eyebrow = tr('School starts at {0}', [ltr(clock(today.first.bell.startsAt))]);
      title = next?.lesson?.subject ?? tr('Timetable');
      line = plural(today.where((p) => p.lesson != null).length, '{0} lesson today', '{0} lessons today');
    } else {
      icon = Icons.home_rounded;
      eyebrow = tr('School is over for today');
      final nd = t.nextSchoolDay;
      final first = nd == null ? null : t.periodsOn(nd).where((p) => p.lesson != null).firstOrNull;
      title = nd == null || first == null ? tr('No lessons this week') : '${_dayWord(t, nd)}: ${first.lesson!.subject}';
      line = first == null ? null : tr('First lesson at {0}', [ltr(clock(first.bell.startsAt))]);
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.card),
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [shade(color, 0.04), shade(color, -0.14)],
        ),
        boxShadow: softShadow,
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(15)),
            child: Icon(icon, color: white, size: 26),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(eyebrow, style: TextStyle(color: soft, fontWeight: FontWeight.w700, fontSize: 12.5)),
                const SizedBox(height: 2),
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: white, fontWeight: FontWeight.w800, fontSize: 20, height: 1.2),
                ),
                if (progress != null) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 5,
                      color: white,
                      backgroundColor: Colors.white.withValues(alpha: 0.22),
                    ),
                  ),
                ],
                if (line != null && line.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(line, style: TextStyle(color: soft, fontWeight: FontWeight.w600, fontSize: 13)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DayList extends StatelessWidget {
  const _DayList({required this.t, required this.weekday, required this.colorOf, required this.accent});
  final Timetable t;
  final int weekday;
  final Color Function(String) colorOf;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final periods = t.periodsOn(weekday);
    final date = t.dateOf(weekday);
    final holiday = t.holidayOn(date);
    final isToday = weekday == t.weekday;
    final now = t.nowMin;
    final lessons = periods.where((p) => p.lesson != null).length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.lg, Gap.page, 40),
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 4, bottom: Gap.md),
          child: Text(
            [
              isToday ? tr('Today') : weekdayName(weekday),
              plural(lessons, '{0} lesson', '{0} lessons'),
              if (periods.isNotEmpty) clockSpan(periods.first.bell.startsAt, periods.last.bell.endsAt),
            ].join(' · '),
            style: Theme.of(context).textTheme.labelLarge?.copyWith(color: AppColors.muted),
          ),
        ),
        if (holiday != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.md),
            child: Surface(
              color: AppColors.warningSoft,
              child: Row(
                children: [
                  const Icon(Icons.beach_access_rounded, color: AppColors.warning),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      tr('Holiday: {0}. No lessons on this day.', [holiday]),
                      style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink2),
                    ),
                  ),
                ],
              ),
            ),
          ),
        for (final p in periods)
          Opacity(
            opacity: holiday != null || (isToday && p.bell.endMin <= now) ? 0.5 : 1,
            child: p.bell.isBreak
                ? _BreakRow(bell: p.bell)
                : _LessonRow(
                    period: p,
                    color: p.lesson == null ? AppColors.faint : colorOf(p.lesson!.subject),
                    now: holiday == null && isToday && p.bell.startMin <= now && now < p.bell.endMin,
                    accent: accent,
                  ),
          ),
      ],
    );
  }
}

class _Times extends StatelessWidget {
  const _Times(this.bell);
  final Bell bell;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 52,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          clock(bell.startsAt),
          textAlign: latinAlign,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppColors.ink, fontFeatures: tabular),
        ),
        Text(
          clock(bell.endsAt),
          textAlign: latinAlign,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5, color: AppColors.faint, fontFeatures: tabular),
        ),
      ],
    ),
  );
}

class _LessonRow extends StatelessWidget {
  const _LessonRow({required this.period, required this.color, required this.now, required this.accent});
  final Period period;
  final Color color;
  final bool now;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final l = period.lesson;
    final details = [
      if (l?.coverTeacher != null)
        (Icons.swap_horiz_rounded, tr('{0} (cover teacher)', [l!.coverTeacher!]))
      else if (l?.teacherName != null)
        (Icons.person_rounded, l!.teacherName!),
      if (l?.room != null) (Icons.meeting_room_rounded, l!.room!),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.only(top: 12), child: _Times(period.bell)),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: l == null ? AppColors.surface : tint(color, 0.08),
                borderRadius: BorderRadius.circular(Radii.tile),
                border: now ? Border.all(color: accent, width: 2) : Border.all(color: tint(color, 0.18)),
                boxShadow: now ? softShadow : null,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(Radii.tile - 1),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(width: 5, color: color),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(12, 11, 12, 11),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      l?.subject ?? tr('Free period'),
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 16,
                                        color: l == null ? AppColors.muted : AppColors.ink,
                                      ),
                                    ),
                                  ),
                                  if (now) Pill(tr('Now'), tone: Tone.success, icon: Icons.circle),
                                ],
                              ),
                              if (details.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 14,
                                  runSpacing: 2,
                                  children: [
                                    for (final (icon, text) in details)
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(icon, size: 15, color: shade(color, -0.05)),
                                          const SizedBox(width: 4),
                                          Flexible(
                                            child: Text(text, style: const TextStyle(color: AppColors.ink2, fontWeight: FontWeight.w600, fontSize: 13)),
                                          ),
                                        ],
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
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

class _BreakRow extends StatelessWidget {
  const _BreakRow({required this.bell});
  final Bell bell;

  @override
  Widget build(BuildContext context) {
    final minutes = bell.endMin - bell.startMin;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          _Times(bell),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(Radii.tile),
              ),
              child: Row(
                children: [
                  const Icon(Icons.free_breakfast_rounded, size: 18, color: AppColors.muted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      breakName(bell.label),
                      style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink2),
                    ),
                  ),
                  Text(
                    tr('{0} min', [minutes]),
                    style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600, fontSize: 12.5),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
