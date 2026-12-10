import '../l10n/l10n.dart';

const _monthsUr = [
  'جنوری',
  'فروری',
  'مارچ',
  'اپریل',
  'مئی',
  'جون',
  'جولائی',
  'اگست',
  'ستمبر',
  'اکتوبر',
  'نومبر',
  'دسمبر',
];

const _weekdaysUr = ['پیر', 'منگل', 'بدھ', 'جمعرات', 'جمعہ', 'ہفتہ', 'اتوار'];

/// Full month name in the current language.
String _month(int m) => Lang.isUrdu ? _monthsUr[m - 1] : _months[m - 1];

/// Short month ("Jan"); Urdu has no short forms, so the full name.
String _mon(int m) => Lang.isUrdu ? _monthsUr[m - 1] : _months[m - 1].substring(0, 3);

String _weekday(int wd) => Lang.isUrdu ? _weekdaysUr[wd - 1] : _weekdays[wd - 1];

String _wd(int wd) => Lang.isUrdu ? _weekdaysUr[wd - 1] : _weekdays[wd - 1].substring(0, 3);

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
  return '${_month(d.month)} ${d.year}';
}

/// "2027-01-10" -> "10 Jan 2027"
String dateLabel(String isoDate) {
  final d = DateTime.parse(isoDate);
  return '${d.day} ${_mon(d.month)} ${d.year}';
}

String timeLabel(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  if (Lang.isUrdu) {
    // Urdu speakers say the part of the day: صبح (morning), دوپہر (afternoon), شام (evening), رات (night).
    final part = t.hour < 4 ? 'رات' : t.hour < 12 ? 'صبح' : t.hour < 16 ? 'دوپہر' : t.hour < 19 ? 'شام' : 'رات';
    return '$part $h:$m';
  }
  return '$h:$m ${t.hour < 12 ? 'AM' : 'PM'}';
}

/// "Today 7:52 AM", "Yesterday 3:10 PM", or "4 Jan, 9:00 AM".
String whenLabel(DateTime t, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final day = DateTime(t.year, t.month, t.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return '${tr('Today')} ${timeLabel(t)}';
  if (diff == 1) return '${tr('Yesterday')} ${timeLabel(t)}';
  return '${t.day} ${_mon(t.month)}${Lang.isUrdu ? '،' : ','} ${timeLabel(t)}';
}

String ordinal(int n) {
  if (Lang.isUrdu) {
    const words = ['پہلا', 'دوسرا', 'تیسرا', 'چوتھا', 'پانچواں', 'چھٹا', 'ساتواں', 'آٹھواں', 'نواں', 'دسواں'];
    return n >= 1 && n <= 10 ? words[n - 1] : '$nواں';
  }
  if (n % 100 >= 11 && n % 100 <= 13) return '${n}th';
  return switch (n % 10) {
    1 => '${n}st',
    2 => '${n}nd',
    3 => '${n}rd',
    _ => '${n}th',
  };
}

Map<String, String> get scanText => {
  'gate_in': tr('Arrived at school'),
  'gate_out': tr('Left school'),
  'bus_board': tr('Boarded the bus'),
  'bus_alight': tr('Got off the bus'),
  'library': tr('Visited the library'),
  'exam_entry': tr('Entered the exam hall'),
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
  return tr(s.isEmpty ? s : s[0].toUpperCase() + s.substring(1));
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
  return '${_wd(d.weekday)} ${d.day} ${_mon(d.month)}';
}

/// "Today", "Tomorrow", "Friday", "Mon 21 Dec", "Yesterday", "Thu 3 Dec".
String relativeDay(String isoDate, {DateTime? now}) {
  final diff = daysFromToday(isoDate, now: now);
  if (diff == 0) return tr('Today');
  if (diff == 1) return tr('Tomorrow');
  if (diff == -1) return tr('Yesterday');
  if (diff > 1 && diff < 7) {
    return _weekday(DateTime.parse(isoDate).weekday);
  }
  return shortDay(isoDate);
}

/// "Due today", "Due tomorrow", "Due Friday", "Was due yesterday".
String dueLabel(String isoDate, {DateTime? now}) {
  final diff = daysFromToday(isoDate, now: now);
  final r = relativeDay(isoDate, now: now);
  if (Lang.isUrdu) {
    return diff < 0 ? 'جمع ہونا تھا: $r' : 'جمع کریں: $r';
  }
  return diff < 0
      ? 'Was due ${diff == -1 ? 'yesterday' : r}'
      : 'Due ${diff <= 1 ? r.toLowerCase() : r}';
}

/// "22 Dec – 1 Jan", or "25 Dec" for one day.
String dateRange(String from, String to) {
  String short(String iso) {
    final d = DateTime.parse(iso);
    return '${d.day} ${_mon(d.month)}';
  }

  return from == to ? short(from) : '${short(from)} – ${short(to)}';
}

/// "Dec", "Jan" …
String monthShort(int month) => _mon(month);

/// "December 2026"
String monthYear(DateTime d) => '${_month(d.month)} ${d.year}';

/// 1 = Monday ... 7 = Sunday, in the app's language: "Monday" / "پیر".
String weekdayName(int wd) => _weekday(wd);

/// "Mon" / "پیر".
String weekdayShort(int wd) => _wd(wd);

/// A bell time, "13:10" -> "1:10". Timetables read in 12-hour time without AM/PM, as schools print them.
String clock(String hhmm) {
  final p = hhmm.split(':');
  final h = int.parse(p[0]) % 12;
  return '${h == 0 ? 12 : h}:${p[1]}';
}

/// "8:00 – 8:40", kept left-to-right inside Urdu text.
String clockSpan(String from, String to) => ltr('${clock(from)} – ${clock(to)}');

/// A break's name as the school wrote it, in Urdu when it is one of the usual words.
String breakName(String? label) => switch (label?.trim().toLowerCase()) {
  null || '' || 'break' => tr('Break'),
  'lunch' || 'lunch break' => tr('Lunch break'),
  'assembly' => tr('Assembly'),
  _ => label!,
};
