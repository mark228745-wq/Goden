import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goden/core/app_theme_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('persists theme mode and accent color', () async {
    SharedPreferences.setMockInitialValues({});
    final controller = AppThemeController.instance;

    await controller.load();
    expect(controller.themeMode, ThemeMode.system);
    expect(controller.accent, AppAccent.green);

    await controller.setThemeMode(ThemeMode.dark);
    await controller.setAccent(AppAccent.purple);

    expect(controller.themeMode, ThemeMode.dark);
    expect(controller.accent, AppAccent.purple);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString('theme_mode'), 'dark');
    expect(preferences.getString('accent'), 'purple');
  });
}
