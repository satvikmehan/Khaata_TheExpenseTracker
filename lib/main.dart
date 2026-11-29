import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'models/user_model.dart';
import 'screens/auth/login_screen.dart';
import 'screens/groups/groups_screen.dart';
import 'services/app_sync_service.dart';
import 'services/auth_service.dart';
import 'services/email_service.dart';
import 'services/group_service.dart';
import 'services/sms_service.dart';
import 'services/suggestion_service.dart';
import 'services/theme_service.dart';
import 'services/transaction_summary_service.dart';
import 'services/udhaar_service.dart';
import 'services/splitwise_service.dart';
import 'services/upi_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    final options = DefaultFirebaseOptions.currentPlatform;
    if (options != null) {
      await Firebase.initializeApp(options: options);
    } else {
      await Firebase.initializeApp();
    }
  } catch (e) {
    debugPrint('Firebase initialization notice: $e');
  }

  await AuthService.instance.initialize();
  await GroupService.instance.initialize();
  await UdhaarService.instance.initialize();
  await SplitwiseService.instance.initialize();
  await SmsService.instance.initialize();
  await EmailService.instance.initialize();
  await SuggestionService.instance.initialize();
  await UpiService.instance.initialize();
  await ThemeService.instance.initialize();
  await TransactionSummaryService.instance.initialize();
  final startupUser = AuthService.instance.currentUser;
  if (startupUser != null) {
    unawaited(AppSyncService.instance.warmUpForUser(startupUser.id));
  }
  runApp(const ExpenseTrackerApp());
}

class ExpenseTrackerApp extends StatelessWidget {
  const ExpenseTrackerApp({super.key});

