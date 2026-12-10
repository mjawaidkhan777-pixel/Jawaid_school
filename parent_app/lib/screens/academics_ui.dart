import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../ui/kit.dart';
import '../ui/tokens.dart';
import '../util/format.dart';
import '../l10n/l10n.dart';

/// Shared look for homework, attendance, calendar and notices.

/// Each subject gets its own icon and colour, so a list of homework is easy to scan.
({IconData icon, Color color}) subjectStyle(String subject) {
  final s = subject.toLowerCase();
  bool has(List<String> words) => words.any(s.contains);
  if (has(['math'])) {
    return (icon: Icons.calculate_rounded, color: const Color(0xFF3B82F6));
  }
  if (has(['english', 'reading', 'phonics'])) {
    return (icon: Icons.menu_book_rounded, color: const Color(0xFF8B5CF6));
  }
  if (has(['urdu'])) {
    return (icon: Icons.history_edu_rounded, color: const Color(0xFF14B8A6));
  }
  if (has(['science', 'physics', 'chemistry', 'biology'])) {
    return (icon: Icons.science_rounded, color: const Color(0xFF10B981));
  }
  if (has(['islam', 'quran', 'nazra'])) {
    return (icon: Icons.mosque_rounded, color: const Color(0xFF16A34A));
  }
  if (has(['computer', 'ict', 'coding'])) {
    return (icon: Icons.computer_rounded, color: const Color(0xFF0EA5E9));
  }
  if (has(['social', 'history', 'geography', 'pak'])) {
    return (icon: Icons.public_rounded, color: const Color(0xFFF97316));
  }
  if (has(['art', 'drawing', 'music'])) {
    return (icon: Icons.palette_rounded, color: const Color(0xFFEC4899));
  }
  return (icon: Icons.assignment_rounded, color: const Color(0xFF64748B));
}

({String label, Color fg, Color bg}) attendanceStyle(
  String status,
) => switch (status) {
  'present' => (
    label: tr('Present'),
    fg: AppColors.success,
    bg: AppColors.successSoft,
  ),
  'absent' => (label: tr('Absent'), fg: AppColors.danger, bg: AppColors.dangerSoft),
  'late' => (label: tr('Late'), fg: AppColors.warning, bg: AppColors.warningSoft),
  'leave' => (label: tr('Leave'), fg: AppColors.info, bg: AppColors.infoSoft),
  _ => (label: status, fg: AppColors.ink2, bg: const Color(0xFFF1F5F9)),
};

({String label, IconData icon, Color color}) eventStyle(String kind) =>
    switch (kind) {
      'holiday' => (
        label: tr('Holiday'),
        icon: Icons.celebration_rounded,
        color: const Color(0xFF10B981),
      ),
      'exam' => (
        label: tr('Exams'),
        icon: Icons.edit_note_rounded,
        color: const Color(0xFFEF4444),
      ),
      'meeting' => (
        label: tr('Meeting'),
        icon: Icons.groups_rounded,
        color: const Color(0xFF3B82F6),
      ),
      _ => (
        label: tr('Event'),
        icon: Icons.star_rounded,
        color: const Color(0xFFF59E0B),
      ),
    };

