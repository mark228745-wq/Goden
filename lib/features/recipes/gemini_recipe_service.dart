import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../products/product.dart';

List<Product> eligibleRecipeProducts(Iterable<Product> products) =>
    products.where((product) => product.daysLeft >= 0).toList();

class GeminiRecipeService {
  GeminiRecipeService();

  static const _model = 'gemini-3.5-flash-lite';
  static const _keyName = 'gemini_api_key';
  static const _storage = FlutterSecureStorage();

  Future<bool> hasApiKey() async =>
      (await _storage.read(key: _keyName))?.isNotEmpty ?? false;

  Future<void> saveApiKey(String key) async {
    final trimmed = key.trim();
    if (trimmed.isEmpty) {
      await _storage.delete(key: _keyName);
    } else {
      await _storage.write(key: _keyName, value: trimmed);
    }
  }

  Future<String> recommend(List<Product> products, String request) async {
    final key = await _storage.read(key: _keyName);
    if (key == null || key.isEmpty) {
      throw StateError('Добавьте свой Gemini API key в настройках рецептов.');
    }
    final usableProducts = eligibleRecipeProducts(products);
    if (usableProducts.isEmpty) {
      throw StateError(
        'Нет продуктов с неистёкшим сроком годности. Добавьте продукты или проверьте даты.',
      );
    }

    final inventory = usableProducts
        .map((product) {
          final expiry = product.daysLeft < 0
              ? 'просрочен на ${product.daysLeft.abs()} дн.'
              : product.daysLeft == 0
              ? 'годен до сегодня'
              : 'годен ещё ${product.daysLeft} дн.';
          return '- ${product.name} (${product.quantity} ${product.unit}, $expiry)';
        })
        .join('\n');

    final uri = Uri.https(
      'generativelanguage.googleapis.com',
      '/v1beta/models/$_model:generateContent',
    );
    late final http.Response response;
    try {
      response = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': key,
            },
            body: jsonEncode({
              'systemInstruction': {
                'parts': [
                  {
                    'text':
                        'Ты — кулинарный помощник приложения «Годен». '
                        'Предлагай безопасные, практичные рецепты по имеющимся продуктам. '
                        'Сначала используй продукты с ближайшим сроком годности. '
                        'Не советуй употреблять просроченные продукты. Отвечай по-русски, '
                        'указывай ингредиенты с количеством и пошаговое приготовление.',
                  },
                ],
              },
              'contents': [
                {
                  'role': 'user',
                  'parts': [
                    {
                      'text':
                          'Продукты:\n$inventory\n\nПожелания: '
                          '${request.trim().isEmpty ? 'предложи несколько вариантов' : request.trim()}',
                    },
                  ],
                },
              ],
              'generationConfig': {
                'temperature': 0.7,
                'maxOutputTokens': 2048,
              },
            }),
          )
          .timeout(const Duration(seconds: 60));
    } on http.ClientException {
      throw StateError(
        'Соединение с Gemini прервано. Проверьте интернет или VPN и попробуйте ещё раз.',
      );
    } on TimeoutException {
      throw StateError(
        'Gemini не ответил за минуту. Попробуйте отправить запрос ещё раз.',
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (response.statusCode == 400 || response.statusCode == 403) {
        throw StateError(
          'Gemini отклонил запрос. Проверьте API key и доступ к модели.',
        );
      }
      throw StateError('Gemini временно недоступен (${response.statusCode}).');
    }

    final payload = jsonDecode(response.body) as Map<String, dynamic>;
    final candidates = payload['candidates'] as List<dynamic>? ?? const [];
    if (candidates.isEmpty) {
      throw StateError('Gemini не вернул рецепт. Попробуйте изменить запрос.');
    }
    final content = candidates.first as Map<String, dynamic>;
    final parts = content['content']?['parts'] as List<dynamic>? ?? const [];
    final answer = parts
        .whereType<Map<String, dynamic>>()
        .map((part) => part['text'])
        .whereType<String>()
        .join('\n')
        .trim();
    if (answer.isEmpty) {
      throw StateError('Gemini вернул пустой ответ. Попробуйте ещё раз.');
    }
    return answer;
  }
}
