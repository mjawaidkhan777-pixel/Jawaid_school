import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../ui/kit.dart';
import '../ui/tokens.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import 'flows.dart';
import 'academics_ui.dart';
import 'attendance_screen.dart';
import 'homework_screen.dart';
import 'profile_screen.dart';
import 'results_screen.dart';
import 'syllabus_screen.dart';
import 'timetable_screen.dart';
import 'wallet_controls_screen.dart';
import '../l10n/l10n.dart';

class _ChildData {
  _ChildData(
    this.child,
    this.all,
    this.wallet,
    this.scans,
    this.attendance,
    this.homework,
    this.results,
    this.syllabus,
    this.timetable,
  );
  final Child child;
  final List<Child> all;
  final Wallet wallet;
  final List<ScanEvent> scans;
  final AttendanceMonth attendance;
  final List<Homework> homework;
  final List<ReportCardSummary> results;
  final Syllabus syllabus;
  final Timetable? timetable;
}

/// Everything about one child: today, canteen wallet, attendance, ID card.
class ChildScreen extends StatelessWidget {
  const ChildScreen({
    super.key,
    required this.childId,
    required this.name,
    this.color = AppColors.defaultBrand,
  });
  final String childId;
  final String name;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.of(context).repo;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: AsyncView<_ChildData>(
          load: () async {
            final results = await Future.wait([
              repo.children(),
              repo.wallet(childId),
              repo.scans(childId),
              repo.attendance(childId),
              repo.homework(),
              repo.reportCards(childId),
              repo.syllabus(childId),
              repo.timetable(childId).then<Timetable?>((t) => t, onError: (_) => null),
            ]);
            final all = results[0] as List<Child>;
            final child = all.firstWhere((c) => c.id == childId);
            return _ChildData(
              child,
              all,
              results[1] as Wallet,
              results[2] as List<ScanEvent>,
              results[3] as AttendanceMonth,
              (results[4] as List<Homework>)
                  .where(
                    (h) =>
                        h.studentIds.contains(childId) &&
                        daysFromToday(h.dueOn) >= 0,
                  )
                  .toList(),
              results[5] as List<ReportCardSummary>,
              results[6] as Syllabus,
              results[7] as Timetable?,
            );
          },
          builder: (context, d, reload) => ListView(
            padding: EdgeInsets.zero,
            children: [
              _Header(
                child: d.child,
                wallet: d.wallet,
                color: color,
                onChanged: reload,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, 40),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionHeader(tr('Class attendance')),
                    _AttendanceCard(
                      data: d.attendance,
                      color: color,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => AttendanceScreen(childId: childId),
                        ),
                      ),
                    ),
                    SectionHeader(tr('Learning')),
                    _LearningCard(
                      child: d.child,
                      results: d.results,
                      syllabus: d.syllabus,
                      timetable: d.timetable,
                      color: color,
                    ),
                    SectionHeader(tr('Profile')),
                    Surface(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: ListTile(
                        contentPadding: const EdgeInsetsDirectional.fromSTEB(16, 4, 12, 4),
                        leading: IconBadge(
                          d.child.allergies.isEmpty
                              ? Icons.badge_outlined
                              : Icons.health_and_safety_rounded,
                          color: d.child.allergies.isEmpty
                              ? AppColors.info
                              : AppColors.danger,
                        ),
                        title: Text(
                          tr('Profile & health'),
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          tr('Health notes, emergency contacts, details'),
                        ),
                        trailing: const Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.faint,
                        ),
                        onTap: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => ProfileScreen(
                                childId: childId,
                                color: color,
                                photoPath: d.child.photoPath,
                              ),
                            ),
                          );
                          await reload();
                        },
                      ),
                    ),
                    SectionHeader(
                      tr('Homework due'),
                      action: d.homework.isEmpty ? null : tr('See all'),
                      onAction: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => HomeworkScreen(childId: childId),
                        ),
                      ),
                    ),
                    if (d.homework.isEmpty)
                      Surface(
                        child: Text(
                          tr('No homework due for {0}.', [d.child.firstName]),
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppColors.ink2,
                          ),
                        ),
                      )
                    else
                      Surface(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(
                          children: [
                            for (final (i, h)
                                in d.homework.take(3).indexed) ...[
                              if (i > 0)
                                const Divider(indent: 74, endIndent: 16),
                              HomeworkRow(
                                hw: h,
                                children: const [],
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        HomeworkScreen(childId: childId),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    SectionHeader(tr('Gate & bus')),
                    _Timeline(scans: d.scans),
                    SectionHeader(tr('Canteen activity')),
                    _Transactions(wallet: d.wallet),
                    SectionHeader(tr('Student card')),
                    _CardSection(
                      child: d.child,
                      color: color,
                      onChanged: reload,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.child,
    required this.wallet,
    required this.color,
    required this.onChanged,
  });
  final Child child;
  final Wallet wallet;
  final Color color;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final s = todayStatus(child);
    final text = Theme.of(context).textTheme;
    return Stack(
      children: [
        Container(
          height: top + 250,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [shade(color, 0.04), shade(color, -0.16)],
            ),
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(32),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(Gap.page, top + 6, Gap.page, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: IconButton(
                  tooltip: tr('Back'),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: 0.16),
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.arrow_back_rounded),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  KidAvatar(
                    initials: child.initials,
                    color: shade(color, -0.05),
                    photoPath: child.photoPath,
                    size: 76,
                    ring: true,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          child.name,
                          style: text.headlineSmall?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${child.className ?? ''} · ${child.admissionNo}',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.8),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Pill(s.label, icon: s.icon, onDark: true),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              _WalletCard(child: child, wallet: wallet, onChanged: onChanged),
            ],
          ),
        ),
      ],
    );
  }
}

