class Product {
  const Product({
    required this.id,
    required this.name,
    required this.expiryDate,
    required this.status,
    this.brand,
    this.barcode,
    this.category = 'other',
    this.quantity = 1,
    this.unit = 'pcs',
    this.storageLocation = 'fridge',
    this.manufacturedDate,
  });

  final String id;
  final String name;
  final String? brand;
  final String? barcode;
  final String category;
  final num quantity;
  final String unit;
  final String storageLocation;
  final DateTime? manufacturedDate;
  final DateTime expiryDate;
  final String status;

  factory Product.fromMap(Map<String, dynamic> map) => Product(
    id: map['id'] as String,
    name: map['name'] as String,
    brand: map['brand'] as String?,
    barcode: map['barcode'] as String?,
    category: map['category'] as String? ?? 'other',
    quantity: map['quantity'] as num? ?? 1,
    unit: map['unit'] as String? ?? 'pcs',
    storageLocation: map['storage_location'] as String? ?? 'fridge',
    manufacturedDate: map['manufactured_date'] == null
        ? null
        : DateTime.parse(map['manufactured_date'] as String),
    expiryDate: DateTime.parse(map['expiry_date'] as String),
    status: map['status'] as String? ?? 'active',
  );

  int get daysLeft {
    final today = DateTime.now();
    final a = DateTime(today.year, today.month, today.day);
    final b = DateTime(expiryDate.year, expiryDate.month, expiryDate.day);
    return b.difference(a).inDays;
  }
}
