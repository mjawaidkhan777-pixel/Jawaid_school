import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../l10n/l10n.dart';

/// "English | اردو". Each choice is written in its own language, so anyone can
/// find it whichever language the app is showing.
class LanguageSwitch extends StatelessWidget {
  const LanguageSwitch({super.key});

  @override
  Widget build(BuildContext context) {
    final session = AppScope.of(context).session;
    return Semantics(
      label: 'Language, زبان',
      child: SegmentedButton<String>(
        showSelectedIcon: false,
        style: SegmentedButton.styleFrom(
          visualDensity: VisualDensity.compact,
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
        segments: [for (final code in Lang.supported) ButtonSegment(value: code, label: Text(Lang.names[code]!))],
        selected: {session.language},
        onSelectionChanged: (s) => session.setLanguage(s.first),
      ),
    );
  }
}

/// A one-tap switch for the app bar: shows the other language's name.
class LanguageToggle extends StatelessWidget {
  const LanguageToggle({super.key});

  @override
  Widget build(BuildContext context) {
    final session = AppScope.of(context).session;
    final other = Lang.isUrdu ? 'en' : 'ur';
    return TextButton(
      style: TextButton.styleFrom(foregroundColor: Colors.white, textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
      onPressed: () => session.setLanguage(other),
      child: Semantics(label: 'Language, زبان: ${Lang.names[other]}', child: Text(Lang.names[other]!)),
    );
  }
}
