import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../products/product.dart';

List<Product> eligibleRecipeProducts(Iterable<Product> products) =>
    products.where((product) => product.daysLeft >= 0).toList();

String? selectGeminiFlashModel(Map<String, dynamic> payload) {
  final models = payload['models'];
  if (models is! List) return null;

  final candidates = models.whereType<Map<String, dynamic>>().where((model) {
    final methods = model['supportedGenerationMethods'];
    final id =
        (model['baseModelId'] as String?) ??
        (model['name'] as String?)?.replaceFirst('models/', '');
    return methods is List &&
        methods.contains('generateContent') &&
        id != null &&
        RegExp(r'^gemini-\d+(?:\.\d+)?-flash(?:-|$)').hasMatch(id);
  }).toList();

  candidates.sort((a, b) {
    final aId = (a['baseModelId'] as String?) ?? a['name'] as String;
    final bId = (b['baseModelId'] as String?) ?? b['name'] as String;
    final aVersion = RegExp(r'^gemini-(\d+)(?:\.(\d+))?')
        .firstMatch(aId.replaceFirst('models/', ''));
    final bVersion = RegExp(r'^gemini-(\d+)(?:\.(\d+))?')
        .firstMatch(bId.replaceFirst('models/', ''));
    final major = (int.tryParse(bVersion?.group(1) ?? '') ?? 0).compareTo(
      int.tryParse(aVersion?.group(1) ?? '') ?? 0,
    );
    if (major != 0) return major;
    final minor = (int.tryParse(bVersion?.group(2) ?? '') ?? 0).compareTo(
      int.tryParse(aVersion?.group(2) ?? '') ?? 0,
    );
    if (minor != 0) return minor;
    final aPreview = aId.contains('preview') || aId.contains('experimental');
    final bPreview = bId.contains('preview') || bId.contains('experimental');
    return aPreview == bPreview ? aId.compareTo(bId) : (aPreview ? 1 : -1);
  });

  if (candidates.isEmpty) return null;
  final selected = candidates.first;
  return (selected['baseModelId'] as String?) ??
      (selected['name'] as String?)?.replaceFirst('models/', '');
}

class GeminiRecipeService {
  GeminiRecipeService();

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

    final modelsUri = Uri.https(
      'generativelanguage.googleapis.com',
      '/v1beta/models',
      {'pageSize': '1000'},
    );
    final modelsResponse = await http
        .get(modelsUri, headers: {'x-goog-api-key': key})
        .timeout(const Duration(seconds: 15));
    if (modelsResponse.statusCode < 200 || modelsResponse.statusCode >= 300) {
      if (modelsResponse.statusCode == 400 ||
          modelsResponse.statusCode == 403) {
        throw StateError(
          'Gemini отклонил API key. Проверьте ключ и доступ к Gemini API.',
        );
      }
      throw StateError(
        'Не удалось получить список моделей Gemini (${modelsResponse.statusCode}).',
      );
    }

    final model = selectGeminiFlashModel(
      jsonDecode(modelsResponse.body) as Map<String, dynamic>,
    );
    if (model == null) {
      throw StateError(
        'Для этого Gemini API key не найдена доступная Flash-модель с generateContent.',
      );
    }

    final uri = Uri.https(
      'generativelanguage.googleapis.com',
      '/v1beta/models/$model:generateContent',
    );
    final response = await http
        .post(
          uri,
          headers: {'Content-Type': 'application/json', 'x-goog-api-key': key},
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
            'generationConfig': {'temperature': 0.7, 'maxOutputTokens': 2048},
          }),
        )
        .timeout(const Duration(seconds: 45));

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
