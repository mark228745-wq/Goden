import 'package:flutter_test/flutter_test.dart';
import 'package:goden/features/products/product.dart';
import 'package:goden/features/recipes/gemini_recipe_service.dart';

void main() {
  test('recipe ingredients exclude expired products but retain today', () {
    final today = DateTime.now();

    Product product(String name, int daysFromToday) => Product(
      id: name,
      name: name,
      expiryDate: DateTime(today.year, today.month, today.day + daysFromToday),
      status: 'active',
    );

    final eligible = eligibleRecipeProducts([
      product('expired', -1),
      product('today', 0),
      product('future', 2),
    ]);

    expect(eligible.map((item) => item.name), ['today', 'future']);
  });
}
