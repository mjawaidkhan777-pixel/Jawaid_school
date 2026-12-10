import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parent_app/l10n/l10n.dart';
import 'package:parent_app/l10n/ur.dart';
import 'package:parent_app/util/format.dart';

void main() {
  tearDown(() => Lang.code = 'en');

  test('every text in the app has an Urdu translation', () {
    final pattern = RegExp(r"""\btr\(\s*(?:'((?:[^'\\]|\\.)*)'|"((?:[^"\\]|\\.)*)")""");
    final pluralPattern = RegExp(r"""\bplural\([^,]+,\s*'((?:[^'\\]|\\.)*)',\s*'((?:[^'\\]|\\.)*)'""");
    final missing = <String>{};
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart') || f.path.contains('l10n')) continue;
      final src = f.readAsStringSync();
      final keys = [
        for (final m in pattern.allMatches(src)) m.group(1) ?? m.group(2)!,
        for (final m in pluralPattern.allMatches(src)) ...[m.group(1)!, m.group(2)!],
      ];
      for (final k in keys) {
        final key = k
            .replaceAll(r"\'", "'")
            .replaceAll(r'\"', '"')
            .replaceAll(r'\$', r'$')
            .replaceAll(r'\n', '\n');
        if (!urdu.containsKey(key)) missing.add('${f.path}: $key');
      }
    }
    expect(missing, isEmpty);
  });

  test('Urdu keeps every {0} placeholder', () {
    final ph = RegExp(r'\{\d\}');
    for (final e in urdu.entries) {
      // "{1}" holding an English plural "s" is not needed in Urdu.
      final en = ph.allMatches(e.key).map((m) => m[0]).toSet();
      final ur = ph.allMatches(e.value).map((m) => m[0]).toSet();
      expect(en.containsAll(ur), isTrue, reason: e.key);
      expect(ur.length >= en.length - 1, isTrue, reason: e.key);
    }
  });

  test('dates and times read naturally in Urdu', () {
    Lang.code = 'ur';
    expect(tr('Today'), 'آج');
    expect(tr('{0} of {1} topics', [3, 8]), '8 میں سے 3 اسباق');
    expect(dateLabel('2027-01-10'), '10 جنوری 2027');
    expect(timeLabel(DateTime(2027, 1, 10, 7, 52)), 'صبح 7:52');
    expect(timeLabel(DateTime(2027, 1, 10, 13, 5)), 'دوپہر 1:05');
    expect(timeLabel(DateTime(2027, 1, 10, 20, 0)), 'رات 8:00');
    expect(ordinal(2), 'دوسرا');
    expect(money(150000), 'Rs 1,500');
    Lang.code = 'en';
    expect(dateLabel('2027-01-10'), '10 Jan 2027');
    expect(timeLabel(DateTime(2027, 1, 10, 7, 52)), '7:52 AM');
  });
}
