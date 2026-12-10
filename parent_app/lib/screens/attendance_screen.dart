import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../ui/kit.dart';
import '../ui/tokens.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import 'academics_ui.dart';
import '../l10n/l10n.dart';

/// Class attendance as a month calendar, with the year's percentage on top.
class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key, this.childId});
  final String? childId;

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  List<Child>? _children;
  String? _child;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  Future<AttendanceMonth>? _data;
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
    if (c == null) return;
    final m = '${_month.year}-${_month.month.toString().padLeft(2, '0')}';
    _data = AppScope.of(context).repo.attendance(c, month: m);
  }

  void _shiftMonth(int by) => setState(() {
    _month = DateTime(_month.year, _month.month + by);
    _load();
  });

  @override
  Widget build(BuildContext context) {
    final kids = _children;
    final index = kids?.indexWhere((c) => c.id == _child) ?? -1;
    final color = index < 0
        ? Theme.of(context).colorScheme.primary
        : AppColors.kid(index);
    final now = DateTime.now();
    final atThisMonth = _month.year == now.year && _month.month == now.month;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Attendance'))),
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
          : kids.isEmpty
          ? Center(
              child: EmptyState(
                icon: Icons.family_restroom_rounded,
                title: tr('No children linked yet'),
                message: tr('Please ask the school office to link your children to this account.'),
              ),
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 40),
              children: [
                const SizedBox(height: 4),
                ChildSwitcher(
                  children: kids,
                  selected: _child,
                  onSelect: (id) => setState(() {
                    _child = id;
                    _load();
                  }),
                ),
                FutureBuilder<AttendanceMonth>(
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
                    final d = snap.data;
                    if (d == null) {
                      return const SizedBox(height: 400, child: SkeletonList());
                    }
                    final missed =
                        d.days.values
                            .where((x) => x.status != 'present')
                            .toList()
                          ..sort((a, b) => b.date.compareTo(a.date));
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: Gap.lg),
                          _YearCard(s: d.yearSummary, color: color),
                          const SizedBox(height: Gap.lg),
                          Surface(
                            padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    IconButton(
                                      tooltip: tr('Previous month'),
                                      onPressed: () => _shiftMonth(-1),
                                      icon: const Icon(
                                        Icons.chevron_left_rounded,
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        monthYear(_month),
                                        textAlign: TextAlign.center,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: tr('Next month'),
                                      onPressed: atThisMonth
                                          ? null
                                          : () => _shiftMonth(1),
                                      icon: const Icon(
                                        Icons.chevron_right_rounded,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                _MonthGrid(month: _month, data: d),
                                const SizedBox(height: 14),
                                const _Legend(),
                              ],
                            ),
                          ),
                          SectionHeader(
                            missed.isEmpty
                                ? tr('Every day present')
                                : tr('Days to note'),
                          ),
                          if (missed.isEmpty)
                            Surface(
                              child: Row(
                                children: [
                                  const IconBadge(
                                    Icons.emoji_events_rounded,
                                    color: AppColors.gold,
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Text(
                                      d.days.isEmpty
                                          ? tr('No register marked for {0} yet.', [monthYear(_month)])
                                          : tr('No absences or late arrivals in {0}.', [monthYear(_month)]),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.ink2,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            Surface(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Column(
                                children: [
                                  for (final (i, m) in missed.indexed) ...[
                                    if (i > 0)
                                      const Divider(indent: 72, endIndent: 16),
                                    _MissedRow(day: m),
                                  ],
                                ],
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
    );
  }
}

class _YearCard extends StatelessWidget {
  const _YearCard({required this.s, required this.color});
  final AttendanceSummary s;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final attended = s.present + s.late;
    Widget stat(String label, int n, String status) {
      final st = attendanceStyle(status);
      return Expanded(
        child: Column(
          children: [
            Text(
              '$n',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: st.fg,
                fontFeatures: tabular,
              ),
            ),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.muted,
              ),
            ),
          ],
        ),
      );
    }

    return Surface(
      child: Column(
        children: [
          Row(
            children: [
              PercentRing(percent: s.percent, color: color, size: 92),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('This school year'),
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      s.days == 0
                          ? tr('Nothing marked yet')
                          : tr('In class {0} of {1} days', [attended, s.days]),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    if (s.percent != null)
                      Pill(
                        s.percent! >= 90
                            ? tr('Excellent')
                            : s.percent! >= 75
                            ? tr('Good')
                            : tr('Needs attention'),
                        tone: s.percent! >= 90
                            ? Tone.success
                            : s.percent! >= 75
                            ? Tone.info
                            : Tone.danger,
                        icon: s.percent! >= 75
                            ? Icons.thumb_up_alt_rounded
                            : Icons.priority_high_rounded,
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const Divider(height: 1),
          const SizedBox(height: 14),
          Row(
            children: [
              stat(tr('Present'), s.present, 'present'),
              stat(tr('Late'), s.late, 'late'),
              stat(tr('Absent'), s.absent, 'absent'),
              stat(tr('Leave'), s.leave, 'leave'),
            ],
          ),
        ],
      ),
    );
  }
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({required this.month, required this.data});
  final DateTime month;
  final AttendanceMonth data;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month);
    final daysIn = DateTime(month.year, month.month + 1, 0).day;
    final lead = first.weekday - 1; // Monday first
    final today = isoDay(DateTime.now());
    final brand = Theme.of(context).colorScheme.primary;
    final cells = <Widget>[
      for (final w in Lang.isUrdu ? const ['پیر', 'منگل', 'بدھ', 'جمعرات', 'جمعہ', 'ہفتہ', 'اتوار'] : const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
        Center(
          child: Text(
            w,
            maxLines: 1,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.faint,
              fontSize: Lang.isUrdu ? 10.5 : 12.5,
            ),
          ),
        ),
      for (var i = 0; i < lead; i++) const SizedBox.shrink(),
      for (var day = 1; day <= daysIn; day++)
        Builder(
          builder: (context) {
            final date = DateTime(month.year, month.month, day);
            final iso = isoDay(date);
            final rec = data.days[iso];
            final holiday = data.holidayOn(iso);
            final weekend = date.weekday >= 6;
            final st = rec == null ? null : attendanceStyle(rec.status);
            final bg =
                st?.bg ?? (holiday != null ? const Color(0xFFEFF2F6) : null);
            final fg =
                st?.fg ??
                (holiday != null || weekend || iso.compareTo(today) > 0
                    ? AppColors.faint
                    : AppColors.ink2);
            final label = [
              dateLabel(iso),
              if (st != null) st.label,
              if (holiday != null) holiday.title,
            ].join(', ');
            return Semantics(
              label: label,
              excludeSemantics: true,
              child: Center(
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: bg,
                    shape: BoxShape.circle,
                    border: iso == today
                        ? Border.all(color: brand, width: 2)
                        : null,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '$day',
                    style: TextStyle(
                      fontWeight: rec == null
                          ? FontWeight.w600
                          : FontWeight.w800,
                      color: fg,
                      fontSize: 14,
                      fontFeatures: tabular,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
    ];
    return GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: 1.05,
      children: cells,
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    Widget item(String label, Color bg, Color fg) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: bg,
            shape: BoxShape.circle,
            border: Border.all(color: fg.withValues(alpha: 0.5), width: 1.5),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: AppColors.muted,
          ),
        ),
      ],
    );
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 14,
      runSpacing: 8,
      children: [
        for (final s in ['present', 'late', 'absent', 'leave'])
          item(
            attendanceStyle(s).label,
            attendanceStyle(s).bg,
            attendanceStyle(s).fg,
          ),
        item(tr('Holiday'), const Color(0xFFEFF2F6), AppColors.faint),
      ],
    );
  }
}

class _MissedRow extends StatelessWidget {
  const _MissedRow({required this.day});
  final AttendanceDay day;

  @override
  Widget build(BuildContext context) {
    final st = attendanceStyle(day.status);
    final d = DateTime.parse(day.date);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          DateTile(day.date, color: st.fg, size: 44),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  relativeDay(day.date) == shortDay(day.date)
                      ? shortDay(day.date)
                      : '${relativeDay(day.date)}, ${d.day} ${monthShort(d.month)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: AppColors.ink,
                  ),
                ),
                if (day.note != null && day.note!.isNotEmpty)
                  Text(
                    day.note!,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
          Pill(
            st.label,
            tone: switch (day.status) {
              'absent' => Tone.danger,
              'late' => Tone.warning,
              'leave' => Tone.info,
              _ => Tone.success,
            },
          ),
        ],
      ),
    );
  }
}
