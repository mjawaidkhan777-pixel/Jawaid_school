import 'package:material_ui/material_ui.dart';

import 'ur.dart';

/// The app's languages. English is the source text; Urdu is written right to left.
abstract final class Lang {
  /// 'en' or 'ur'. Set by the session when the person picks a language.
  static String code = 'en';
  static bool get isUrdu => code == 'ur';
  static const supported = ['en', 'ur'];

  /// How each language names itself, for the language switch.
  static const names = {'en': 'English', 'ur': 'اردو'};
}

/// Translates [en] into the current language. Placeholders {0}, {1}… take [args] in order:
///   tr('Pay {0}', [money(total)])
/// Text with no Urdu yet stays in English, so nothing is ever blank.
String tr(String en, [List<Object?> args = const []]) {
  var s = Lang.isUrdu ? (urdu[en] ?? en) : en;
  for (var i = 0; i < args.length; i++) {
    // In Urdu "74%" would show as "%74" unless it is kept left to right.
    if (Lang.isUrdu) s = s.replaceAll('{$i}%', ltr('${args[i]}%'));
    s = s.replaceAll('{$i}', '${args[i]}');
  }
  return s;
}

/// Picks the right words for one or many: plural(n, '{0} child', '{0} children').
/// Keeps a phone number or code in left-to-right order inside Urdu text.
String ltr(String s) => Lang.isUrdu ? '\u2066$s\u2069' : s;

/// Where left-to-right input (emails, numbers) sits: on the right in Urdu, under the label.
TextAlign get latinAlign => Lang.isUrdu ? TextAlign.right : TextAlign.left;

/// Letter spacing breaks the joined letters of Urdu, so it is off in Urdu.
double spaced(double v) => Lang.isUrdu ? 0 : v;

/// Picks the right words for one or many: plural(n, '{0} child', '{0} children').
String plural(int n, String one, String many) => tr(n == 1 ? one : many, [n]);
