import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppAccent {
  green('Зелёная', Color(0xFF238B62)),
  blue('Синяя', Color(0xFF3267B2)),
  teal('Бирюзовая', Color(0xFF168A83)),
  amber('Янтарная', Color(0xFFB36B12)),
  purple('Фиолетовая', Color(0xFF7852A9));

  const AppAccent(this.label, this.seedColor);

  final String label;
  final Color seedColor;
}

class AppThemeController extends ChangeNotifier {
  AppThemeController._();

  static final instance = AppThemeController._();

  ThemeMode _themeMode = ThemeMode.system;
  AppAccent _accent = AppAccent.green;
  bool _loaded = false;

  ThemeMode get themeMode => _themeMode;
  AppAccent get accent => _accent;
  bool get loaded => _loaded;

  Future<void> load() async {
    if (_loaded) return;
    final preferences = await SharedPreferences.getInstance();
    _themeMode = switch (preferences.getString('theme_mode')) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    _accent = AppAccent.values.firstWhere(
      (accent) => accent.name == preferences.getString('accent'),
      orElse: () => AppAccent.green,
    );
    _loaded = true;
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final preferences = await SharedPreferences.getInstance();
    final value = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    if (!await preferences.setString('theme_mode', value)) {
      throw StateError('Не удалось сохранить режим оформления.');
    }
    _themeMode = mode;
    notifyListeners();
  }

  Future<void> setAccent(AppAccent accent) async {
    final preferences = await SharedPreferences.getInstance();
    if (!await preferences.setString('accent', accent.name)) {
      throw StateError('Не удалось сохранить цветовую тему.');
    }
    _accent = accent;
    notifyListeners();
  }
}
