import 'dart:convert';

import 'package:http/http.dart' as http;

class FoodProduct {
  const FoodProduct({required this.name, this.brand});

  final String name;
  final String? brand;
}

class ParsedProductCode {
  const ParsedProductCode({
    required this.code,
    this.manufacturedDate,
    this.expiryDate,
  });

  final String code;
  final DateTime? manufacturedDate;
  final DateTime? expiryDate;
}

ParsedProductCode parseProductCode(String rawValue) {
  final payload = rawValue
      .trim()
      .replaceFirst(RegExp(r'^\][A-Za-z]\d'), '')
      .replaceFirst(RegExp(r'^\x1d+'), '');
  final gtin = RegExp(r'^(?:\(01\)|01)(\d{14})').firstMatch(payload);
  final code = gtin?.group(1) ?? payload;
  final compactDates = <String, String>{};
  if (gtin != null) {
    var cursor = 16;
    while (cursor + 8 <= payload.length) {
      final ai = payload.substring(cursor, cursor + 2);
      if (ai != '11' && ai != '17') break;
      final digits = payload.substring(cursor + 2, cursor + 8);
      if (!RegExp(r'^\d{6}$').hasMatch(digits)) break;
      compactDates[ai] = digits;
      cursor += 8;
    }
  }

  DateTime? dateFor(String ai) {
    final escapedAi = RegExp.escape(ai);
    final parenthesized = RegExp(
      '\\($escapedAi\\)(\\d{6})',
    ).firstMatch(payload);
    final gs1Segments = payload.split('\u001d');
    RegExpMatch? segment;
    for (final value in gs1Segments) {
      segment = RegExp('^$escapedAi(\\d{6})').firstMatch(value);
      if (segment != null) break;
    }
    final digits =
        parenthesized?.group(1) ?? segment?.group(1) ?? compactDates[ai];
    if (digits == null) return null;

    final year = 2000 + int.parse(digits.substring(0, 2));
    final month = int.parse(digits.substring(2, 4));
    final day = int.parse(digits.substring(4, 6));
    if (month < 1 || month > 12 || day > 31) return null;
    final date = day == 0
        ? DateTime(year, month + 1, 0)
        : DateTime(year, month, day);
    if (day != 0 &&
        (date.year != year || date.month != month || date.day != day)) {
      return null;
    }
    return date;
  }

  return ParsedProductCode(
    code: code,
    manufacturedDate: dateFor('11'),
    expiryDate: dateFor('17'),
  );
}

String normalizeProductCode(String rawValue) {
  return parseProductCode(rawValue).code;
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
