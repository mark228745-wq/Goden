import 'package:flutter/material.dart';
import '../../core/supabase_client.dart';
import '../products/product.dart';
import '../products/product_repository.dart';
import 'product_form.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final repo = ProductRepository();
  int tab = 0;
  late Future<List<Product>> products = repo.getActive();

  void reload() => setState(() => products = repo.getActive());

  @override
  Widget build(BuildContext context) {
    final titles = ['Моя кухня', 'Кухня', 'Рецепты', 'Профиль'];
    return Scaffold(
      appBar: AppBar(
        title: Row(children: [
          const Icon(Icons.eco_rounded, color: Color(0xFF238B62)),
          const SizedBox(width: 8),
          Text('Годен', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
        ]),
        actions: [
          IconButton(onPressed: reload, icon: const Icon(Icons.refresh_rounded)),
          IconButton(onPressed: () async { await supabase.auth.signOut(); }, icon: const Icon(Icons.logout_rounded)),
        ],
      ),
      body: tab == 3
        ? const Center(child: Text('Профиль и настройки появятся здесь'))
        : tab == 2
          ? const Center(child: Text('Подбор рецептов — следующий этап MVP'))
          : _productsBody(titles[tab]),
      floatingActionButton: tab < 2 ? FloatingActionButton.extended(
        onPressed: () async {
          final saved = await Navigator.of(context).push<bool>(
            MaterialPageRoute(builder: (_) => const ProductForm()),
          );
          if (saved == true) reload();
        },
        icon: const Icon(Icons.add),
        label: const Text('Добавить продукт'),
      ) : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (v) => setState(() => tab = v),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Дом'),
          NavigationDestination(icon: Icon(Icons.kitchen_outlined), selectedIcon: Icon(Icons.kitchen), label: 'Кухня'),
          NavigationDestination(icon: Icon(Icons.restaurant_menu), label: 'Рецепты'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Профиль'),
        ],
      ),
    );
  }

  Widget _productsBody(String title) {
    return FutureBuilder<List<Product>>(
      future: products,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return Center(child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Не удалось загрузить продукты.\n${snapshot.error}', textAlign: TextAlign.center),
        ));
        final items = snapshot.data ?? [];
        final urgent = items.where((p) => p.daysLeft <= 3).length;
        return RefreshIndicator(
          onRefresh: () async => reload(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 112),
            children: [
              Text(title, style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text('Следите за свежестью и ничего не забывайте',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.black54)),
              const SizedBox(height: 18),
              Row(children: [
                Expanded(child: _stat('В кухне', '${items.length}', Icons.inventory_2_outlined)),
                const SizedBox(width: 10),
                Expanded(child: _stat('Скоро истекает', '$urgent', Icons.schedule_rounded)),
              ]),
              const SizedBox(height: 22),
              Text('Ваши продукты', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              if (items.isEmpty)
                const Card(child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Column(children: [
                    Icon(Icons.eco_outlined, size: 42, color: Color(0xFF238B62)),
                    SizedBox(height: 10),
                    Text('Пока здесь пусто', style: TextStyle(fontWeight: FontWeight.w600)),
                    SizedBox(height: 4),
                    Text('Добавьте первый продукт и укажите дату «Годен до».'),
                  ]),
                ))
              else
                ...items.map(_productCard),
            ],
          ),
        );
      },
    );
  }

  Widget _stat(String label, String value, IconData icon) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: const Color(0xFF238B62)),
        const SizedBox(height: 8),
        Text(value, style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w700)),
        Text(label, style: const TextStyle(color: Colors.black54, fontSize: 12)),
      ]),
    ),
  );

  Widget _productCard(Product p) {
    final expired = p.daysLeft < 0;
    final urgent = p.daysLeft <= 3;
    final label = expired ? 'Просрочен на ${p.daysLeft.abs()} дн.' :
      p.daysLeft == 0 ? 'Годен до сегодня' : 'Осталось ${p.daysLeft} дн.';
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: CircleAvatar(
          backgroundColor: const Color(0xFFE8F3EC),
          child: const Icon(Icons.eco_rounded, color: Color(0xFF238B62)),
        ),
        title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text('${p.expiryDate.day.toString().padLeft(2, '0')}.${p.expiryDate.month.toString().padLeft(2, '0')}.${p.expiryDate.year} · $label',
          style: TextStyle(color: urgent ? const Color(0xFFB65A37) : Colors.black54)),
        trailing: PopupMenuButton<String>(
          onSelected: (v) async {
            await repo.markUsed(p, discarded: v == 'discarded');
            reload();
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'consumed', child: Text('Использовано')),
            PopupMenuItem(value: 'discarded', child: Text('Выброшено')),
          ],
        ),
      ),
    );
  }
}
