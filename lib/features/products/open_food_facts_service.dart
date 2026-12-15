import 'dart:convert';

import 'package:http/http.dart' as http;

class FoodProduct {
  const FoodProduct({required this.name, this.brand});

  final String name;
  final String? brand;
}

String normalizeProductCode(String rawValue) {
  final payload = rawValue
      .trim()
      .replaceFirst(RegExp(r'^\][A-Za-z]\d'), '')
      .replaceFirst(RegExp(r'^\x1d+'), '');
  final gs1 = RegExp(r'^(?:\(01\)|01)(\d{14})').firstMatch(payload);
  return gs1?.group(1) ?? payload;
}

class OpenFoodFactsService {
  const OpenFoodFactsService();

  Future<FoodProduct?> lookup(String barcode) async {
    if (!RegExp(r'^\d{8,14}$').hasMatch(barcode)) return null;

    final uri = Uri.https(
      'world.openfoodfacts.org',
      '/api/v2/product/$barcode',
      {'fields': 'product_name,brands'},
    );
    final response = await http
        .get(uri, headers: {'User-Agent': 'Goden/1.0 (food inventory app)'})
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      throw Exception('Каталог продуктов временно недоступен.');
    }

    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    if (payload['status'] != 1) return null;
    final product = payload['product'] as Map<String, dynamic>? ?? {};
    final name = (product['product_name'] as String?)?.trim();
    if (name == null || name.isEmpty) return null;
    final brand = (product['brands'] as String?)?.split(',').first.trim();
    return FoodProduct(
      name: name,
      brand: brand?.isEmpty == true ? null : brand,
    );
  }
}
