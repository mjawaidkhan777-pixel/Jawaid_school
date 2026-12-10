import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../l10n/l10n.dart';

/// "English | اردو". Each choice is written in its own language, so a parent
/// can find it whichever language the app is showing.
class LanguageSwitch extends StatelessWidget {
  const LanguageSwitch({super.key, this.onDark = false});

  /// For the coloured sign-in header.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final session = AppScope.of(context).session;
    final scheme = Theme.of(context).colorScheme;
    final fg = onDark ? Colors.white : scheme.primary;
    return Semantics(
      label: 'Language, زبان',
      child: SegmentedButton<String>(
        showSelectedIcon: false,
        style: SegmentedButton.styleFrom(
          foregroundColor: onDark ? Colors.white : null,
          selectedForegroundColor: onDark ? scheme.primary : Colors.white,
          selectedBackgroundColor: onDark ? Colors.white : scheme.primary,
          side: BorderSide(color: fg.withValues(alpha: onDark ? 0.6 : 0.35)),
          visualDensity: VisualDensity.compact,
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
        segments: [
          for (final code in Lang.supported)
            ButtonSegment(value: code, label: Text(Lang.names[code]!)),
        ],
        selected: {session.language},
        onSelectionChanged: (s) => session.setLanguage(s.first),
      ),
    );
  }
}
