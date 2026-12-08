import 'package:material_ui/material_ui.dart';

/// Design tokens: one place for colours, spacing, corners and shadows.
/// The school's own colour (brand) comes from the server; everything else is fixed
/// so every school's app looks equally polished.
abstract final class AppColors {
  static const ink = Color(0xFF0F172A); // main text
  static const ink2 = Color(0xFF334155); // secondary text
  static const muted = Color(0xFF64748B); // labels, captions
  static const faint = Color(0xFF94A3B8);
  static const line = Color(0xFFE7EBF0);
  static const bg = Color(0xFFF4F6F9);
  static const surface = Color(0xFFFFFFFF);

  static const success = Color(0xFF15803D);
  static const successSoft = Color(0xFFDCFCE7);
  static const warning = Color(0xFFB45309);
  static const warningSoft = Color(0xFFFEF3C7);
  static const danger = Color(0xFFDC2626);
  static const dangerSoft = Color(0xFFFEE2E2);
  static const info = Color(0xFF2563EB);
  static const infoSoft = Color(0xFFDBEAFE);
  static const gold = Color(0xFFF2C14E);

  /// One colour per child (eldest first), so each child is easy to spot everywhere.
  static const kids = [
    Color(0xFF6366F1), // indigo
    Color(0xFFEC4899), // pink
    Color(0xFFF59E0B), // amber
    Color(0xFF0EA5E9), // sky
    Color(0xFF10B981), // emerald
    Color(0xFF8B5CF6), // violet
  ];
  static Color kid(int index) => kids[index % kids.length];

  static const defaultBrand = Color(0xFF0B6E5F);
}

/// Darker / lighter versions of a colour (for gradients and soft backgrounds).
Color shade(Color c, double amount) {
  final hsl = HSLColor.fromColor(c);
  return hsl.withLightness((hsl.lightness + amount).clamp(0.0, 1.0)).toColor();
}

Color tint(Color c, double opacity) =>
    Color.alphaBlend(c.withValues(alpha: opacity), Colors.white);

Color? parseHex(String? hex) {
  if (hex == null || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(hex)) return null;
  return Color(int.parse('FF${hex.substring(1)}', radix: 16));
}

abstract final class Gap {
  static const xs = 4.0, sm = 8.0, md = 12.0, lg = 16.0, xl = 20.0, xxl = 28.0;
  static const page = 20.0; // left/right page padding
}

abstract final class Radii {
  static const card = 22.0, tile = 16.0, button = 14.0, pill = 999.0;
}

const softShadow = [
  BoxShadow(color: Color(0x0D0F172A), blurRadius: 24, offset: Offset(0, 10)),
  BoxShadow(color: Color(0x0A0F172A), blurRadius: 3, offset: Offset(0, 1)),
];

const tabular = [FontFeature.tabularFigures()];
