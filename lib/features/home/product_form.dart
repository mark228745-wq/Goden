import 'package:flutter/material.dart';

import '../products/barcode_scanner_page.dart';
import '../products/open_food_facts_service.dart';
import '../products/product.dart';
import '../products/product_repository.dart';

DateTime? parseExpiryDate(String value) {
  final match = RegExp(
    r'^(\d{1,2})[./](\d{1,2})[./](\d{4})$',
  ).firstMatch(value.trim());
  if (match == null) return null;

  final day = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final year = int.parse(match.group(3)!);
  final date = DateTime(year, month, day);
  if (date.year != year || date.month != month || date.day != day) return null;
  return date;
}

class ProductForm extends StatefulWidget {
  const ProductForm({super.key, this.product});

  final Product? product;

  @override
  State<ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends State<ProductForm> {
  final name = TextEditingController();
  final quantity = TextEditingController(text: '1');
  final expiryInput = TextEditingController();
  final repo = ProductRepository();
  final foodFacts = const OpenFoodFactsService();
  DateTime? made;
  DateTime? expiry;
  String category = 'other';
  String location = 'fridge';
  String? brand;
  String? barcode;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    final product = widget.product;
    if (product != null) {
      name.text = product.name;
      quantity.text = product.quantity.toString();
      made = product.manufacturedDate;
      expiry = product.expiryDate;
      expiryInput.text = dateLabel(product.expiryDate);
      category = product.category;
      location = product.storageLocation;
      brand = product.brand;
      barcode = product.barcode;
    }
  }

  Future<DateTime?> pick(DateTime? current) => showDatePicker(
    context: context,
    initialDate: current ?? DateTime.now(),
    firstDate: DateTime(2020),
    lastDate: DateTime.now().add(const Duration(days: 3650)),
  );

  Future<void> scan() async {
    final scannedBarcode = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const BarcodeScannerPage()),
    );
    if (scannedBarcode == null || !mounted) return;
    final parsedCode = parseProductCode(scannedBarcode);
    final productCode = parsedCode.code;
    setState(() {
      busy = true;
      error = null;
      barcode = productCode;
      made = parsedCode.manufacturedDate ?? made;
      expiry = parsedCode.expiryDate ?? expiry;
      if (parsedCode.expiryDate != null) {
        expiryInput.text = dateLabel(parsedCode.expiryDate);
      }
    });
    try {
      final product = await foodFacts.lookup(productCode);
      if (!mounted) return;
      if (product == null) {
        setState(
          () => error =
              'Код считан. Название можно ввести вручную; срок годности '
              'заполнится автоматически, только если он есть в коде.',
        );
      } else {
        setState(() {
          name.text = product.name;
          brand = product.brand;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    final parsedExpiry = parseExpiryDate(expiryInput.text);
    if (name.text.trim().isEmpty || parsedExpiry == null) {
      setState(() => error = 'Укажите название и дату «Годен до».');
      return;
    }
    expiry = parsedExpiry;
    final parsedQuantity = num.tryParse(quantity.text.trim());
    if (parsedQuantity == null || parsedQuantity <= 0) {
      setState(() => error = 'Количество должно быть больше нуля.');
      return;
    }
    if (made != null && made!.isAfter(expiry!)) {
      setState(
        () => error = 'Дата изготовления не может быть позже срока годности.',
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final existing = widget.product;
      if (existing == null) {
        await repo.add(
          name: name.text,
          brand: brand,
          barcode: barcode,
          expiryDate: expiry!,
          manufacturedDate: made,
          category: category,
          storageLocation: location,
          quantity: parsedQuantity,
        );
      } else {
        await repo.update(
          Product(
            id: existing.id,
            name: name.text.trim(),
            brand: brand,
            barcode: barcode,
            expiryDate: expiry!,
            manufacturedDate: made,
            category: category,
            storageLocation: location,
            quantity: parsedQuantity,
            unit: existing.unit,
            status: existing.status,
          ),
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String dateLabel(DateTime? d) => d == null
      ? 'Выбрать дату'
      : '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

  @override
  void dispose() {
    name.dispose();
    quantity.dispose();
    expiryInput.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.product == null ? 'Новый продукт' : 'Редактировать продукт',
      ),
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        TextField(
          controller: name,
          decoration: const InputDecoration(labelText: 'Название продукта'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: busy ? null : scan,
          icon: const Icon(Icons.qr_code_scanner),
          label: const Text('Сканировать штрихкод'),
        ),
        Text(
          'Название и срок заполнятся по каталогу/коду, если эти данные доступны. '
          'Проверьте срок на упаковке и укажите его вручную, если он не распознан.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: quantity,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Количество'),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: category,
          decoration: const InputDecoration(labelText: 'Категория'),
          items: const [
            DropdownMenuItem(value: 'dairy', child: Text('Молочные продукты')),
            DropdownMenuItem(value: 'meat', child: Text('Мясо и птица')),
            DropdownMenuItem(value: 'fish', child: Text('Рыба')),
            DropdownMenuItem(
              value: 'vegetables',
              child: Text('Овощи и фрукты'),
            ),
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
          onPressed: () async {
            final d = await pick(made);
            if (d != null) setState(() => made = d);
          },
          icon: const Icon(Icons.calendar_today_outlined),
          label: Text('Дата изготовления: ${dateLabel(made)}'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: expiryInput,
          keyboardType: TextInputType.datetime,
          onChanged: (value) => setState(() {
            expiry = parseExpiryDate(value);
            error = null;
          }),
          decoration: InputDecoration(
            labelText: 'Годен до',
            hintText: 'ДД.ММ.ГГГГ',
            helperText: 'Например, 25.12.2026',
            prefixIcon: const Icon(Icons.event_available_outlined),
            suffixIcon: IconButton(
              tooltip: 'Выбрать дату в календаре',
              onPressed: busy
                  ? null
                  : () async {
                      final d = await pick(expiry);
                      if (d != null) {
                        setState(() {
                          expiry = d;
                          expiryInput.text = dateLabel(d);
                        });
                      }
                    },
              icon: const Icon(Icons.calendar_today_outlined),
            ),
          ),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: busy ? null : save,
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16),
          ),
          child: Text(
            busy
                ? 'Обрабатываем…'
                : widget.product == null
                ? 'Сохранить продукт'
                : 'Сохранить изменения',
          ),
        ),
      ],
    ),
  );
}