  ThemeData _buildLightTheme() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: Colors.white,
      colorScheme: const ColorScheme.light(
        primary: Color(0xFF0F172A), // Restrained Slate 900
        onPrimary: Colors.white,
        surface: Colors.white,
        onSurface: Color(0xFF0F172A),
        outline: Color(0xFFCBD5E1),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: Color(0xFF0F172A),
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 18.0,
          fontWeight: FontWeight.w700,
          color: Color(0xFF0F172A),
        ),
        iconTheme: IconThemeData(
          color: Color(0xFF0F172A),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF0F172A),
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(4.0),
          ),
          textStyle: const TextStyle(
            fontSize: 14.0,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFF0F172A),
          side: const BorderSide(color: Color(0xFFCBD5E1), width: 1.0),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(4.0),
          ),
          textStyle: const TextStyle(
            fontSize: 14.0,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: const Color(0xFF0F172A),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFF8FAFC),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 12.0),
        hintStyle: TextStyle(
          color: Colors.grey.shade400,
          fontSize: 14.0,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4.0),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4.0),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4.0),
          borderSide: const BorderSide(color: Color(0xFF0F172A), width: 1.5),
        ),
      ),
    );
  }

  ThemeData _buildDarkTheme() {
    const bg = Color(0xFF0B1120);
    const surface = Color(0xFF131C31);
    const surfaceRaised = Color(0xFF1E293B);
    const onSurface = Color(0xFFF1F5F9);
    const secondary = Color(0xFF94A3B8);
    const outline = Color(0xFF233046);
    const outlineStrong = Color(0xFF334155);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: bg,
      canvasColor: surface,
      cardColor: surface,
      dividerColor: outline,
      colorScheme: const ColorScheme.dark(
        primary: onSurface,
        onPrimary: Color(0xFF0F172A),
        secondary: Color(0xFF38BDF8),
        onSecondary: Color(0xFF0F172A),
        surface: surface,
        onSurface: onSurface,
        onSurfaceVariant: secondary,
        surfaceContainerHighest: surfaceRaised,
        outline: outlineStrong,
        error: Color(0xFFF87171),
        onError: Color(0xFF450A0A),
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: onSurface,
        selectionColor: Color(0xFF334155),
        selectionHandleColor: onSurface,
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          fontSize: 18.0,
          fontWeight: FontWeight.w700,
          color: onSurface,
        ),
        contentTextStyle: TextStyle(
          fontSize: 14.0,
          color: secondary,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: surface,
      ),
      popupMenuTheme: const PopupMenuThemeData(
        color: surfaceRaised,
        surfaceTintColor: Colors.transparent,
        textStyle: TextStyle(color: onSurface, fontSize: 14.0),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: surfaceRaised,
        contentTextStyle: TextStyle(color: onSurface, fontSize: 13.5),
        actionTextColor: Color(0xFF38BDF8),
      ),
      dividerTheme: const DividerThemeData(
        color: outline,
        thickness: 1.0,
      ),
      listTileTheme: const ListTileThemeData(
        textColor: onSurface,
        iconColor: onSurface,
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: surfaceRaised,
        headerForegroundColor: onSurface,
        dayForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const Color(0xFF0F172A);
          }
          if (states.contains(WidgetState.disabled)) {
            return const Color(0xFF475569);
          }
          return onSurface;
        }),
        dayBackgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return onSurface;
          return Colors.transparent;
        }),
        todayForegroundColor: const WidgetStatePropertyAll(Color(0xFF38BDF8)),
        todayBorder: const BorderSide(color: Color(0xFF38BDF8)),
        yearForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const Color(0xFF0F172A);
          }
          return onSurface;
        }),
        yearBackgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return onSurface;
          return Colors.transparent;
        }),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceRaised,
        selectedColor: onSurface,
        secondarySelectedColor: onSurface,
        labelStyle: const TextStyle(color: onSurface, fontSize: 13.0),
        secondaryLabelStyle: const TextStyle(color: Color(0xFF0F172A), fontSize: 13.0),
        side: const BorderSide(color: outlineStrong),
        checkmarkColor: const Color(0xFF0F172A),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return const Color(0xFF0F172A);
          return secondary;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return onSurface;
          return surfaceRaised;
        }),
        trackOutlineColor: const WidgetStatePropertyAll(outlineStrong),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return onSurface;
          return Colors.transparent;
        }),
        checkColor: const WidgetStatePropertyAll(Color(0xFF0F172A)),
        side: const BorderSide(color: secondary, width: 1.5),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: bg,
        foregroundColor: onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 18.0,
          fontWeight: FontWeight.w700,
          color: onSurface,
        ),
        iconTheme: IconThemeData(
          color: onSurface,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: onSurface,
          foregroundColor: const Color(0xFF0F172A),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(4.0),
          ),
          textStyle: const TextStyle(
            fontSize: 14.0,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: onSurface,
          side: const BorderSide(color: outlineStrong, width: 1.0),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(4.0),
          ),
          textStyle: const TextStyle(
            fontSize: 14.0,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: onSurface,
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF0F172A),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 12.0),
        labelStyle: const TextStyle(color: secondary, fontSize: 14.0),
        floatingLabelStyle: const TextStyle(color: onSurface, fontSize: 13.5),
        hintStyle: const TextStyle(
          color: Color(0xFF64748B),
          fontSize: 14.0,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4.0),
          borderSide: const BorderSide(color: outlineStrong),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4.0),
          borderSide: const BorderSide(color: outlineStrong),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4.0),
          borderSide: const BorderSide(color: onSurface, width: 1.5),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeService.instance.themeMode,
      builder: (context, mode, _) {
        return MaterialApp(
          title: 'Khaata',
          debugShowCheckedModeBanner: false,
          theme: _buildLightTheme(),
          darkTheme: _buildDarkTheme(),
          themeMode: mode,
          home: StreamBuilder<UserModel?>(
            stream: AuthService.instance.authStateChanges,
            initialData: AuthService.instance.currentUser,
            builder: (context, snapshot) {
              final user = snapshot.data ?? AuthService.instance.currentUser;
              if (user != null) {
                return const GroupsScreen();
              }

              return const LoginScreen();
            },
          ),
        );
      },
    );
  }
}
