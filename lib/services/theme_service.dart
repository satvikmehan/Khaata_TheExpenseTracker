import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'auth_service.dart';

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

  Future<void> syncFromRemote(String userId) async {
    if (userId.isEmpty || Firebase.apps.isEmpty) return;
    try {
      _prefs ??= await SharedPreferences.getInstance();
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .get()
          .timeout(const Duration(seconds: 3));
      final data = doc.data();
      if (data != null && data.containsKey('darkMode') && data['darkMode'] is bool) {
        final remoteDark = data['darkMode'] as bool;
        themeMode.value = remoteDark ? ThemeMode.dark : ThemeMode.light;
        await _prefs?.setBool(_darkModeKey, remoteDark);
      } else if (_prefs?.containsKey(_darkModeKey) == true) {
        final localDark = _prefs?.getBool(_darkModeKey) ?? false;
        await FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .set({'darkMode': localDark}, SetOptions(merge: true));
      }
    } catch (e) {
      debugPrint('Remote theme sync note: $e');
    }
  }

  Future<void> setDarkMode(bool isDark) async {
    themeMode.value = isDark ? ThemeMode.dark : ThemeMode.light;
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs?.setBool(_darkModeKey, isDark);
    } catch (e) {
      debugPrint('Error persisting theme mode: $e');
    }

    final userId = AuthService.instance.currentUser?.id;
    if (Firebase.apps.isNotEmpty && userId != null && userId.isNotEmpty) {
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .set({'darkMode': isDark}, SetOptions(merge: true));
      } catch (e) {
        debugPrint('Firestore theme save note: $e');
      }
    }
  }

  Future<void> toggleTheme() => setDarkMode(!isDarkMode);
}
