import '../l10n/l10n.dart';

/// Formats minor units (paisa) as "Rs 1,500".
String money(int minor) {
  final negative = minor < 0;
  final abs = minor.abs();
  final digits = (abs ~/ 100).toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write(',');
    buf.write(digits[i]);
  }
  final paisa = abs % 100;
  return '${negative ? '−' : ''}Rs $buf${paisa == 0 ? '' : '.${paisa.toString().padLeft(2, '0')}'}';
}

String timeLabel(DateTime t) {
  final l = t.toLocal();
  final h = l.hour % 12 == 0 ? 12 : l.hour % 12;
  final m = l.minute.toString().padLeft(2, '0');
  if (Lang.isUrdu) {
    // Urdu says the part of the day: صبح (morning), دوپہر (afternoon), شام (evening), رات (night).
    final part = l.hour < 4 ? 'رات' : l.hour < 12 ? 'صبح' : l.hour < 16 ? 'دوپہر' : l.hour < 19 ? 'شام' : 'رات';
    return '$part $h:$m';
  }
  return '$h:$m ${l.hour < 12 ? 'AM' : 'PM'}';
}

Map<String, String> get scanKinds => {
  'gate_in': tr('Arrived'),
  'gate_out': tr('Left'),
  'bus_board': tr('Boarded bus'),
  'bus_alight': tr('Got off bus'),
};

String categoryLabel(String c) => c.isEmpty ? c : tr((c[0].toUpperCase() + c.substring(1)).replaceAll('_', ' '));
