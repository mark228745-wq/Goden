import '../../core/supabase_client.dart';
import 'product.dart';

class ProductRepository {
  Future<List<Product>> getActive() async {
    final rows = await supabase
        .from('products')
        .select()
        .eq('status', 'active')
        .order('expiry_date');
    return (rows as List)
        .map((e) => Product.fromMap(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> add({
    required String name,
    required DateTime expiryDate,
    String? brand,
    String? barcode,
    DateTime? manufacturedDate,
    String category = 'other',
    String storageLocation = 'fridge',
    num quantity = 1,
    String unit = 'pcs',
  }) async {
    final userId = supabase.auth.currentUser!.id;
    await supabase.from('products').insert({
      'user_id': userId,
      'name': name.trim(),
      'brand': brand,
      'barcode': barcode,
      'expiry_date': _date(expiryDate),
      'manufactured_date': manufacturedDate == null
          ? null
          : _date(manufacturedDate),
      'category': category,
      'storage_location': storageLocation,
      'quantity': quantity,
      'unit': unit,
    });
  }

  Future<void> update(Product product) async {
    await supabase
        .from('products')
        .update({
          'name': product.name.trim(),
          'brand': product.brand,
          'barcode': product.barcode,
          'expiry_date': _date(product.expiryDate),
          'manufactured_date': product.manufacturedDate == null
              ? null
              : _date(product.manufacturedDate!),
          'category': product.category,
          'storage_location': product.storageLocation,
          'quantity': product.quantity,
          'unit': product.unit,
        })
        .eq('id', product.id);
  }

  Future<void> markUsed(Product product, {bool discarded = false}) async {
    final userId = supabase.auth.currentUser!.id;
    await supabase.from('product_history').insert({
      'user_id': userId,
      'product_id': product.id,
      'product_snapshot': {
        'name': product.name,
        'expiry_date': _date(product.expiryDate),
        'category': product.category,
        'quantity': product.quantity,
        'unit': product.unit,
      },
      'event_type': discarded ? 'discarded' : 'consumed',
    });
    await supabase
        .from('products')
        .update({'status': discarded ? 'discarded' : 'consumed'})
        .eq('id', product.id);
  }

  String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
