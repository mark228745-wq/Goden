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
    expect(normalizeProductCode('(01)04601234567890(21)SERIAL'), '04601234567890');
  });

  test('preserves ordinary barcodes and QR payloads', () {
    expect(normalizeProductCode('4601234567890'), '4601234567890');
    expect(
      normalizeProductCode('https://example.test/product'),
      'https://example.test/product',
    );
  });
}
