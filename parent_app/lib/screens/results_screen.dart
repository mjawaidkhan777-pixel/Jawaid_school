import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../ui/kit.dart';
import '../ui/tokens.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import 'academics_ui.dart';
import '../l10n/l10n.dart';

/// Each child's published report cards, newest first.
class ResultsScreen extends StatefulWidget {
  const ResultsScreen({super.key, this.childId});
  final String? childId;

  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen> {
  List<Child>? _children;
  String? _child;
  Future<List<ReportCardSummary>>? _data;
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
    if (c != null) _data = AppScope.of(context).repo.reportCards(c);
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
      appBar: AppBar(title: Text(tr('Results'))),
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
                FutureBuilder<List<ReportCardSummary>>(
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
                    final cards = snap.data;
                    if (cards == null) {
                      return const SizedBox(height: 400, child: SkeletonList());
                    }
                    if (cards.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.all(Gap.page),
                        child: Surface(
                          child: EmptyState(
                            icon: Icons.workspace_premium_rounded,
                            title: tr('No results yet'),
                            message:
                                tr('{0}\'s report cards will appear here as soon as the school publishes them.', [child.firstName]),
                          ),
                        ),
                      );
                    }
                    void open(ReportCardSummary s) =>
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => ReportCardScreen(
                              child: child,
                              examId: s.examId,
                              color: color,
                            ),
                          ),
                        );
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: Gap.lg),
                          _LatestCard(
                            s: cards.first,
                            color: color,
                            onTap: () => open(cards.first),
                          ),
                          if (cards.length > 1) ...[
                            SectionHeader(tr('Earlier')),
                            Surface(
                              padding: EdgeInsets.zero,
                              child: Column(
                                children: [
                                  for (final (i, s)
                                      in cards.skip(1).indexed) ...[
                                    if (i > 0)
                                      const Divider(indent: 72, endIndent: 16),
                                    _ResultRow(s: s, onTap: () => open(s)),
                                  ],
                                ],
                              ),
                            ),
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

class _LatestCard extends StatelessWidget {
  const _LatestCard({
    required this.s,
    required this.color,
    required this.onTap,
  });
  final ReportCardSummary s;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const onDark = TextStyle(color: Colors.white);
    Widget stat(String value, String label) => Expanded(
      child: Column(
        children: [
          FittedBox(
            child: Text(
              value,
              style: onDark.copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                fontFeatures: tabular,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: onDark.copyWith(
              fontSize: 12.5,
              color: Colors.white70,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
    return Semantics(
      button: true,
      label:
          tr('{0} report card. Grade {1}, {2} percent', [s.name, s.grade ?? 'not given', s.percent?.toStringAsFixed(1) ?? '–']),
      excludeSemantics: true,
      child: Surface(
        onTap: onTap,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [shade(color, 0.1), shade(color, -0.12)],
        ),
        padding: const EdgeInsets.all(Gap.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('LATEST RESULT'),
                        style: onDark.copyWith(
                          fontSize: 11.5,
                          letterSpacing: spaced(1.1),
                          fontWeight: FontWeight.w700,
                          color: Colors.white70,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        s.name,
                        style: onDark.copyWith(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        dateRange(s.startsOn, s.endsOn),
                        style: onDark.copyWith(
                          color: Colors.white70,
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                GradeBadge(s.grade, size: 64, onDark: true, percent: s.percent),
              ],
            ),
            if (s.gradeLabel != null) ...[
              const SizedBox(height: 12),
              Pill(
                s.gradeLabel!,
                onDark: true,
                icon: Icons.auto_awesome_rounded,
              ),
            ],
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(Radii.tile),
              ),
              child: Row(
                children: [
                  stat(
                    s.percent == null
                        ? '–'
                        : '${s.percent!.toStringAsFixed(1)}%',
                    tr('Score'),
                  ),
                  stat(
                    s.position == null
                        ? '–'
                        : positionLabel(s.position, s.classSize),
                    tr('In class'),
                  ),
                  stat(s.passed == false ? tr('Not yet') : tr('Passed'), tr('Result')),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Flexible(
                  child: Text(
                    tr('Open report card'),
                    style: onDark.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(
                  Icons.arrow_forward_rounded,
                  color: Colors.white,
                  size: 18,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({required this.s, required this.onTap});
  final ReportCardSummary s;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    onTap: onTap,
    contentPadding: const EdgeInsetsDirectional.fromSTEB(16, 6, 12, 6),
    leading: GradeBadge(s.grade, percent: s.percent),
    title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w700)),
    subtitle: Text(
      [
        if (s.percent != null) ltr('${s.percent!.toStringAsFixed(1)}%'),
        if (s.position != null) positionLabel(s.position, s.classSize),
      ].join(' · '),
    ),
    trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.faint),
  );
}

/// The full report card for one exam.
class ReportCardScreen extends StatefulWidget {
  const ReportCardScreen({
    super.key,
    required this.child,
    required this.examId,
    required this.color,
  });
  final Child child;
  final String examId;
  final Color color;

  @override
  State<ReportCardScreen> createState() => _ReportCardScreenState();
}

class _ReportCardScreenState extends State<ReportCardScreen> {
  Future<ReportCard>? _data;
  bool _opening = false;

  /// Opens the report card as a PDF in the phone's viewer, where it can be saved, shared or printed.
  Future<void> _openPdf() async {
    setState(() => _opening = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final uri = await AppScope.of(context).repo.reportCardPdf(widget.child.id, widget.examId);
      final ok = await openExternal(uri);
      if (!ok) messenger.showSnackBar(SnackBar(content: Text(tr('Could not open the PDF. Please try again.'))));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorText(e))));
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _data ??= AppScope.of(context).repo
        .reportCard(widget.child.id, widget.examId);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(tr('Report card')),
      actions: [
        IconButton(
          tooltip: tr('Download PDF'),
          onPressed: _opening ? null : _openPdf,
          icon: const Icon(Icons.picture_as_pdf_outlined),
        ),
      ],
    ),
    body: FutureBuilder<ReportCard>(
      future: _data,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
            child: EmptyState(
              icon: Icons.wifi_off_rounded,
              title: tr('Could not load'),
              message: errorText(snap.error!),
              action: FilledButton.tonal(
                onPressed: () => setState(() {
                  _data = AppScope.of(context).repo
                      .reportCard(widget.child.id, widget.examId);
                }),
                child: Text(tr('Try again')),
              ),
            ),
          );
        }
        final r = snap.data;
        if (r == null) return const SkeletonList();
        return ListView(
          padding: const EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, 40),
          children: [
            _Header(r: r, child: widget.child, color: widget.color),
            const SizedBox(height: Gap.md),
            Surface(
              onTap: _opening ? null : _openPdf,
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
              child: Row(
                children: [
                  IconBadge(Icons.picture_as_pdf_rounded, color: widget.color),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr('Download PDF'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                        const SizedBox(height: 2),
                        Text(
                          tr('The printed report card, to save, share or print'),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  _opening
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                      : Icon(Icons.download_rounded, color: widget.color),
                ],
              ),
            ),
            SectionHeader(tr('Subjects')),
            Surface(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
              child: Column(
                children: [
                  for (final (i, s) in r.subjects.indexed) ...[
                    if (i > 0) const Divider(height: 1),
                    _SubjectRow(s: s),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
              child: Row(
                children: [
                  Container(width: 3, height: 14, color: AppColors.ink2),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      tr('The line on each bar is the class average.'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
            if (r.remark != null) ...[
              SectionHeader(tr('Class teacher\'s remarks')),
              Surface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.format_quote_rounded,
                      color: tint(widget.color, 0.6),
                      size: 30,
                    ),
                    Text(
                      r.remark!,
                      style: const TextStyle(
                        fontSize: 15.5,
                        height: 1.5,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '— ${r.remarkBy ?? r.classTeacher ?? tr('Class teacher')}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            SectionHeader(tr('Attendance this year')),
            Surface(
              child: Row(
                children: [
                  PercentRing(
                    percent: r.attendance.percent,
                    color: widget.color,
                    size: 64,
                    stroke: 7,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      r.attendance.days == 0
                          ? tr('No register marked yet.')
                          : tr('In class {0} of {1} days{2}{3}', [r.attendance.present + r.attendance.late, r.attendance.days, r.attendance.absent > 0 ? ' · absent ${r.attendance.absent}' : '', r.attendance.late > 0 ? ' · late ${r.attendance.late}' : '']),
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                ],
              ),
            ),
            SectionHeader(tr('How grades work')),
            Surface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (i, b) in r.scale.indexed)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: tint(
                              gradeColor(b.grade, b.min),
                              b.grade == r.grade ? 0.18 : 0.07,
                            ),
                            borderRadius: BorderRadius.circular(Radii.pill),
                            border: b.grade == r.grade
                                ? Border.all(
                                    color: gradeColor(b.grade, b.min),
                                    width: 1.5,
                                  )
                                : null,
                          ),
                          child: Text(
                            i == 0
                                ? ltr('${b.grade}  ${b.min.round()}%+')
                                : ltr('${b.grade}  ${b.min.round()}–${(r.scale[i - 1].min - 1).round()}%'),
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: gradeColor(b.grade, b.min),
                              fontFeatures: tabular,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    tr('A subject is passed with {0}% or more.', [r.passPercent.round()]),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.r, required this.child, required this.color});
  final ReportCard r;
  final Child child;
  final Color color;

  @override
  Widget build(BuildContext context) {
    Widget fact(String value, String label) => Expanded(
      child: Column(
        children: [
          FittedBox(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
                fontFeatures: tabular,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColors.muted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
    return Surface(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [shade(color, 0.1), shade(color, -0.12)],
              ),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(Radii.card),
              ),
            ),
            child: Row(
              children: [
                KidAvatar(
                  initials: child.initials,
                  color: shade(color, -0.22),
                  photoPath: child.photoPath,
                  size: 52,
                  ring: true,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.studentName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${r.className} · ${r.examName}',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13.5,
                        ),
                      ),
                      Text(
                        dateRange(r.startsOn, r.endsOn),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            child: Column(
              children: [
                Row(
                  children: [
                    GradeBadge(r.grade, size: 70, percent: r.percent),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.gradeLabel ?? tr('Not complete yet'),
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            tr('{0} out of {1} marks', [marksText(r.obtained), marksText(r.maxMarks)]),
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontWeight: FontWeight.w600,
                              fontFeatures: tabular,
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (r.passed != null)
                            Pill(
                              r.passed!
                                  ? tr('Passed every subject')
                                  : tr('Needs a retake in some subjects'),
                              tone: r.passed! ? Tone.success : Tone.danger,
                              icon: r.passed!
                                  ? Icons.verified_rounded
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
                    fact(
                      r.percent == null
                          ? '–'
                          : '${r.percent!.toStringAsFixed(1)}%',
                      tr('Score'),
                    ),
                    fact(
                      r.position == null
                          ? '–'
                          : positionLabel(r.position, r.classSize),
                      tr('Position'),
                    ),
                    fact(
                      r.classAverage == null
                          ? '–'
                          : '${r.classAverage!.round()}%',
                      tr('Class average'),
                    ),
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

class _SubjectRow extends StatelessWidget {
  const _SubjectRow({required this.s});
  final SubjectResult s;

  @override
  Widget build(BuildContext context) {
    final st = subjectStyle(s.subject);
    final c = s.passed == false
        ? AppColors.danger
        : gradeColor(s.grade, s.percent);
    final score = s.absent
        ? tr('Absent')
        : s.obtained == null
        ? tr('Not marked')
        : ltr('${marksText(s.obtained!)} / ${marksText(s.maxMarks)}');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(st.icon, color: st.color, size: 40),
          const SizedBox(width: 12),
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
                          fontSize: 15.5,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    Text(
                      score,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: s.absent ? AppColors.danger : AppColors.ink2,
                        fontFeatures: tabular,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ScoreBar(
                  percent: s.percent ?? 0,
                  color: c,
                  marker: s.classAverage,
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    if (s.classAverage != null)
                      tr('Class average {0}%', [s.classAverage!.round()]),
                    if (s.highest != null) tr('highest {0}', [marksText(s.highest!)]),
                  ].join(' · '),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (s.remark != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '“${s.remark}”',
                      style: const TextStyle(
                        fontStyle: FontStyle.italic,
                        color: AppColors.ink2,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          GradeBadge(s.grade, size: 40, percent: s.percent),
        ],
      ),
    );
  }
}
