import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../app.dart';
import 'tokens.dart';
import '../l10n/l10n.dart';

/// White rounded card with a soft shadow. The basic building block of every screen.
class Surface extends StatelessWidget {
  const Surface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Gap.lg),
    this.onTap,
    this.color,
    this.radius = Radii.card,
    this.gradient,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final Gradient? gradient;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: gradient == null ? (color ?? AppColors.surface) : null,
        gradient: gradient,
        borderRadius: r,
        boxShadow: softShadow,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: r,
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// "Today", "Latest" … with an optional action on the right.
class SectionHeader extends StatelessWidget {
  const SectionHeader(
    this.title, {
    super.key,
    this.action,
    this.onAction,
    this.padding = const EdgeInsets.fromLTRB(4, Gap.xxl, 4, Gap.md),
  });
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        if (action != null)
          GestureDetector(
            onTap: onAction,
            child: Text(
              action!,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.primary,
                fontSize: 14,
              ),
            ),
          ),
      ],
    ),
  );
}

enum Tone { success, warning, danger, info, neutral, brand }

({Color fg, Color bg}) toneColors(BuildContext context, Tone t) => switch (t) {
  Tone.success => (fg: AppColors.success, bg: AppColors.successSoft),
  Tone.warning => (fg: AppColors.warning, bg: AppColors.warningSoft),
  Tone.danger => (fg: AppColors.danger, bg: AppColors.dangerSoft),
  Tone.info => (fg: AppColors.info, bg: AppColors.infoSoft),
  Tone.neutral => (fg: AppColors.ink2, bg: const Color(0xFFF1F5F9)),
  Tone.brand => (
    fg: Theme.of(context).colorScheme.primary,
    bg: tint(Theme.of(context).colorScheme.primary, 0.1),
  ),
};

/// Small rounded status label: "Paid", "In school since 7:45".
class Pill extends StatelessWidget {
  const Pill(
    this.label, {
    super.key,
    this.tone = Tone.neutral,
    this.icon,
    this.onDark = false,
  });
  final String label;
  final Tone tone;
  final IconData? icon;

  /// White-on-transparent, for use on coloured headers.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final c = toneColors(context, tone);
    final fg = onDark ? Colors.white : c.fg;
    return Container(
      padding: EdgeInsetsDirectional.fromSTEB(icon == null ? 10 : 8, 5, 10, 5),
      decoration: BoxDecoration(
        color: onDark ? Colors.white.withValues(alpha: 0.16) : c.bg,
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: fg),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Icon in a soft coloured rounded square.
class IconBadge extends StatelessWidget {
  const IconBadge(this.icon, {super.key, required this.color, this.size = 44});
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: tint(color, 0.12),
      borderRadius: BorderRadius.circular(size * 0.32),
    ),
    child: Icon(icon, color: color, size: size * 0.5),
  );
}

/// A child's photo, or their initials on their own colour.
class KidAvatar extends StatelessWidget {
  const KidAvatar({
    super.key,
    required this.initials,
    required this.color,
    this.photoPath,
    this.size = 48,
    this.ring = false,
  });
  final String initials;
  final Color color;
  final String? photoPath;
  final double size;
  final bool ring;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [shade(color, 0.08), shade(color, -0.1)],
        ),
      ),
      child: Text(
        initials,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.36,
          letterSpacing: 0.5,
        ),
      ),
    );
    Widget inner = fallback;
    if (photoPath != null) {
      inner = FutureBuilder<Uint8List>(
        future: AppScope.of(context).repo.photo(photoPath!),
        builder: (context, snap) => snap.hasData && snap.data!.isNotEmpty
            ? Image.memory(snap.data!, fit: BoxFit.cover, gaplessPlayback: true)
            : fallback,
      );
    }
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(ring ? 3 : 0),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: ring ? Colors.white : null,
        boxShadow: ring ? softShadow : null,
      ),
      child: ClipOval(child: inner),
    );
  }
}

/// The school's logo, or its initials in a crest-like circle.
class SchoolLogo extends StatelessWidget {
  const SchoolLogo({super.key, this.size = 44, this.onDark = false});
  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final school = scope.session.school;
    final brand = Theme.of(context).colorScheme.primary;
    final fallback = Container(
      alignment: Alignment.center,
      color: onDark ? Colors.white : tint(brand, 0.12),
      child: Text(
        school?.initials ?? '',
        style: TextStyle(
          color: brand,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.3,
        ),
      ),
    );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        boxShadow: onDark ? null : softShadow,
      ),
      child: ClipOval(
        child: school?.logoPath == null
            ? fallback
            : Image.network(
                scope.repo.publicUrl(school!.logoPath!),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback,
                semanticLabel: '${school.name} logo',
              ),
      ),
    );
  }
}

/// Big round-cornered icon button used in the "Quick actions" row.
class QuickAction extends StatelessWidget {
  const QuickAction({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    label: label,
    excludeSemantics: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Radii.tile),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconBadge(icon, color: color, size: 54),
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.ink2,
                height: 1.2,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Friendly message when a list is empty.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconBadge(icon, color: Theme.of(context).colorScheme.primary, size: 72),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 6),
        Text(
          message,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: AppColors.muted),
        ),
        if (action != null) ...[const SizedBox(height: 16), action!],
      ],
    ),
  );
}

/// Placeholder blocks that gently pulse while a screen loads.
class SkeletonList extends StatefulWidget {
  const SkeletonList({super.key});

  @override
  State<SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<SkeletonList>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget box(double h, {double? w}) => Container(
      height: h,
      width: w,
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: const Color(0xFFE5E9EF),
        borderRadius: BorderRadius.circular(Radii.card),
      ),
    );
    return Semantics(
      label: tr('Loading'),
      child: FadeTransition(
        opacity: Tween(begin: 0.45, end: 1.0).animate(_c),
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.all(Gap.page),
          children: [
            box(22, w: 160),
            box(170),
            box(22, w: 120),
            box(86),
            box(86),
          ],
        ),
      ),
    );
  }
}

/// Label above a value, used in detail grids.
class LabelValue extends StatelessWidget {
  const LabelValue(this.label, this.value, {super.key});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label.toUpperCase(), style: Theme.of(context).textTheme.labelSmall),
      const SizedBox(height: 3),
      Text(
        value,
        style: const TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 14.5,
          color: AppColors.ink,
        ),
      ),
    ],
  );
}
