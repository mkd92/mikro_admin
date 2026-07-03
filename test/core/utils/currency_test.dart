import 'package:flutter_test/flutter_test.dart';
import 'package:mikro_admin/core/utils/currency.dart';

void main() {
  group('formatInr', () {
    test('formats small amounts with two decimals', () {
      expect(formatInr(15000), '₹15,000.00');
    });

    test('applies Indian digit grouping for lakhs', () {
      expect(formatInr(120000), '₹1,20,000.00');
    });

    test('applies Indian digit grouping for higher values', () {
      expect(formatInr(1234567.89), '₹12,34,567.89');
    });

    test('formats zero', () {
      expect(formatInr(0), '₹0.00');
    });
  });
}
