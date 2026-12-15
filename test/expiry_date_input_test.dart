import 'package:flutter_test/flutter_test.dart';
import 'package:goden/features/home/product_form.dart';

void main() {
  test('parses typed expiry dates with dots or slashes', () {
    expect(parseExpiryDate('25.12.2026'), DateTime(2026, 12, 25));
    expect(parseExpiryDate('5/2/2027'), DateTime(2027, 2, 5));
  });

  test('rejects invalid dates and unsupported formats', () {
    expect(parseExpiryDate('31.02.2026'), isNull);
    expect(parseExpiryDate('25-12-2026'), isNull);
    expect(parseExpiryDate(''), isNull);
  });
}
