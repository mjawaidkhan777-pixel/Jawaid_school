import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../ui/kit.dart';
import '../ui/tokens.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import 'child_screen.dart';
import 'flows.dart';
import 'home_shell.dart';
import 'academics_ui.dart';
import 'attendance_screen.dart';
import 'calendar_screen.dart';
import 'homework_screen.dart';
import 'notice_board_screen.dart';
import 'results_screen.dart';
import 'help_screen.dart';
import 'syllabus_screen.dart';
import 'timetable_screen.dart';
import '../l10n/l10n.dart';

class _HomeData {
  _HomeData(
    this.children,
    this.fees,
    this.alerts,
    this.homework,
    this.events,
    this.notices,
  );
  final List<Child> children;
  final InvoiceSummary fees;
  final List<AppNotification> alerts;
  final List<Homework> homework;
  final List<SchoolEvent> events;
  final List<Notice> notices;

  List<Homework> get dueHomework =>
      homework.where((h) => daysFromToday(h.dueOn) >= 0).toList();

  /// The newest pinned notice, shown on the home screen.
  Notice? get pinned => notices.where((n) => n.pinned).firstOrNull;
}

/// The first thing a parent sees: what matters today, answered without tapping.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.of(context).repo;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: AsyncView<_HomeData>(
          load: () async {
            final r = await Future.wait([
              repo.children(),
              repo.invoices(),
              repo.notifications(),
              repo.homework(),
              repo.calendar(),
              repo.notices(),
              repo.unreadMessages().catchError((_) => 0),
            ]);
            final alerts = r[2] as List<AppNotification>;
            if (context.mounted) {
              context.findAncestorStateOfType<HomeShellState>()?.setUnread(
                alerts.where((n) => !n.read).length,
              );
              context.findAncestorStateOfType<HomeShellState>()?.setUnreadMessages(r[6] as int);
            }
            return _HomeData(
              r[0] as List<Child>,
              r[1] as InvoiceSummary,
              alerts,
              r[3] as List<Homework>,
              r[4] as List<SchoolEvent>,
              r[5] as List<Notice>,
            );
          },
          builder: (context, d, reload) {
            final shell = context.findAncestorStateOfType<HomeShellState>();
            Future<void> afterChange(bool changed) async {
              if (changed) shell?.refreshAll();
            }

            Future<void> openChild(Child c) async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ChildScreen(
                    childId: c.id,
                    name: c.name,
                    color: kidColor(d.children, c.id),
                  ),
                ),
              );
              await reload();
            }

            Future<void> open(Widget screen) async {
              await Navigator.of(context)
                  .push(MaterialPageRoute<void>(builder: (_) => screen));
            }

            return ListView(
              padding: EdgeInsets.zero,
              children: [
                _Header(
                  fees: d.fees,
                  unread: d.alerts.where((n) => !n.read).length,
                  onPay: () async => afterChange(await payAllFlow(context)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Gap.page,
                    0,
                    Gap.page,
                    Gap.xxl,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SectionHeader(
                        tr('Today'),
                        padding: const EdgeInsets.fromLTRB(
                          4,
                          Gap.xl,
                          4,
                          Gap.md,
                        ),
                      ),
                      if (d.children.isEmpty)
                        Surface(
                          child: EmptyState(
                            icon: Icons.family_restroom_rounded,
                            title: tr('No children linked yet'),
                            message: tr('Please ask the school office to link your children to this account.'),
                          ),
                        )
                      else
                        Surface(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Column(
                            children: [
                              for (final (i, c) in d.children.indexed) ...[
                                if (i > 0)
                                  const Divider(indent: 76, endIndent: 16),
                                _ChildRow(
                                  child: c,
                                  color: AppColors.kid(i),
                                  onTap: () => openChild(c),
                                ),
                              ],
                            ],
                          ),
                        ),
                      if (d.children.isNotEmpty) ...[
                        SectionHeader(tr('Quick actions')),
                        Surface(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 14,
                          ),
                          child: Column(
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: QuickAction(
                                      icon: Icons.schedule_rounded,
                                      label: tr('Timetable'),
                                      color: const Color(0xFF0D9488),
                                      onTap: () => open(const TimetableScreen()),
                                    ),
                                  ),
                                  Expanded(
                                    child: QuickAction(
                                      icon: Icons.menu_book_rounded,
                                      label: tr('Homework'),
                                      color: const Color(0xFF8B5CF6),
                                      onTap: () => open(const HomeworkScreen()),
                                    ),
                                  ),
                                  Expanded(
                                    child: QuickAction(
                                      icon: Icons.event_available_rounded,
                                      label: tr('Attendance'),
                                      color: const Color(0xFF6366F1),
                                      onTap: () => open(const AttendanceScreen()),
                                    ),
                                  ),
                                  Expanded(
                                    child: QuickAction(
                                      icon: Icons.workspace_premium_rounded,
                                      label: tr('Results'),
                                      color: const Color(0xFFE11D48),
                                      onTap: () => open(const ResultsScreen()),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: QuickAction(
                                      icon: Icons.auto_stories_rounded,
                                      label: tr('Syllabus'),
                                      color: const Color(0xFF10B981),
                                      onTap: () => open(const SyllabusScreen()),
                                    ),
                                  ),
                                  Expanded(
                                    child: QuickAction(
                                      icon: Icons.calendar_month_rounded,
                                      label: tr('Calendar'),
                                      color: const Color(0xFF0EA5E9),
                                      onTap: () => open(const SchoolCalendarScreen()),
                                    ),
                                  ),
                                  Expanded(
                                    child: QuickAction(
                                      icon: Icons.campaign_rounded,
                                      label: tr('Notices'),
                                      color: const Color(0xFFF59E0B),
                                      onTap: () => open(const NoticeBoardScreen()),
                                    ),
                                  ),
                                  Expanded(
                                    child: QuickAction(
                                      icon: Icons.help_rounded,
                                      label: tr('Help'),
                                      color: const Color(0xFF64748B),
                                      onTap: () => open(const HelpScreen()),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        SectionHeader(
                          tr('Homework due'),
                          action: tr('See all'),
                          onAction: () => open(const HomeworkScreen()),
                        ),
                        if (d.dueHomework.isEmpty)
                          Surface(
                            child: Row(
                              children: [
                                const IconBadge(
                                  Icons.task_alt_rounded,
                                  color: Color(0xFF10B981),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Text(
                                    tr('No homework due. New homework will appear here.'),
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(fontWeight: FontWeight.w600),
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
                                for (final (i, h)
                                    in d.dueHomework.take(3).indexed) ...[
                                  if (i > 0)
                                    const Divider(indent: 74, endIndent: 16),
                                  HomeworkRow(
                                    hw: h,
                                    children: d.children,
                                    onTap: () => open(const HomeworkScreen()),
                                  ),
                                ],
                              ],
                            ),
                          ),
                      ],
                      if (d.pinned != null) ...[
                        SectionHeader(tr('Notice board')),
                        NoticeCard(
                          n: d.pinned!,
                          maxLines: 3,
                          onTap: () => open(const NoticeBoardScreen()),
                        ),
                      ],
                      if (d.events.isNotEmpty) ...[
                        SectionHeader(
                          tr('Coming up'),
                          action: tr('Calendar'),
                          onAction: () => open(const SchoolCalendarScreen()),
                        ),
                        Surface(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Column(
                            children: [
                              for (final (i, e)
                                  in d.events.take(3).indexed) ...[
                                if (i > 0)
                                  const Divider(indent: 78, endIndent: 16),
                                EventRow(
                                  e: e,
                                  onTap: () =>
                                      open(const SchoolCalendarScreen()),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// School-coloured header with the greeting, and the fees card overlapping it.
class _Header extends StatelessWidget {
  const _Header({
    required this.fees,
    required this.unread,
    required this.onPay,
  });
  final InvoiceSummary fees;
  final int unread;
  final VoidCallback onPay;

  String _greeting() {
    final h = DateTime.now().hour;
    return h < 12
        ? tr('Good morning')
        : (h < 17 ? tr('Good afternoon') : tr('Good evening'));
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final brand = Theme.of(context).colorScheme.primary;
    final top = MediaQuery.paddingOf(context).top;
    final name = scope.session.user?.name.split(' ').first ?? '';
    final school = scope.session.school;
    return Stack(
      children: [
        // Coloured backdrop with soft decorative circles.
        Container(
          height: top + 196,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [shade(brand, 0.04), shade(brand, -0.12)],
            ),
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(32),
            ),
          ),
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(32),
            ),
            child: Stack(
              children: [
                PositionedDirectional(
                  end: -60,
                  top: -40,
                  child: _Circle(220, Colors.white.withValues(alpha: 0.07)),),
                PositionedDirectional(
                  start: -40,
                  bottom: -70,
                  child: _Circle(160, Colors.white.withValues(alpha: 0.05)),),
              ],
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(Gap.page, top + 14, Gap.page, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const SchoolLogo(size: 40, onDark: true),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      school?.name ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.9),
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  _BellButton(unread: unread),
                ],
              ),
              const SizedBox(height: 22),
              Text(
                _greeting(),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.75),
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                name,
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(color: Colors.white),
              ),
              const SizedBox(height: 18),
              _FeesCard(fees: fees, onPay: onPay),
            ],
          ),
        ),
      ],
    );
  }
}

class _Circle extends StatelessWidget {
  const _Circle(this.size, this.color);
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
  );
}

class _BellButton extends StatelessWidget {
  const _BellButton({required this.unread});
  final int unread;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    label: unread == 0 ? tr('Alerts') : tr('Alerts, {0} new', [unread]),
    excludeSemantics: true,
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: () => context.findAncestorStateOfType<HomeShellState>()?.goTo(HomeShellState.alertsTab),
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: 0.16),
        ),
        child: Badge(
          isLabelVisible: unread > 0,
          label: Text('$unread'),
          backgroundColor: AppColors.gold,
          textColor: AppColors.ink,
          offset: const Offset(6, -6),
          child: const Icon(
            Icons.notifications_none_rounded,
            color: Colors.white,
          ),
        ),
      ),
    ),
  );
}

class _FeesCard extends StatelessWidget {
  const _FeesCard({required this.fees, required this.onPay});
  final InvoiceSummary fees;
  final VoidCallback onPay;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final shell = context.findAncestorStateOfType<HomeShellState>();
    if (fees.outstandingMinor <= 0) {
      return Surface(
        padding: const EdgeInsets.all(18),
        onTap: () => shell?.goTo(1),
        child: Row(
          children: [
            const IconBadge(
              Icons.verified_rounded,
              color: AppColors.success,
              size: 52,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr('All fees paid'), style: text.titleMedium),
                  const SizedBox(height: 2),
                  Text(
                    tr('Thank you! New vouchers arrive at the start of each month.'),
                    style: text.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    final due = fees.nextDueDate == null
        ? null
        : DateTime.parse(fees.nextDueDate!);
    final today = DateTime.now();
    final daysLeft = due
        ?.difference(DateTime(today.year, today.month, today.day))
        .inDays;
    final (dueLabel, dueTone) = switch (daysLeft) {
      null => ('', Tone.neutral),
      < 0 => (tr('Overdue'), Tone.danger),
      0 => (tr('Due today'), Tone.danger),
      <= 5 => (tr('Due in {0} day{1}', [daysLeft, daysLeft == 1 ? '' : 's']), Tone.warning),
      _ => (tr('Due {0}', [dateLabel(fees.nextDueDate!)]), Tone.neutral),
    };
    final saved = fees.open.fold<int>(0, (t, i) => t + i.siblingDiscountMinor);
    final kids = fees.open
        .map((i) => i.studentName.split(' ').first)
        .toSet()
        .join(', ');
    return Surface(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(tr('Fees due'), style: text.labelMedium),
              const SizedBox(width: 8),
              if (dueLabel.isNotEmpty)
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Pill(
                      dueLabel,
                      tone: dueTone,
                      icon: Icons.event_rounded,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              money(fees.outstandingMinor),
              style: text.displaySmall?.copyWith(fontFeatures: tabular),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            tr('{0} voucher{1} · {2}', [fees.open.length, fees.open.length == 1 ? '' : 's', kids]),
            style: text.bodySmall,
          ),
          if (saved > 0) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.successSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.savings_rounded,
                    color: AppColors.success,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: tr('Sibling discount saves you ')),
                          TextSpan(
                            text: money(saved),
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                      style: const TextStyle(
                        color: AppColors.success,
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: FilledButton(
                  onPressed: onPay,
                  child: Text(tr('Pay {0}', [money(fees.outstandingMinor)])),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: OutlinedButton(
                  onPressed: () => shell?.goTo(1),
                  child: Text(tr('Details')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChildRow extends StatelessWidget {
  const _ChildRow({
    required this.child,
    required this.color,
    required this.onTap,
  });
  final Child child;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = todayStatus(child);
    final low = child.walletBalanceMinor < 10000;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 12, 12),
        child: Row(
          children: [
            KidAvatar(
              initials: child.initials,
              color: color,
              photoPath: child.photoPath,
              size: 48,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    child.name,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: tr('{0} · Canteen ', [child.className ?? ''])),
                        TextSpan(
                          text: money(child.walletBalanceMinor),
                          style: TextStyle(
                            color: low ? AppColors.warning : null,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  Pill(s.label, tone: s.tone, icon: s.icon),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.faint),
          ],
        ),
      ),
    );
  }
}
