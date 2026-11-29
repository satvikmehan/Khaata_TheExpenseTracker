import 'package:flutter/material.dart';

extension AppThemeColors on BuildContext {
  bool get isDarkMode => Theme.of(this).brightness == Brightness.dark;

  Color get bgPage => isDarkMode ? const Color(0xFF0B1120) : const Color(0xFFF8FAFC);
  Color get bgSurface => isDarkMode ? const Color(0xFF131C31) : Colors.white;
  Color get bgSubtle => isDarkMode ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
  Color get bgInput => isDarkMode ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);

  Color get textPrimary => isDarkMode ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A);
  Color get textSecondary => isDarkMode ? const Color(0xFF94A3B8) : const Color(0xFF475569);
  Color get textMuted => isDarkMode ? const Color(0xFF64748B) : Colors.grey.shade600;

  Color get borderSubtle => isDarkMode ? const Color(0xFF233046) : Colors.grey.shade200;
  Color get borderStrong => isDarkMode ? const Color(0xFF334155) : const Color(0xFFCBD5E1);

  Color get accentPrimary => isDarkMode ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A);
  Color get accentOnPrimary => isDarkMode ? const Color(0xFF0F172A) : Colors.white;

  Color get positiveBg => isDarkMode ? const Color(0xFF052E16) : const Color(0xFFDCFCE7);
  Color get positiveText => isDarkMode ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
  Color get positiveStrong => isDarkMode ? const Color(0xFF4ADE80) : const Color(0xFF16A34A);

  Color get negativeBg => isDarkMode ? const Color(0xFF450A0A) : const Color(0xFFFEE2E2);
  Color get negativeText => isDarkMode ? const Color(0xFFF87171) : const Color(0xFFDC2626);

  Color get warningBg => isDarkMode ? const Color(0xFF451A03) : const Color(0xFFFEF3C7);
  Color get warningBorder => isDarkMode ? const Color(0xFF92400E) : const Color(0xFFFCD34D);
  Color get warningText => isDarkMode ? const Color(0xFFFDE68A) : const Color(0xFF92400E);

  Color get errorBannerBg => isDarkMode ? const Color(0xFF450A0A) : const Color(0xFFFEF2F2);
  Color get errorBannerBorder => isDarkMode ? const Color(0xFF991B1B) : const Color(0xFFFCA5A5);

  /// ColorScheme used by date pickers so light mode stays identical while dark mode is native.
  ColorScheme get datePickerColorScheme => isDarkMode
      ? const ColorScheme.dark(
          primary: Color(0xFFF1F5F9),
          onPrimary: Color(0xFF0F172A),
          surface: Color(0xFF131C31),
          onSurface: Color(0xFFF1F5F9),
        )
      : const ColorScheme.light(
          primary: Color(0xFF0F172A),
          onPrimary: Colors.white,
          onSurface: Color(0xFF0F172A),
        );
}
