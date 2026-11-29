import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeService {
  static final ThemeService instance = ThemeService._internal();
  ThemeService._internal();

  static const String _darkModeKey = 'app_dark_mode';

  SharedPreferences? _prefs;
  final ValueNotifier<ThemeMode> themeMode = ValueNotifier<ThemeMode>(ThemeMode.light);

  bool get isDarkMode => themeMode.value == ThemeMode.dark;

  Future<void> initialize() async {
    try {
      _prefs ??= await SharedPreferences.getInstance();
      final isDark = _prefs?.getBool(_darkModeKey) ?? false;
      themeMode.value = isDark ? ThemeMode.dark : ThemeMode.light;
    } catch (e) {
      debugPrint('SharedPreferences init note in ThemeService: $e');
    }
  }

  void clearMockData() {
    themeMode.value = ThemeMode.light;
    _prefs = null;
  }

  Future<void> setDarkMode(bool isDark) async {
    themeMode.value = isDark ? ThemeMode.dark : ThemeMode.light;
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs?.setBool(_darkModeKey, isDark);
    } catch (e) {
      debugPrint('Error persisting theme mode: $e');
    }
  }

  Future<void> toggleTheme() => setDarkMode(!isDarkMode);
}
