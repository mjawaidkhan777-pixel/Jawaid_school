import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../ui/kit.dart';
import '../ui/tokens.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import 'academics_ui.dart';
import '../l10n/l10n.dart';

/// What is coming up at school: holidays, exams, meetings and events, by month.
class SchoolCalendarScreen extends StatelessWidget {
  const SchoolCalendarScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.of(context).repo;
    return Scaffold(
      appBar: AppBar(title: Text(tr('School calendar'))),
      body: AsyncView<List<SchoolEvent>>(
        load: repo.calendar,
        builder: (context, events, reload) {
          final byMonth = <String, List<SchoolEvent>>{};
          for (final e in events) {
            // An event already running shows under this month.
            final key = daysFromToday(e.startsOn) < 0
                ? isoDay(DateTime.now()).substring(0, 7)
                : e.startsOn.substring(0, 7);
            byMonth.putIfAbsent(key, () => []).add(e);
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, 40),
            children: [
              if (events.isEmpty)
                Padding(
                  padding: EdgeInsets.only(top: Gap.xl),
                  child: Surface(
                    child: EmptyState(
                      icon: Icons.event_rounded,
                      title: tr('Nothing planned yet'),
                      message:
                          tr('Holidays, exams and school events will show here.'),
                    ),
                  ),
                ),
              for (final m in byMonth.entries) ...[
                SectionHeader(
                  monthLabel('${m.key}-01'),
                  padding: const EdgeInsets.fromLTRB(4, Gap.xl, 4, Gap.md),
                ),
                for (final e in m.value) ...[
                  _EventCard(e: e),
                  const SizedBox(height: 12),
                ],
              ],
            ],
          );
        },
      ),
    );
  }
}

class _EventCard extends StatelessWidget {
  const _EventCard({required this.e});
  final SchoolEvent e;

  @override
  Widget build(BuildContext context) {
    final s = eventStyle(e.kind);
    final start = daysFromToday(e.startsOn);
    final length = daysFromToday(e.endsOn) - start + 1;
    final when = start < 0
        ? tr('On now')
        : start == 0
        ? tr('Today')
        : start == 1
        ? tr('Tomorrow')
        : tr('In {0} days', [start]);
    return Surface(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DateTile(e.startsOn, color: s.color, size: 58),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.title, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                  [
                    shortDay(e.startsOn),
                    if (e.multiDay) 'to ${shortDay(e.endsOn)}',
                    if (length > 1) tr('({0} days)', [length]),
                  ].join(' '),
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
                if (e.details != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    e.details!,
                    style: const TextStyle(color: AppColors.ink2, height: 1.4),
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _KindPill(label: s.label, icon: s.icon, color: s.color),
                    Pill(when, icon: Icons.schedule_rounded),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _KindPill extends StatelessWidget {
  const _KindPill({
    required this.label,
    required this.icon,
    required this.color,
  });
  final String label;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: tint(color, 0.12),
      borderRadius: BorderRadius.circular(Radii.pill),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: shade(color, -0.1)),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            color: shade(color, -0.14),
            fontWeight: FontWeight.w700,
            fontSize: 12.5,
          ),
        ),
      ],
    ),
  );
}
