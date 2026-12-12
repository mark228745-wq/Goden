import 'package:flutter_test/flutter_test.dart';
import 'package:goden/features/products/product.dart';

void main() {
  test('product parses expiry date and computes days left', () {
    final product = Product.fromMap({
      'id': 'test-id',
      'name': 'Молоко',
      'expiry_date': '2030-01-01',
      'status': 'active',
    });
    expect(product.name, 'Молоко');
    expect(product.daysLeft, greaterThan(0));
  });
}
