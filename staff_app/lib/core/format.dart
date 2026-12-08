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
  return '$h:${l.minute.toString().padLeft(2, '0')} ${l.hour < 12 ? 'AM' : 'PM'}';
}

const scanKinds = {
  'gate_in': 'Arrived',
  'gate_out': 'Left',
  'bus_board': 'Boarded bus',
  'bus_alight': 'Got off bus',
};

String categoryLabel(String c) => c.isEmpty ? c : (c[0].toUpperCase() + c.substring(1)).replaceAll('_', ' ');