class _WalletCard extends StatelessWidget {
  const _WalletCard({
    required this.child,
    required this.wallet,
    required this.onChanged,
  });
  final Child child;
  final Wallet wallet;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final low = wallet.balanceMinor < 10000;
    final rules = <(IconData, String)>[
      if (wallet.dailyLimitMinor != null)
        (Icons.speed_rounded, tr('{0} a day', [money(wallet.dailyLimitMinor!)])),
      if (wallet.pinSet && wallet.pinThresholdMinor != null)
        (Icons.pin_rounded, tr('PIN over {0}', [money(wallet.pinThresholdMinor!)])),
      if (wallet.blockedCategories.isNotEmpty ||
          wallet.blockedItemIds.isNotEmpty)
        (
          Icons.block_rounded,
          tr('{0} blocked', [wallet.blockedCategories.length + wallet.blockedItemIds.length]),
        ),
      if (child.allergies.isNotEmpty)
        (
          Icons.health_and_safety_rounded,
          tr('Allergy: {0}', [child.allergies.join(', ')]),
        ),
    ];
    return Surface(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(tr('Canteen balance'), style: text.labelMedium),
              const SizedBox(width: 8),
              if (low)
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Pill(
                      tr('Running low'),
                      tone: Tone.warning,
                      icon: Icons.trending_down_rounded,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            money(wallet.balanceMinor),
            style: text.displaySmall?.copyWith(fontFeatures: tabular),
          ),
          if (rules.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (icon, label) in rules)
                  Pill(
                    label,
                    icon: icon,
                    tone: icon == Icons.health_and_safety_rounded
                        ? Tone.danger
                        : Tone.neutral,
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () async {
                    if (await topUpFlow(context, child)) await onChanged();
                  },
                  icon: const Icon(Icons.add_rounded),
                  label: Text(tr('Top up')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            WalletControlsScreen(child: child, wallet: wallet),
                      ),
                    );
                    await onChanged();
                  },
                  icon: const Icon(Icons.tune_rounded),
                  label: Text(tr('Rules')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Gate and bus scans as a timeline, grouped by day.
class _Timeline extends StatelessWidget {
  const _Timeline({required this.scans});
  final List<ScanEvent> scans;

  static ({IconData icon, Color color}) _style(String kind) => switch (kind) {
    'gate_in' => (icon: Icons.login_rounded, color: AppColors.success),
    'gate_out' => (icon: Icons.logout_rounded, color: AppColors.info),
    'bus_board' || 'bus_alight' => (
      icon: Icons.directions_bus_rounded,
      color: AppColors.warning,
    ),
    _ => (icon: Icons.place_rounded, color: AppColors.muted),
  };

  @override
  Widget build(BuildContext context) {
    if (scans.isEmpty) {
      return Surface(
        child: EmptyState(
          icon: Icons.event_available_rounded,
          title: tr('No scans yet'),
          message: tr('Each time the card is scanned at the gate or on the bus, it shows here.'),
        ),
      );
    }
    final groups = <String, List<ScanEvent>>{};
    for (final s in scans.take(30)) {
      final ago = daysFromToday(isoDay(s.scannedAt.toLocal()));
      final day = ago == 0
          ? tr('Today')
          : (ago == -1 ? tr('Yesterday') : dateLabel(s.scannedAt.toIso8601String()));
      groups.putIfAbsent(day, () => []).add(s);
    }
    return Surface(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final g in groups.entries) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                g.key.toUpperCase(),
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
            for (final (i, s) in g.value.indexed)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 36,
                      child: Column(
                        children: [
                          IconBadge(
                            _style(s.kind).icon,
                            color: _style(s.kind).color,
                            size: 34,
                          ),
                          if (i < g.value.length - 1)
                            Expanded(
                              child: Container(width: 2, color: AppColors.line),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 6, bottom: 14),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    scanText[s.kind] ?? s.kind,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                  if (s.location != null)
                                    Text(
                                      s.location!,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                ],
                              ),
                            ),
                            Text(
                              timeLabel(s.scannedAt),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink2,
                                fontFeatures: tabular,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _Transactions extends StatelessWidget {
  const _Transactions({required this.wallet});
  final Wallet wallet;

  @override
  Widget build(BuildContext context) {
    final txns = wallet.transactions.take(15).toList();
    if (txns.isEmpty) {
      return Surface(
        child: EmptyState(
          icon: Icons.restaurant_rounded,
          title: tr('Nothing bought yet'),
          message: tr('Purchases and top-ups will show here.'),
        ),
      );
    }
    return Surface(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          for (final (i, t) in txns.indexed) ...[
            if (i > 0) const Divider(indent: 72, endIndent: 16),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                children: [
                  IconBadge(
                    t.type == 'topup'
                        ? Icons.south_west_rounded
                        : (t.flagged != null
                              ? Icons.warning_amber_rounded
                              : Icons.restaurant_rounded),
                    color: t.type == 'topup'
                        ? AppColors.success
                        : (t.flagged != null
                              ? AppColors.warning
                              : const Color(0xFF64748B)),
                    size: 42,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                        Text(
                          [
                            whenLabel(t.occurredAt),
                            if (t.offline) tr('offline sale'),
                            if (t.flagged != null)
                              tr('needs checking: {0}', [t.flagged!.replaceAll('_', ' ')]),
                          ].join(' · '),
                          style: TextStyle(
                            color: t.flagged != null
                                ? AppColors.warning
                                : AppColors.muted,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    t.amountMinor > 0
                        ? '+${money(t.amountMinor)}'
                        : money(t.amountMinor),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: t.amountMinor > 0
                          ? AppColors.success
                          : AppColors.ink,
                      fontFeatures: tabular,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A small picture of the child's ID card, with "Block lost card".
class _CardSection extends StatelessWidget {
  const _CardSection({
    required this.child,
    required this.color,
    required this.onChanged,
  });
  final Child child;
  final Color color;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    final active = child.activeCardId != null;
    final school = AppScope.of(context).session.school;
    final brand = Theme.of(context).colorScheme.primary;
    return Surface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 1.586, // real ID card shape
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: active
                    ? LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [shade(brand, 0.06), shade(brand, -0.14)],
                      )
                    : const LinearGradient(
                        colors: [Color(0xFF94A3B8), Color(0xFF64748B)],
                      ),
              ),
              child: Stack(
                children: [
                  PositionedDirectional(
                    end: -30,
                    bottom: -50,
                    child: Container(
                      width: 160,
                      height: 160,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.07),
                      ),
                    ),),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const SchoolLogo(size: 30, onDark: true),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              school?.name ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                          Pill(active ? tr('ACTIVE') : tr('BLOCKED'), onDark: true),
                        ],
                      ),
                      const Spacer(),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          KidAvatar(
                            initials: child.initials,
                            color: color,
                            photoPath: child.photoPath,
                            size: 54,
                            ring: true,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  child.name,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 17,
                                  ),
                                ),
                                Text(
                                  '${child.className ?? ''} · ${child.admissionNo}',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.8),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.qr_code_2_rounded,
                            color: Colors.white.withValues(alpha: 0.9),
                            size: 40,
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            active
                ? tr('Used at the gate, on the bus and to pay in the canteen. If it is lost, block it straight away.')
                : tr('This card is blocked. The school office can print a new one.'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (active) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.danger,
                side: const BorderSide(color: Color(0xFFFECACA), width: 1.5),
              ),
              onPressed: () async {
                if (await blockCardFlow(context, child)) await onChanged();
              },
              icon: const Icon(Icons.block_rounded),
              label: Text(tr('Block lost card')),
            ),
          ],
        ],
      ),
    );
  }
}

/// This year's attendance at a glance; opens the full calendar.
class _AttendanceCard extends StatelessWidget {
  const _AttendanceCard({
    required this.data,
    required this.color,
    required this.onTap,
  });
  final AttendanceMonth data;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final y = data.yearSummary;
    final m = data.summary;
    final text = Theme.of(context).textTheme;
    final month = [
      tr('{0} present', [m.present]),
      if (m.late > 0) tr('{0} late', [m.late]),
      if (m.absent > 0) tr('{0} absent', [m.absent]),
      if (m.leave > 0) tr('{0} on leave', [m.leave]),
    ].join(' · ');
    return Surface(
      onTap: onTap,
      child: Row(
        children: [
          PercentRing(percent: y.percent, color: color, size: 72, stroke: 8),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('This school year'), style: text.labelMedium),
                const SizedBox(height: 2),
                Text(
                  y.days == 0
                      ? tr('Nothing marked yet')
                      : tr('In class {0} of {1} days', [y.present + y.late, y.days]),
                  style: text.titleMedium,
                ),
                if (m.days > 0) ...[
                  const SizedBox(height: 4),
                  Text(tr('This month: {0}', [month]), style: text.bodySmall),
                ],
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.faint),
        ],
      ),
    );
  }
}

