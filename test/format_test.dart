import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/core/format.dart';

void main() {
  final now = DateTime(2026, 10, 24, 15);
  test('formats relative days', () {
    expect(formatLastStudied(null, now), 'Never');
    expect(
      formatLastStudied(DateTime(2026, 10, 24, 10, 30), now),
      'Today, 10:30am',
    );
    expect(
      formatLastStudied(DateTime(2026, 10, 23, 0, 5), now),
      'Yesterday, 12:05am',
    );
    expect(
      formatLastStudied(DateTime(2026, 3, 12, 21, 0), now),
      '12 Mar, 9:00pm',
    );
  });
}
