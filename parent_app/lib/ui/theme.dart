import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'tokens.dart';

const fontFamily = 'Jakarta';

/// Noto Naskh Arabic, for Urdu text.
const urduFontFamily = 'Naskh';

ThemeData buildTheme(Color brand) {
  // English words, names and numbers always use Jakarta; Urdu letters, which Jakarta does not
  // have, come from the Naskh font. In Urdu there is no letter spacing (it breaks the joined
  // letters) and lines take the font's own, taller height.
  final urdu = Lang.isUrdu;
  const family = fontFamily;
  const fallback = [urduFontFamily];
  final scheme = ColorScheme.fromSeed(
    seedColor: brand,
    primary: brand,
    surface: AppColors.surface,
    error: AppColors.danger,
  );
  TextStyle t(
    double size,
    FontWeight w, {
    Color color = AppColors.ink,
    double? height,
    double spacing = 0,
  }) => TextStyle(
    fontFamily: family,
    fontFamilyFallback: fallback,
    fontSize: size,
    fontWeight: w,
    color: color,
    height: urdu ? null : height,
    letterSpacing: urdu ? 0 : spacing,
  );
  final text = TextTheme(
    displaySmall: t(34, FontWeight.w800, spacing: -0.8, height: 1.1),
    headlineMedium: t(28, FontWeight.w800, spacing: -0.6, height: 1.15),
    headlineSmall: t(24, FontWeight.w800, spacing: -0.4, height: 1.2),
    titleLarge: t(20, FontWeight.w700, spacing: -0.2),
    titleMedium: t(16, FontWeight.w700),
    titleSmall: t(14, FontWeight.w700),
    bodyLarge: t(16, FontWeight.w500, color: AppColors.ink2, height: 1.45),
    bodyMedium: t(14.5, FontWeight.w500, color: AppColors.ink2, height: 1.45),
    bodySmall: t(13, FontWeight.w500, color: AppColors.muted, height: 1.4),
    labelLarge: t(15, FontWeight.w700),
    labelMedium: t(13, FontWeight.w600, color: AppColors.muted),
    labelSmall: t(11.5, FontWeight.w700, color: AppColors.muted, spacing: 0.4),
  );
  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(Radii.button),
  );
  return ThemeData(
    useMaterial3: true,
    fontFamily: family,
    fontFamilyFallback: fallback,
    colorScheme: scheme,
    textTheme: text,
    scaffoldBackgroundColor: AppColors.bg,
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.bg,
      surfaceTintColor: Colors.transparent,
      foregroundColor: AppColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: t(22, FontWeight.w800, spacing: -0.4),
      systemOverlayStyle: SystemUiOverlayStyle.dark,
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.card),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 54),
        shape: buttonShape,
        textStyle: text.labelLarge,
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 54),
        shape: buttonShape,
        textStyle: text.labelLarge,
        side: const BorderSide(color: AppColors.line, width: 1.5),
        foregroundColor: AppColors.ink,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        textStyle: text.labelLarge,
        shape: buttonShape,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      labelStyle: t(15, FontWeight.w500, color: AppColors.muted),
      floatingLabelStyle: t(14, FontWeight.w600, color: brand),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.button),
        borderSide: const BorderSide(color: AppColors.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.button),
        borderSide: const BorderSide(color: AppColors.line, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.button),
        borderSide: BorderSide(color: brand, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.button),
        borderSide: const BorderSide(color: AppColors.danger, width: 1.5),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 72,
      indicatorColor: tint(brand, 0.12),
      indicatorShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => t(
          12,
          FontWeight.w700,
          color: s.contains(WidgetState.selected) ? brand : AppColors.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          color: s.contains(WidgetState.selected) ? brand : AppColors.muted,
          size: 25,
        ),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: t(20, FontWeight.w800),
      contentTextStyle: text.bodyMedium,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.ink,
      contentTextStyle: t(14, FontWeight.w600, color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dividerTheme: const DividerThemeData(
      color: AppColors.line,
      thickness: 1,
      space: 1,
    ),
    chipTheme: ChipThemeData(
      side: const BorderSide(color: AppColors.line),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      labelStyle: t(13.5, FontWeight.w600, color: AppColors.ink2),
      backgroundColor: AppColors.surface,
    ),
    listTileTheme: ListTileThemeData(
      titleTextStyle: t(15, FontWeight.w600),
      subtitleTextStyle: t(13, FontWeight.w500, color: AppColors.muted),
      iconColor: AppColors.ink2,
    ),
  );
}
