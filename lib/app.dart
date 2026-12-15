import 'dart:async';

import 'package:flutter/material.dart';

import 'core/app_theme_controller.dart';
import 'features/auth/auth_gate.dart';

class GodenApp extends StatefulWidget {
  const GodenApp({super.key});

  @override
  State<GodenApp> createState() => _GodenAppState();
}

class _GodenAppState extends State<GodenApp> {
  final _settings = AppThemeController.instance;

  @override
  void initState() {
    super.initState();
    unawaited(_settings.load());
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _settings,
      builder: (context, _) => MaterialApp(
        title: 'Годен',
        debugShowCheckedModeBanner: false,
        theme: _buildTheme(_settings.accent.seedColor, Brightness.light),
        darkTheme: _buildTheme(_settings.accent.seedColor, Brightness.dark),
        themeMode: _settings.themeMode,
        home: const AuthGate(),
      ),
    );
  }

  ThemeData _buildTheme(Color seed, Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
    );
    final background = brightness == Brightness.light
        ? const Color(0xFFF7F9F6)
        : const Color(0xFF111713);
    final card = brightness == Brightness.light
        ? Colors.white
        : const Color(0xFF1B241E);

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: card,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
      ),
      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
    );
  }
}
