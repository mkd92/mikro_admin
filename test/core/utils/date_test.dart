import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/core/utils/date.dart';

void main() {
  group('formatDdMmYyyy', () {
    test('formats date as dd-MM-yyyy', () {
      expect(formatDdMmYyyy(DateTime(2026, 7, 3)), '03-07-2026');
    });
  });

  group('isWorkingDay', () {
    test('Sunday is not a working day', () {
      expect(isWorkingDay(DateTime(2026, 6, 28)), false); // Sunday
    });

    test('Saturday counts as a working day', () {
      expect(isWorkingDay(DateTime(2026, 6, 27)), true); // Saturday
    });

    test('weekday counts as a working day', () {
      expect(isWorkingDay(DateTime(2026, 7, 3)), true); // Friday
    });
  });

  group('workingDaysBetween', () {
    test('3 working days between Tue 2026-06-30 and Fri 2026-07-03', () {
      // Received Tue, "today" Fri -> Wed, Thu, Fri = 3 working days old
      expect(
        workingDaysBetween(DateTime(2026, 6, 30), DateTime(2026, 7, 3)),
        3,
      );
    });

    test('6 working days between Fri 2026-06-26 and Fri 2026-07-03, Sunday excluded', () {
      // Sat(1) Sun(skip) Mon(2) Tue(3) Wed(4) Thu(5) Fri(6)
      expect(
        workingDaysBetween(DateTime(2026, 6, 26), DateTime(2026, 7, 3)),
        6,
      );
    });

    test('same day is 0 working days apart', () {
      expect(
        workingDaysBetween(DateTime(2026, 7, 3), DateTime(2026, 7, 3)),
        0,
      );
    });
  });
}
