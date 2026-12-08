import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../ui/kit.dart';
import '../ui/tokens.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import 'academics_ui.dart';

/// What each subject covers this year and how far the class has got.
class SyllabusScreen extends StatefulWidget {
  const SyllabusScreen({super.key, this.childId});
  final String? childId;

  @override
  State<SyllabusScreen> createState() => _SyllabusScreenState();
}

class _SyllabusScreenState extends State<SyllabusScreen> {
  List<Child>? _children;
  String? _child;
  Future<Syllabus>? _data;
  Object? _error;
  final Set<String> _open = {};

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
    _open.clear();
    if (c != null) _data = AppScope.of(context).repo.syllabus(c);
  }

  @override
  Widget build(BuildContext context) {
    final kids = _children;
    final index = kids?.indexWhere((c) => c.id == _child) ?? -1;
    final child = index < 0 ? null : kids![index];
    final color = index < 0
        ? Theme.of(context).colorScheme.primary
        : AppColors.kid(index);
    return Scaffold(
      appBar: AppBar(title: const Text('Syllabus')),
      body: _error != null
          ? Center(
              child: EmptyState(
                icon: Icons.wifi_off_rounded,
                title: 'Could not load',
                message: errorText(_error!),
              ),
            )
          : kids == null
          ? const SkeletonList()
          : child == null
          ? const Center(
              child: EmptyState(
                icon: Icons.family_restroom_rounded,
                title: 'No children linked yet',
                message: 'Please ask the school office to link your children to this account.',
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
                FutureBuilder<Syllabus>(
                  future: _data,
                  builder: (context, snap) {
                    if (snap.hasError) {
                      return Padding(
                        padding: const EdgeInsets.all(Gap.page),
                        child: Surface(
                          child: EmptyState(
                            icon: Icons.wifi_off_rounded,
                            title: 'Could not load',
                            message: errorText(snap.error!),
                            action: FilledButton.tonal(
                              onPressed: () => setState(_load),
                              child: const Text('Try again'),
                            ),
                          ),
                        ),
                      );
                    }
                    final s = snap.data;
                    if (s == null) {
                      return const SizedBox(height: 400, child: SkeletonList());
                    }
                    if (s.total == 0) {
                      return Padding(
                        padding: const EdgeInsets.all(Gap.page),
                        child: Surface(
                          child: EmptyState(
                            icon: Icons.auto_stories_rounded,
                            title: 'No syllabus yet',
                            message:
                                '${child.firstName}\'s teachers have not added the syllabus yet.',
                          ),
                        ),
                      );
                    }
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: Gap.lg),
                          Surface(
                            child: Row(
                              children: [
                                PercentRing(
                                  percent: s.percent.toDouble(),
                                  color: color,
                                  size: 88,
                                ),
                                const SizedBox(width: 18),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Covered so far',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelMedium,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${s.done} of ${s.total} topics',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'in ${s.subjects.length} subject${s.subjects.length == 1 ? '' : 's'}. Tap a subject to see its topics.',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SectionHeader('Subjects'),
                          for (final sub in s.subjects) ...[
                            _SubjectCard(
                              s: sub,
                              open: _open.contains(sub.subject),
                              onToggle: () => setState(() {
                                if (!_open.remove(sub.subject)) {
                                  _open.add(sub.subject);
                                }
                              }),
                            ),
                            const SizedBox(height: Gap.md),
                          ],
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

class _SubjectCard extends StatelessWidget {
  const _SubjectCard({
    required this.s,
    required this.open,
    required this.onToggle,
  });
  final SyllabusSubject s;
  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final st = subjectStyle(s.subject);
    return Surface(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Semantics(
            button: true,
            expanded: open,
            label: '${s.subject}, ${s.done} of ${s.total} topics covered',
            excludeSemantics: true,
            child: InkWell(
              onTap: onToggle,
              borderRadius: BorderRadius.circular(Radii.card),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
                child: Row(
                  children: [
                    IconBadge(st.icon, color: st.color, size: 44),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  s.subject,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                    color: AppColors.ink,
                                  ),
                                ),
                              ),
                              Text(
                                '${s.percent}%',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: st.color,
                                  fontFeatures: tabular,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ScoreBar(
                            percent: s.percent.toDouble(),
                            color: st.color,
                            height: 7,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            s.next == null
                                ? 'All ${s.total} topics covered'
                                : '${s.done} of ${s.total} topics · Next: ${s.next}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    AnimatedRotation(
                      turns: open ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: const Icon(
                        Icons.expand_more_rounded,
                        color: AppColors.faint,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: open
                ? Column(
                    children: [
                      const Divider(height: 1),
                      for (final t in s.topics)
                        _TopicRow(
                          t: t,
                          color: st.color,
                          isNext: t.title == s.next,
                        ),
                      const SizedBox(height: 8),
                    ],
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

class _TopicRow extends StatelessWidget {
  const _TopicRow({required this.t, required this.color, required this.isNext});
  final SyllabusTopic t;
  final Color color;
  final bool isNext;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 10, 16, 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          t.done
              ? Icons.check_circle_rounded
              : (isNext
                    ? Icons.play_circle_rounded
                    : Icons.radio_button_unchecked_rounded),
          color: t.done
              ? AppColors.success
              : (isNext ? color : AppColors.faint),
          size: 22,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: isNext ? FontWeight.w700 : FontWeight.w500,
                  color: t.done ? AppColors.ink2 : AppColors.ink,
                ),
              ),
              Text(
                [
                  if (t.term != null) t.term!,
                  if (t.done)
                    'Covered ${shortDay(t.doneOn!)}'
                  else if (isNext)
                    'Up next',
                ].join(' · '),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
