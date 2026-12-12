import 'package:flutter/material.dart';
import '../products/product_repository.dart';

class ProductForm extends StatefulWidget {
  const ProductForm({super.key});
  @override
  State<ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends State<ProductForm> {
  final name = TextEditingController();
  final quantity = TextEditingController(text: '1');
  final repo = ProductRepository();
  DateTime? made;
  DateTime? expiry;
  String category = 'other';
  String location = 'fridge';
  bool busy = false;
  String? error;

  Future<DateTime?> pick(DateTime? current) => showDatePicker(
    context: context,
    initialDate: current ?? DateTime.now(),
    firstDate: DateTime(2020),
    lastDate: DateTime.now().add(const Duration(days: 3650)),
  );

  Future<void> save() async {
    if (name.text.trim().isEmpty || expiry == null) {
      setState(() => error = 'Укажите название и дату «Годен до».');
      return;
    }
    if (made != null && made!.isAfter(expiry!)) {
      setState(() => error = 'Дата изготовления не может быть позже срока годности.');
      return;
    }
    setState(() { busy = true; error = null; });
    try {
      await repo.add(
        name: name.text,
        expiryDate: expiry!,
        manufacturedDate: made,
        category: category,
        storageLocation: location,
        quantity: num.tryParse(quantity.text) ?? 1,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String dateLabel(DateTime? d) => d == null ? 'Выбрать дату' :
    '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

  @override
  void dispose() { name.dispose(); quantity.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Новый продукт')),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      TextField(controller: name, decoration: const InputDecoration(labelText: 'Название продукта')),
      const SizedBox(height: 12),
      TextField(controller: quantity, keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(labelText: 'Количество')),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        value: category,
        decoration: const InputDecoration(labelText: 'Категория'),
        items: const [
          DropdownMenuItem(value: 'dairy', child: Text('Молочные продукты')),
          DropdownMenuItem(value: 'meat', child: Text('Мясо и птица')),
          DropdownMenuItem(value: 'fish', child: Text('Рыба')),
          DropdownMenuItem(value: 'vegetables', child: Text('Овощи и фрукты')),
          DropdownMenuItem(value: 'bakery', child: Text('Выпечка')),
          DropdownMenuItem(value: 'other', child: Text('Другое')),
        ],
        onChanged: (v) => setState(() => category = v ?? 'other'),
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        value: location,
        decoration: const InputDecoration(labelText: 'Место хранения'),
        items: const [
          DropdownMenuItem(value: 'fridge', child: Text('Холодильник')),
          DropdownMenuItem(value: 'freezer', child: Text('Морозилка')),
          DropdownMenuItem(value: 'pantry', child: Text('Шкаф')),
        ],
        onChanged: (v) => setState(() => location = v ?? 'fridge'),
      ),
      const SizedBox(height: 18),
      OutlinedButton.icon(
        onPressed: () async { final d = await pick(made); if (d != null) setState(() => made = d); },
        icon: const Icon(Icons.calendar_today_outlined),
        label: Text('Дата изготовления: ${dateLabel(made)}'),
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () async { final d = await pick(expiry); if (d != null) setState(() => expiry = d); },
        icon: const Icon(Icons.event_available_outlined),
        label: Text('Годен до: ${dateLabel(expiry)}'),
      ),
      if (error != null) Padding(padding: const EdgeInsets.only(top: 12),
        child: Text(error!, style: const TextStyle(color: Colors.red))),
      const SizedBox(height: 20),
      FilledButton(
        onPressed: busy ? null : save,
        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
        child: Text(busy ? 'Сохраняем…' : 'Сохранить продукт'),
      ),
    ]),
  );
}
