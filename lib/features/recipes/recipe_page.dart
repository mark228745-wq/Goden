import 'package:flutter/material.dart';

import '../products/product_repository.dart';
import 'gemini_recipe_service.dart';

class RecipePage extends StatefulWidget {
  const RecipePage({super.key});

  @override
  State<RecipePage> createState() => _RecipePageState();
}

class _RecipePageState extends State<RecipePage> {
  final _service = GeminiRecipeService();
  final _repo = ProductRepository();
  final _requestController = TextEditingController();
  bool _hasKey = false;
  bool _loading = false;
  String? _answer;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadKeyState();
  }

  Future<void> _loadKeyState() async {
    final hasKey = await _service.hasApiKey();
    if (mounted) setState(() => _hasKey = hasKey);
  }

  Future<void> _configureKey() async {
    final controller = TextEditingController();
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Gemini API key'),
        content: TextField(
          controller: controller,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Вставьте свой API key',
            helperText: 'Ключ хранится только на этом устройстве.',
          ),
        ),
        actions: [
          if (_hasKey)
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Удалить сохранённый ключ'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );

    if (save == null) return;
    try {
      await _service.saveApiKey(save ? controller.text : '');
      await _loadKeyState();
      if (!mounted) return;
      setState(() {
        _answer = null;
        _error = null;
      });
    } catch (e) {
      if (mounted)
        setState(() => _error = 'Не удалось сохранить Gemini API key: $e');
    }
  }

  Future<void> _generate() async {
    setState(() {
      _loading = true;
      _error = null;
      _answer = null;
    });
    try {
      final products = await _repo.getActive();
      final answer = await _service.recommend(
        products,
        _requestController.text,
      );
      if (mounted) setState(() => _answer = answer);
    } catch (e) {
      if (mounted)
        setState(() => _error = e.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _requestController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              'Рецепты',
              style: Theme.of(context).textTheme.headlineMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            tooltip: 'Настроить Gemini',
            onPressed: _configureKey,
            icon: Icon(_hasKey ? Icons.key : Icons.key_off_outlined),
          ),
        ],
      ),
      const SizedBox(height: 8),
      const Text(
        'Подберу блюда из продуктов на вашей кухне и учту сроки годности.',
      ),
      const SizedBox(height: 18),
      if (!_hasKey)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Для работы нужен ваш Gemini API key',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 10),
                FilledButton.tonal(
                  onPressed: _configureKey,
                  child: const Text('Добавить ключ'),
                ),
              ],
            ),
          ),
        ),
      TextField(
        controller: _requestController,
        minLines: 2,
        maxLines: 4,
        decoration: const InputDecoration(
          labelText: 'Пожелания к рецепту',
          hintText: 'Например: быстро, без молочных продуктов',
        ),
      ),
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed: _loading ? null : _generate,
        icon: _loading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.auto_awesome),
        label: Text(_loading ? 'Подбираю рецепт…' : 'Подобрать рецепт'),
      ),
      if (_error != null) ...[
        const SizedBox(height: 16),
        Text(
          _error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ],
      if (_answer != null) ...[
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: SelectableText(_answer!),
          ),
        ),
      ],
    ],
  );
}
