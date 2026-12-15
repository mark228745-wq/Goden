import 'package:flutter_test/flutter_test.dart';
import 'package:goden/features/products/open_food_facts_service.dart';

void main() {
  test('extracts GTIN from Russian GS1 Data Matrix with FNC1 separator', () {
    expect(
      normalizeProductCode(']d20104601234567890\u001d21SERIAL'),
      '04601234567890',
    );
  });

  test('extracts GTIN from parenthesized GS1 application identifier', () {
    expect(
      normalizeProductCode('(01)04601234567890(21)SERIAL'),
      '04601234567890',
    );
  });

  test(
    'reads production and expiry dates from GS1 application identifiers',
    () {
      final parsed = parseProductCode(']d201046012345678901124010117250630');

      expect(parsed.code, '04601234567890');
      expect(parsed.manufacturedDate, DateTime(2024, 1, 1));
      expect(parsed.expiryDate, DateTime(2025, 6, 30));
    },
  );

  test('reads parenthesized dates and GS1 end-of-month expiry', () {
    final parsed = parseProductCode('(01)04601234567890(17)261200');

    expect(parsed.expiryDate, DateTime(2026, 12, 31));
  });

  test('preserves ordinary barcodes and QR payloads', () {
    expect(normalizeProductCode('4601234567890'), '4601234567890');
    expect(
      normalizeProductCode('https://example.test/product'),
      'https://example.test/product',
    );
  });
}
