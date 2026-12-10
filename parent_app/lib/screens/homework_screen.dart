import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../ui/kit.dart';
import '../ui/tokens.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import 'academics_ui.dart';
import '../l10n/l10n.dart';

class _Data {
  _Data(this.children, this.homework);
  final List<Child> children;
  final List<Homework> homework;
}

/// All homework, grouped by the day it is due. Can be narrowed to one child.
class HomeworkScreen extends StatefulWidget {
  const HomeworkScreen({super.key, this.childId});
  final String? childId;

  @override
  State<HomeworkScreen> createState() => _HomeworkScreenState();
}

class _HomeworkScreenState extends State<HomeworkScreen> {
  late String? _child = widget.childId;

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.of(context).repo;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Homework'))),
      body: AsyncView<_Data>(
        load: () async {
          final r = await Future.wait([repo.children(), repo.homework()]);
          return _Data(r[0] as List<Child>, r[1] as List<Homework>);
        },
        builder: (context, d, reload) {
          final list = d.homework
              .where((h) => _child == null || h.studentIds.contains(_child))
              .toList();
          final upcoming = list.where((h) => daysFromToday(h.dueOn) >= 0);
          final past = list.where((h) => daysFromToday(h.dueOn) < 0).toList()
            ..sort((a, b) => b.dueOn.compareTo(a.dueOn));
          final groups = <String, List<Homework>>{};
          for (final h in upcoming) {
            groups.putIfAbsent(h.dueOn, () => []).add(h);
          }
          return ListView(
            padding: const EdgeInsets.only(bottom: 40),
            children: [
              const SizedBox(height: 4),
              ChildSwitcher(
                children: d.children,
                selected: _child,
                allowAll: true,
                onSelect: (id) => setState(() => _child = id),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (groups.isEmpty)
                      Padding(
                        padding: EdgeInsets.only(top: Gap.xl),
                        child: Surface(
                          child: EmptyState(
                            icon: Icons.task_alt_rounded,
                            title: tr('No homework due'),
                            message: tr('New homework from the teachers will appear here, and you will get an alert.'),
                          ),
                        ),
                      ),
                    for (final e in groups.entries) ...[
                      SectionHeader(
                        _groupTitle(e.key),
                        padding: const EdgeInsets.fromLTRB(
                          4,
                          Gap.xl,
                          4,
                          Gap.md,
                        ),
                      ),
                      for (final h in e.value) ...[
                        HomeworkCard(
                          hw: h,
                          children: d.children,
                          showDue: false,
                        ),
                        const SizedBox(height: 12),
                      ],
                    ],
                    if (past.isNotEmpty) ...[
                      SectionHeader(
                        tr('Earlier'),
                        padding: const EdgeInsets.fromLTRB(
                          4,
                          Gap.xl,
                          4,
                          Gap.md,
                        ),
                      ),
                      for (final h in past) ...[
                        Opacity(
                          opacity: 0.7,
                          child: HomeworkCard(hw: h, children: d.children),
                        ),
                        const SizedBox(height: 12),
                      ],
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  String _groupTitle(String iso) {
    final r = relativeDay(iso);
    final diff = daysFromToday(iso);
    if (diff <= 1) return tr('Due {0}', [r.toLowerCase()]);
    return tr('Due {0}', [diff < 7 ? '$r, ${dateRange(iso, iso)}' : r]);
  }
}
