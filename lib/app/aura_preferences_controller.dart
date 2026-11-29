import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme/aura_accent.dart';

class AuraPreferencesController extends ChangeNotifier {
  AuraPreferencesController._();

  static final instance = AuraPreferencesController._();
  static const _themeModeKey = 'aura.theme_mode';
  static const _backgroundImageKey = 'aura.background_image';
  static const _backgroundOpacityKey = 'aura.background_opacity';
  static const _accentKey = 'aura.accent';

  ThemeMode _themeMode = ThemeMode.dark;
  ThemeMode get themeMode => _themeMode;
  String? _backgroundImagePath;
  String? get backgroundImagePath => _backgroundImagePath;
  double _backgroundOpacity = 0.32;
  double get backgroundOpacity => _backgroundOpacity;
  AuraAccentPreset _accent = AuraAccents.all.first;
  AuraAccentPreset get accent => _accent;

  Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    _themeMode = switch (preferences.getString(_themeModeKey)) {
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => ThemeMode.dark,
    };
    _accent = AuraAccents.fromId(preferences.getString(_accentKey));
    _backgroundImagePath = preferences.getString(_backgroundImageKey);
    _backgroundOpacity = (preferences.getDouble(_backgroundOpacityKey) ?? 0.32)
        .clamp(0.08, 0.7)
        .toDouble();
    final imagePath = _backgroundImagePath;
    if (imagePath != null && !await File(imagePath).exists()) {
      _backgroundImagePath = null;
      await preferences.remove(_backgroundImageKey);
    }
    notifyListeners();
  }

  Future<void> setAccent(String id) async {
    _accent = AuraAccents.fromId(id);
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_accentKey, _accent.id);
  }

  Future<void> setThemeMode(ThemeMode value) async {
    _themeMode = value;
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_themeModeKey, switch (value) {
      ThemeMode.light => 'light',
      ThemeMode.system => 'system',
      ThemeMode.dark => 'dark',
    });
  }

  Future<void> setBackgroundImage(String? path) async {
    _backgroundImagePath = path;
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    if (path == null) {
      await preferences.remove(_backgroundImageKey);
    } else {
      await preferences.setString(_backgroundImageKey, path);
    }
  }

  Future<void> setBackgroundOpacity(double value) async {
    _backgroundOpacity = value.clamp(0.08, 0.7).toDouble();
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setDouble(_backgroundOpacityKey, _backgroundOpacity);
  }
}
