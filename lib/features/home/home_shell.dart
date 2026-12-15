import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_theme_controller.dart';
import '../../core/push_notification_service.dart';
import '../../core/supabase_client.dart';
import '../family/family_page.dart';
import '../family/family_repository.dart';
import '../notifications/reminder_settings_repository.dart';
import '../products/product.dart';
import '../products/product_repository.dart';
import '../recipes/recipe_page.dart';
import 'product_form.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  static const _guideDismissedKey = 'first_run_guide_dismissed_v1';
  final repo = ProductRepository();
  int tab = 0;
  String? pushRegistrationError;
  bool? pushEnabled;
  int? pushReminderHour;
  bool pushSettingsBusy = false;
  late Future<List<Product>> products = _bootstrap();
  late final RealtimeChannel _productChannel;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_maybeShowFirstRunGuide());
    });
    _productChannel = supabase
        .channel('products-${supabase.auth.currentUser?.id ?? 'anonymous'}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'products',
          callback: (_) => reload(),
        )
        .subscribe();
    unawaited(_loadPushSettings());
  }

  Future<void> _maybeShowFirstRunGuide() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      if (!mounted || preferences.getBool(_guideDismissedKey) == true) return;

      const steps = <({IconData icon, String title, String text})>[
        (
          icon: Icons.qr_code_scanner,
          title: 'Добавляйте продукты',
          text:
              'Нажмите «Добавить продукт», чтобы заполнить сведения вручную '
              'или отсканировать штрихкод, QR-код или Data Matrix.',
        ),
        (
          icon: Icons.event_available_outlined,
          title: 'Следите за сроками',
          text:
              'Срок годности заполнится автоматически, только если он есть '
              'в данных кода. Иначе сверьте его с упаковкой и укажите сами.',
        ),
        (
          icon: Icons.family_restroom,
          title: 'Поделитесь продуктами',
          text:
              'В профиле откройте «Семейный аккаунт»: создайте семью или '
              'введите код приглашения. Участники увидят общий список.',
        ),
        (
          icon: Icons.notifications_outlined,
          title: 'Настройте помощников',
          text:
              'В профиле включаются push-напоминания и выбирается час их '
              'отправки. В разделе «Рецепты» можно добавить свой Gemini API key.',
        ),
      ];
      var step = 0;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) {
            final current = steps[step];
            Future<void> finishGuide() async {
              try {
                final saved = await preferences.setBool(
                  _guideDismissedKey,
                  true,
                );
                if (!saved) throw StateError('Не удалось сохранить настройку.');
                if (context.mounted) Navigator.pop(context);
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Не удалось сохранить обучение: $e'),
                    ),
                  );
                }
              }
            }

            return AlertDialog(
              icon: Icon(current.icon, size: 38),
              title: Text(current.title),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(current.text),
                  const SizedBox(height: 16),
                  Text(
                    'Шаг ${step + 1} из ${steps.length}',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: finishGuide,
                      child: const Text('Больше не показывать'),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Позже'),
                ),
                if (step > 0)
                  TextButton(
                    onPressed: () => setDialogState(() => step--),
                    child: const Text('Назад'),
                  ),
                FilledButton(
                  onPressed: step == steps.length - 1
                      ? finishGuide
                      : () => setDialogState(() => step++),
                  child: Text(step == steps.length - 1 ? 'Готово' : 'Далее'),
                ),
              ],
            );
          },
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось открыть обучение: $e')),
        );
      }
    }
  }

  Future<void> _loadPushSettings() async {
    try {
      final settings = await ReminderSettingsRepository().getPreferences();
      if (mounted) {
        setState(() {
          pushEnabled = settings.pushEnabled;
          pushReminderHour = settings.reminderHour;
        });
      }
      if (settings.pushEnabled) {
        await PushNotificationService.instance.registerCurrentDevice();
      }
    } catch (e) {
      if (mounted) setState(() => pushRegistrationError = e.toString());
    }
  }

  Future<List<Product>> _bootstrap() async {
    await FamilyRepository().getOrCreateMyFamily();
    return repo.getActive();
  }

  @override
  void dispose() {
    supabase.removeChannel(_productChannel);
    super.dispose();
  }

  Future<void> reload() async {
    if (!mounted) return;
    final next = repo.getActive();
    setState(() => products = next);
    try {
      await next;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось обновить продукты: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final titles = ['Обзор кухни', 'Все продукты', 'Рецепты', 'Профиль'];
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Icon(
              Icons.eco_rounded,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Text(
              'Годен',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: reload,
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            onPressed: _signOut,
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: tab == 3
          ? _profileBody()
          : tab == 2
          ? const RecipePage()
          : _productsBody(titles[tab], overview: tab == 0),
      floatingActionButton: tab < 2
          ? FloatingActionButton.extended(
              onPressed: () async {
                final saved = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(builder: (_) => const ProductForm()),
                );
                if (saved == true) reload();
              },
              icon: const Icon(Icons.add),
              label: const Text('Добавить продукт'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (v) => setState(() => tab = v),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Дом',
          ),
          NavigationDestination(
            icon: Icon(Icons.kitchen_outlined),
            selectedIcon: Icon(Icons.kitchen),
            label: 'Кухня',
          ),
          NavigationDestination(
            icon: Icon(Icons.restaurant_menu),
            label: 'Рецепты',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Профиль',
          ),
        ],
      ),
    );
  }

  Widget _productsBody(String title, {required bool overview}) {
    return FutureBuilder<List<Product>>(
      future: products,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting)
          return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError)
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Не удалось загрузить продукты.\n${snapshot.error}',
                textAlign: TextAlign.center,
              ),
            ),
          );
        final items = snapshot.data ?? [];
        final urgent = items
            .where((p) => p.daysLeft >= 0 && p.daysLeft <= 3)
            .toList();
        final visibleItems = overview ? urgent : items;
        final emptyMessage = overview
            ? items.isEmpty
                  ? 'Добавьте первый продукт и укажите дату «Годен до».'
                  : 'В ближайшие 3 дня продукты не истекают.'
            : 'Добавьте первый продукт и укажите дату «Годен до».';
        return RefreshIndicator(
          onRefresh: () async => reload(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 112),
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (overview) ...[
                const SizedBox(height: 6),
                Text(
                  'Следите за свежестью и ничего не забывайте',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: _stat(
                        'В кухне',
                        '${items.length}',
                        Icons.inventory_2_outlined,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _stat(
                        'Скоро истекает',
                        '${urgent.length}',
                        Icons.schedule_rounded,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
              ],
              Text(
                overview ? 'Скоро истекает' : 'Все продукты',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              if (visibleItems.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(emptyMessage, textAlign: TextAlign.center),
                  ),
                )
              else
                ...visibleItems.map(_productCard),
            ],
          ),
        );
      },
    );
  }

  Widget _stat(String label, String value, IconData icon) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w700),
          ),
          Text(
            label,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 12,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _productCard(Product p) {
    final expired = p.daysLeft < 0;
    final urgent = p.daysLeft <= 3;
    final label = expired
        ? 'Просрочен на ${p.daysLeft.abs()} дн.'
        : p.daysLeft == 0
        ? 'Годен до сегодня'
        : 'Осталось ${p.daysLeft} дн.';
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        onTap: () async {
          final saved = await Navigator.of(context).push<bool>(
            MaterialPageRoute(builder: (_) => ProductForm(product: p)),
          );
          if (saved == true) reload();
        },
        leading: CircleAvatar(
          backgroundColor: Theme.of(context).colorScheme.primaryContainer,
          child: Icon(
            Icons.eco_rounded,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        title: Text(
          p.name,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '${p.expiryDate.day.toString().padLeft(2, '0')}.${p.expiryDate.month.toString().padLeft(2, '0')}.${p.expiryDate.year} · $label',
          style: TextStyle(
            color: urgent
                ? Theme.of(context).colorScheme.error
                : Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        trailing: PopupMenuButton<String>(
          onSelected: (v) async {
            try {
              await repo.markUsed(p, discarded: v == 'discarded');
              await reload();
            } catch (e) {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Не удалось обновить продукт: $e')),
                );
              }
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'consumed', child: Text('Использовано')),
            PopupMenuItem(value: 'discarded', child: Text('Выброшено')),
          ],
        ),
      ),
    );
  }

  Widget _profileBody() => ListView(
    padding: const EdgeInsets.all(18),
    children: [
      Text(
        'Профиль',
        style: Theme.of(
          context,
        ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 8),
      Text(
        supabase.auth.currentUser?.email ?? 'Ваш аккаунт',
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
      if (pushRegistrationError != null) ...[
        const SizedBox(height: 8),
        Text(
          'Ошибка настроек push-уведомлений: $pushRegistrationError',
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ],
      const SizedBox(height: 18),
      _appearanceCard(),
      const SizedBox(height: 10),
      Card(
        child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.family_restroom)),
          title: const Text('Семейный аккаунт'),
          subtitle: const Text('Общие продукты и совместное редактирование'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () async {
            await Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const FamilyPage()));
            await reload();
          },
        ),
      ),
      const SizedBox(height: 10),
      Card(
        child: SwitchListTile(
          secondary: const Icon(Icons.notifications_outlined),
          title: const Text('Push-напоминания'),
          subtitle: Text(
            pushEnabled == null
                ? 'Загрузка настроек…'
                : 'Напоминания о сроках годности продуктов всей семьи',
          ),
          value: pushEnabled ?? false,
          onChanged: pushEnabled == null || pushSettingsBusy
              ? null
              : _setPushEnabled,
        ),
      ),
      if (pushEnabled == true)
        Card(
          child: ListTile(
            leading: const Icon(Icons.schedule_outlined),
            title: const Text('Время уведомлений'),
            subtitle: Text(
              pushReminderHour == null
                  ? 'Загрузка…'
                  : 'Ежедневно около ${pushReminderHour!.toString().padLeft(2, '0')}:00 '
                        '(проверка раз в час)',
            ),
            trailing: const Icon(Icons.chevron_right),
            enabled: !pushSettingsBusy && pushReminderHour != null,
            onTap: _chooseReminderHour,
          ),
        ),
    ],
  );

  Widget _appearanceCard() {
    final settings = AppThemeController.instance;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Оформление',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<ThemeMode>(
                initialValue: settings.themeMode,
                decoration: const InputDecoration(labelText: 'Тема'),
                items: const [
                  DropdownMenuItem(
                    value: ThemeMode.system,
                    child: Text('Как на устройстве'),
                  ),
                  DropdownMenuItem(
                    value: ThemeMode.light,
                    child: Text('Светлая'),
                  ),
                  DropdownMenuItem(
                    value: ThemeMode.dark,
                    child: Text('Тёмная'),
                  ),
                ],
                onChanged: settings.loaded
                    ? (mode) {
                        if (mode != null) _saveThemeMode(mode);
                      }
                    : null,
              ),
              const SizedBox(height: 14),
              Text(
                'Цветовая тема',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: AppAccent.values
                    .map(
                      (accent) => ChoiceChip(
                        label: Text(accent.label),
                        avatar: CircleAvatar(
                          backgroundColor: accent.seedColor,
                          radius: 8,
                        ),
                        selected: settings.accent == accent,
                        onSelected: settings.loaded
                            ? (selected) {
                                if (selected) _saveAccent(accent);
                              }
                            : null,
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _saveThemeMode(ThemeMode mode) async {
    try {
      await AppThemeController.instance.setThemeMode(mode);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось сохранить тему: $e')),
        );
      }
    }
  }

  Future<void> _saveAccent(AppAccent accent) async {
    try {
      await AppThemeController.instance.setAccent(accent);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось сохранить цвет: $e')),
        );
      }
    }
  }

  Future<void> _signOut() async {
    try {
      await PushNotificationService.instance.unregisterCurrentDevice();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось отключить push-токен: $e')),
        );
      }
    }
    await supabase.auth.signOut();
  }

  Future<void> _setPushEnabled(bool enabled) async {
    setState(() {
      pushSettingsBusy = true;
      pushRegistrationError = null;
    });
    try {
      if (enabled) {
        await PushNotificationService.instance.registerCurrentDevice();
      }
      await ReminderSettingsRepository().setPushEnabled(enabled);
      if (mounted) setState(() => pushEnabled = enabled);
      if (!enabled) {
        await PushNotificationService.instance.unregisterCurrentDevice();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => pushRegistrationError = e.toString());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось изменить настройки push: $e')),
      );
    } finally {
      if (mounted) setState(() => pushSettingsBusy = false);
    }
  }

  Future<void> _chooseReminderHour() async {
    final selected = await showModalBottomSheet<int>(
      context: context,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: 360,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Время напоминаний',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: 24,
                  itemBuilder: (context, hour) => ListTile(
                    title: Text('${hour.toString().padLeft(2, '0')}:00'),
                    trailing: hour == pushReminderHour
                        ? const Icon(Icons.check)
                        : null,
                    onTap: () => Navigator.pop(context, hour),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (selected == null || selected == pushReminderHour) return;

    setState(() {
      pushSettingsBusy = true;
      pushRegistrationError = null;
    });
    try {
      await ReminderSettingsRepository().setReminderHour(selected);
      if (mounted) setState(() => pushReminderHour = selected);
    } catch (e) {
      if (!mounted) return;
      setState(() => pushRegistrationError = e.toString());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось сохранить время уведомлений: $e')),
      );
    } finally {
      if (mounted) setState(() => pushSettingsBusy = false);
    }
  }
}
