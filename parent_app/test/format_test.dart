import 'package:flutter_test/flutter_test.dart';
import 'package:parent_app/util/format.dart';

void main() {
  test('money formats paisa as rupees with thousands separators', () {
    expect(money(0), 'Rs 0');
    expect(money(150000), 'Rs 1,500');
    expect(money(1850000), 'Rs 18,500');
    expect(money(123456789), 'Rs 1,234,567.89');
    expect(money(-150000), '−Rs 1,500');
  });

  test('parseRupees', () {
    expect(parseRupees('1,500'), 150000);
    expect(parseRupees(' 250 '), 25000);
    expect(parseRupees('99.5'), 9950);
    expect(parseRupees(''), isNull);
    expect(parseRupees('abc'), isNull);
    expect(parseRupees('-5'), isNull);
  });

  test('ordinal', () {
    expect([1, 2, 3, 4, 11, 12, 13, 21, 22].map(ordinal).toList(), [
      '1st',
      '2nd',
      '3rd',
      '4th',
      '11th',
      '12th',
      '13th',
      '21st',
      '22nd',
    ]);
  });

  test('dates', () {
    expect(monthLabel('2027-01-01'), 'January 2027');
    expect(dateLabel('2027-01-10'), '10 Jan 2027');
    final now = DateTime(2027, 1, 5, 12);
    expect(whenLabel(DateTime(2027, 1, 5, 7, 52), now: now), 'Today 7:52 AM');
    expect(
      whenLabel(DateTime(2027, 1, 4, 15, 10), now: now),
      'Yesterday 3:10 PM',
    );
    expect(whenLabel(DateTime(2027, 1, 1, 9, 0), now: now), '1 Jan, 9:00 AM');
  });
}