/// Latest result and syllabus progress, each opening its full page.
class _LearningCard extends StatelessWidget {
  const _LearningCard({
    required this.child,
    required this.results,
    required this.syllabus,
    required this.timetable,
    required this.color,
  });
  final Child child;
  final List<ReportCardSummary> results;
  final Syllabus syllabus;
  final Timetable? timetable;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final latest = results.isEmpty ? null : results.first;
    void push(Widget w) =>
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => w));
    return Surface(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          ListTile(
            onTap: () => push(TimetableScreen(childId: child.id)),
            contentPadding: const EdgeInsetsDirectional.fromSTEB(16, 4, 12, 4),
            leading: const IconBadge(Icons.schedule_rounded, color: Color(0xFF0D9488)),
            title: Text(tr('Timetable'), style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(timetable == null ? tr('Not added yet') : timetableSummary(timetable!)),
            trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.faint),
          ),
          const Divider(indent: 72, endIndent: 16),
          ListTile(
            onTap: () => latest == null
                ? push(ResultsScreen(childId: child.id))
                : push(
                    ReportCardScreen(
                      child: child,
                      examId: latest.examId,
                      color: color,
                    ),
                  ),
            contentPadding: const EdgeInsetsDirectional.fromSTEB(16, 4, 12, 4),
            leading: latest == null
                ? const IconBadge(
                    Icons.workspace_premium_rounded,
                    color: Color(0xFFE11D48),
                  )
                : GradeBadge(latest.grade, percent: latest.percent),
            title: Text(
              latest == null ? tr('Results') : tr('{0} results', [latest.name]),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              latest == null
                  ? tr('No report cards yet')
                  : [
                      if (latest.percent != null)
                        '${latest.percent!.toStringAsFixed(1)}%',
                      if (latest.position != null)
                        positionLabel(latest.position, latest.classSize),
                    ].join(' · '),
            ),
            trailing: const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.faint,
            ),
          ),
          const Divider(indent: 72, endIndent: 16),
          ListTile(
            onTap: () => push(SyllabusScreen(childId: child.id)),
            contentPadding: const EdgeInsetsDirectional.fromSTEB(16, 4, 12, 4),
            leading: PercentRing(
              percent: syllabus.total == 0 ? null : syllabus.percent.toDouble(),
              color: color,
              size: 44,
              stroke: 5,
            ),
            title: Text(
              tr('Syllabus'),
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              syllabus.total == 0
                  ? tr('Not added yet')
                  : tr('{0} of {1} topics covered', [syllabus.done, syllabus.total]),
            ),
            trailing: const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.faint,
            ),
          ),
        ],
      ),
    );
  }
}
