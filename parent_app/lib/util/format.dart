const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// Formats minor units (paisa) as "Rs 1,500".
String money(int minor) {
  final negative = minor < 0;
  final abs = minor.abs();
  final rupees = abs ~/ 100;
  final paisa = abs % 100;
  final digits = rupees.toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write(',');
    buf.write(digits[i]);
  }
  final cents = paisa == 0 ? '' : '.${paisa.toString().padLeft(2, '0')}';
  return '${negative ? '−' : ''}Rs $buf$cents';
}

/// "2027-01-01" -> "January 2027"
String monthLabel(String isoDate) {
  final d = DateTime.parse(isoDate);
  return '${_months[d.month - 1]} ${d.year}';
}

/// "2027-01-10" -> "10 Jan 2027"
String dateLabel(String isoDate) {
  final d = DateTime.parse(isoDate);
  return '${d.day} ${_months[d.month - 1].substring(0, 3)} ${d.year}';
}

String timeLabel(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  return '$h:$m ${t.hour < 12 ? 'AM' : 'PM'}';
}

/// "Today 7:52 AM", "Yesterday 3:10 PM", or "4 Jan, 9:00 AM".
String whenLabel(DateTime t, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final day = DateTime(t.year, t.month, t.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Today ${timeLabel(t)}';
  if (diff == 1) return 'Yesterday ${timeLabel(t)}';
  return '${t.day} ${_months[t.month - 1].substring(0, 3)}, ${timeLabel(t)}';
}

String ordinal(int n) {
  if (n % 100 >= 11 && n % 100 <= 13) return '${n}th';
  return switch (n % 10) {
    1 => '${n}st',
    2 => '${n}nd',
    3 => '${n}rd',
    _ => '${n}th',
  };
}

const scanText = {
  'gate_in': 'Arrived at school',
  'gate_out': 'Left school',
  'bus_board': 'Boarded the bus',
  'bus_alight': 'Got off the bus',
  'library': 'Visited the library',
  'exam_entry': 'Entered the exam hall',
};

/// Parses a rupee amount typed by a parent ("1,500" or "1500.50") to minor units.
int? parseRupees(String text) {
  final cleaned = text.replaceAll(',', '').trim();
  if (cleaned.isEmpty) return null;
  final v = double.tryParse(cleaned);
  if (v == null || v < 0) return null;
  return (v * 100).round();
}

String categoryLabel(String c) {
  final s = c.replaceAll('_', ' ');
  return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// "2026-12-08"
String isoDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Whole days from today to [isoDate] (negative = in the past).
int daysFromToday(String isoDate, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final today = DateTime.utc(n.year, n.month, n.day);
  final d = DateTime.parse('${isoDate.substring(0, 10)}T00:00:00Z');
  return d.difference(today).inDays;
}

/// "Fri 11 Dec"
String shortDay(String isoDate) {
  final d = DateTime.parse(isoDate);
  return '${_weekdays[d.weekday - 1].substring(0, 3)} ${d.day} ${_months[d.month - 1].substring(0, 3)}';
}

/// "Today", "Tomorrow", "Friday", "Mon 21 Dec", "Yesterday", "Thu 3 Dec".
String relativeDay(String isoDate, {DateTime? now}) {
  final diff = daysFromToday(isoDate, now: now);
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Tomorrow';
  if (diff == -1) return 'Yesterday';
  if (diff > 1 && diff < 7) {
    return _weekdays[DateTime.parse(isoDate).weekday - 1];
  }
  return shortDay(isoDate);
}

/// "Due today", "Due tomorrow", "Due Friday", "Was due yesterday".
String dueLabel(String isoDate, {DateTime? now}) {
  final diff = daysFromToday(isoDate, now: now);
  final r = relativeDay(isoDate, now: now);
  return diff < 0
      ? 'Was due ${diff == -1 ? 'yesterday' : r}'
      : 'Due ${diff <= 1 ? r.toLowerCase() : r}';
}

/// "22 Dec – 1 Jan", or "25 Dec" for one day.
String dateRange(String from, String to) {
  String short(String iso) {
    final d = DateTime.parse(iso);
    return '${d.day} ${_months[d.month - 1].substring(0, 3)}';
  }

  return from == to ? short(from) : '${short(from)} – ${short(to)}';
}

/// "Dec", "Jan" …
String monthShort(int month) => _months[month - 1].substring(0, 3);

/// "December 2026"
String monthYear(DateTime d) => '${_months[d.month - 1]} ${d.year}';