/// Calendar-page style date: "DEC" over a big "25".
class DateTile extends StatelessWidget {
  const DateTile(
    this.isoDate, {
    super.key,
    required this.color,
    this.size = 52,
  });
  final String isoDate;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final d = DateTime.parse(isoDate);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: tint(color, 0.12),
        borderRadius: BorderRadius.circular(14),
      ),
      padding: const EdgeInsets.all(4),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              monthShort(d.month).toUpperCase(),
              style: TextStyle(
                color: color,
                fontSize: size * 0.2,
                fontWeight: FontWeight.w800,
                letterSpacing: spaced(0.6),
                height: 1.1,
              ),
            ),
            Text(
              '${d.day}',
              style: TextStyle(
                color: shade(color, -0.12),
                fontSize: size * 0.4,
                fontWeight: FontWeight.w800,
                height: 1.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Round progress ring with the percentage in the middle.
class PercentRing extends StatelessWidget {
  const PercentRing({
    super.key,
    required this.percent,
    required this.color,
    this.size = 96,
    this.stroke = 10,
  });
  final double? percent;
  final Color color;
  final double size;
  final double stroke;

  @override
  Widget build(BuildContext context) {
    final p = percent;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(
          value: (p ?? 0) / 100,
          color: color,
          stroke: stroke,
        ),
        child: Center(
          child: FittedBox(
            child: Padding(
              padding: EdgeInsets.all(stroke + 4),
              child: Text(
                p == null ? '–' : '${p.round()}%',
                style: TextStyle(
                  fontSize: size * 0.24,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                  fontFeatures: tabular,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.value,
    required this.color,
    required this.stroke,
  });
  final double value;
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2);
    final track = Paint()
      ..color = tint(color, 0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(r, 0, math.pi * 2, false, track);
    if (value <= 0) return;
    final arc = Paint()
      ..shader = SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: math.pi * 1.5,
        colors: [shade(color, 0.08), shade(color, -0.1)],
        transform: const GradientRotation(-math.pi / 2),
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke;
    canvas.drawArc(
      r,
      -math.pi / 2,
      math.pi * 2 * value.clamp(0, 1),
      false,
      arc,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color;
}

/// A row of child chips (with an optional "All") to switch whose things are shown.
class ChildSwitcher extends StatelessWidget {
  const ChildSwitcher({
    super.key,
    required this.children,
    required this.selected,
    required this.onSelect,
    this.allowAll = false,
  });
  final List<Child> children;

  /// Null = "All".
  final String? selected;
  final ValueChanged<String?> onSelect;
  final bool allowAll;

  @override
  Widget build(BuildContext context) {
    if (children.length < 2 && !allowAll) return const SizedBox.shrink();
    final brand = Theme.of(context).colorScheme.primary;
    Widget chip({
      required String label,
      required bool on,
      required Color color,
      Widget? leading,
      required VoidCallback onTap,
    }) => Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: Semantics(
        button: true,
        selected: on,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(Radii.pill),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: EdgeInsetsDirectional.fromSTEB(leading == null ? 16 : 5, 5, 16, 5),
            decoration: BoxDecoration(
              color: on ? color : AppColors.surface,
              borderRadius: BorderRadius.circular(Radii.pill),
              border: Border.all(
                color: on ? color : AppColors.line,
                width: 1.5,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (leading != null) ...[leading, const SizedBox(width: 8)],
                Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: on ? Colors.white : AppColors.ink2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Gap.page),
        children: [
          if (allowAll)
            chip(
              label: tr('All'),
              on: selected == null,
              color: brand,
              onTap: () => onSelect(null),
            ),
          for (final (i, c) in children.indexed)
            chip(
              label: c.firstName,
              on: selected == c.id,
              color: AppColors.kid(i),
              leading: KidAvatar(
                initials: c.initials,
                color: AppColors.kid(i),
                photoPath: c.photoPath,
                size: 30,
                ring: selected == c.id,
              ),
              onTap: () => onSelect(c.id),
            ),
        ],
      ),
    );
  }
}

/// Overlapping little avatars for "which of my children".
class KidStack extends StatelessWidget {
  const KidStack({
    super.key,
    required this.all,
    required this.ids,
    this.size = 26,
  });
  final List<Child> all;
  final List<String> ids;
  final double size;

  @override
  Widget build(BuildContext context) {
    final kids = [
      for (final (i, c) in all.indexed)
        if (ids.contains(c.id)) (i, c),
    ];
    if (kids.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      width: size + (kids.length - 1) * size * 0.62,
      height: size,
      child: Stack(
        children: [
          for (final (n, (i, c)) in kids.indexed)
            PositionedDirectional(
              start: n * size * 0.62,
              child: KidAvatar(
                initials: c.initials,
                color: AppColors.kid(i),
                photoPath: c.photoPath,
                size: size,
                ring: true,
              ),),
        ],
      ),
    );
  }
}

/// One homework item as a card.
class HomeworkCard extends StatelessWidget {
  const HomeworkCard({
    super.key,
    required this.hw,
    required this.children,
    this.showDue = true,
  });
  final Homework hw;
  final List<Child> children;

  /// Off when the list is already grouped under "Due today" etc.
  final bool showDue;

  @override
  Widget build(BuildContext context) {
    final s = subjectStyle(hw.subject);
    final diff = daysFromToday(hw.dueOn);
    final tone = diff == 0
        ? Tone.warning
        : diff == 1
        ? Tone.brand
        : Tone.neutral;
    final names = [
      for (final c in children)
        if (hw.studentIds.contains(c.id)) c.firstName,
    ].join(' & ');
    return Surface(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(s.icon, color: s.color, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  hw.subject.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: s.color,
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                    letterSpacing: spaced(0.8),
                  ),
                ),
              ),
              if (showDue)
                Flexible(
                  child: Pill(
                    dueLabel(hw.dueOn),
                    tone: tone,
                    icon: Icons.schedule_rounded,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            hw.title,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(height: 1.3),
          ),
          if (hw.details != null && hw.details!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              hw.details!,
              style: const TextStyle(color: AppColors.ink2, height: 1.4),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              KidStack(all: children, ids: hw.studentIds),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  [
                    if (names.isNotEmpty) names,
                    hw.className,
                    if (hw.teacherName != null) hw.teacherName!,
                  ].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Compact one-line homework row (home screen, child page).
class HomeworkRow extends StatelessWidget {
  const HomeworkRow({
    super.key,
    required this.hw,
    required this.children,
    this.onTap,
  });
  final Homework hw;
  final List<Child> children;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = subjectStyle(hw.subject);
    final names = [
      for (final c in children)
        if (hw.studentIds.contains(c.id)) c.firstName,
    ].join(' & ');
    final diff = daysFromToday(hw.dueOn);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            IconBadge(s.icon, color: s.color, size: 44),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hw.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [if (names.isNotEmpty) names, hw.subject].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              diff <= 1
                  ? relativeDay(hw.dueOn)
                  : shortDay(hw.dueOn).split(' ').first,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: diff == 0 ? AppColors.warning : AppColors.ink2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact calendar row: date tile, title, kind and dates.
class EventRow extends StatelessWidget {
  const EventRow({super.key, required this.e, this.onTap});
  final SchoolEvent e;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = eventStyle(e.kind);
    final days = daysFromToday(e.startsOn);
    final when = days <= 0
        ? (e.multiDay ? tr('Now on') : tr('Today'))
        : days == 1
        ? tr('Tomorrow')
        : tr('In {0} days', [days]);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            DateTile(e.startsOn, color: s.color, size: 48),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    e.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${s.label} · ${dateRange(e.startsOn, e.endsOn)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              when,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: days <= 1 ? s.color : AppColors.ink2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Colour for a grade: greens at the top, red for a fail. Schools may name their
/// own grades, so an unknown name is coloured by the [percent] it stands for.
Color gradeColor(String? grade, [double? percent]) => switch (grade) {
  'A1' || 'A*' || 'A+' || 'A' => AppColors.success,
  'B' || 'C' => AppColors.info,
  'D' || 'E' => AppColors.warning,
  'F' || 'U' => AppColors.danger,
  _ when percent != null =>
    percent >= 70
        ? AppColors.success
        : percent >= 50
        ? AppColors.info
        : percent >= 33
        ? AppColors.warning
        : AppColors.danger,
  _ => AppColors.muted,
};

/// "2nd of 8"
String positionLabel(int? position, int classSize) {
  if (position == null) return '–';
  final v = position % 100;
  const s = ['th', 'st', 'nd', 'rd'];
  final suffix = (v >= 11 && v <= 13)
      ? 'th'
      : (position % 10 < 4 ? s[position % 10] : 'th');
  return Lang.isUrdu ? tr('{0} of {1}', [position, classSize]) : '$position$suffix of $classSize';
}

String marksText(double n) =>
    n == n.roundToDouble() ? n.toInt().toString() : n.toStringAsFixed(1);

/// A round grade badge, e.g. "A1".
class GradeBadge extends StatelessWidget {
  const GradeBadge(
    this.grade, {
    super.key,
    this.size = 44,
    this.onDark = false,
    this.percent,
  });
  final String? grade;
  final double size;
  final bool onDark;

  /// The score behind the grade, used to colour grade names the app does not know.
  final double? percent;

  @override
  Widget build(BuildContext context) {
    final c = gradeColor(grade, percent);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: onDark ? Colors.white : tint(c, 0.12),
        border: Border.all(
          color: onDark ? Colors.white : tint(c, 0.35),
          width: 1.5,
        ),
      ),
      child: FittedBox(
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Text(
            grade ?? '–',
            style: TextStyle(
              fontSize: size * 0.4,
              fontWeight: FontWeight.w800,
              color: c,
            ),
          ),
        ),
      ),
    );
  }
}

/// A slim progress bar with an optional marker (e.g. the class average).
class ScoreBar extends StatelessWidget {
  const ScoreBar({
    super.key,
    required this.percent,
    required this.color,
    this.marker,
    this.height = 8,
  });
  final double percent;
  final Color color;
  final double? marker;
  final double height;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final w = box.maxWidth;
      return SizedBox(
        height: height + 6,
        child: Stack(
          alignment: AlignmentDirectional.centerStart,
          children: [
            Container(
              height: height,
              decoration: BoxDecoration(
                color: tint(color, 0.13),
                borderRadius: BorderRadius.circular(height),
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 500),
              curve: Curves.easeOutCubic,
              height: height,
              width: w * (percent.clamp(0, 100) / 100),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [shade(color, -0.12), color]),
                borderRadius: BorderRadius.circular(height),
              ),
            ),
            if (marker != null)
              PositionedDirectional(
                start: (w * (marker!.clamp(0, 100) / 100) - 1.5).clamp(0, w - 3),
                child: Container(
                  width: 3,
                  height: height + 6,
                  decoration: BoxDecoration(
                    color: AppColors.ink2,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),),
          ],
        ),
      );
    },
  );
}
