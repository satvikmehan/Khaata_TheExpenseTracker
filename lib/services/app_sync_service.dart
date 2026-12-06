import 'package:flutter/foundation.dart';
import 'group_service.dart';
import 'sms_service.dart';
import 'splitwise_service.dart';
import 'suggestion_service.dart';
import 'theme_service.dart';
import 'transaction_summary_service.dart';
import 'udhaar_service.dart';
import 'upi_service.dart';

/// Preloads all user collections and remote preferences on startup/sign-in so
/// every sheet and tab has data immediately without needing to visit tabs first.
class AppSyncService {
  static final AppSyncService instance = AppSyncService._internal();
  AppSyncService._internal();

  String? _warmedUserId;
  Future<void>? _inFlightWarmup;

  void resetSession() {
    _warmedUserId = null;
    _inFlightWarmup = null;
  }

  Future<void> warmUpForUser(String userId, {bool force = false}) {
    if (userId.isEmpty) return Future.value();
    if (!force && _warmedUserId == userId && _inFlightWarmup != null) {
      return _inFlightWarmup!;
    }
    _warmedUserId = userId;
    final future = _runWarmup(userId);
    _inFlightWarmup = future;
    return future;
  }

  Future<void> _runWarmup(String userId) async {
    try {
      await Future.wait([
        GroupService.instance.preloadForUser(userId),
        UdhaarService.instance.preloadForUser(userId),
        SplitwiseService.instance.preloadForUser(userId),
        TransactionSummaryService.instance.preloadForUser(userId),
        UpiService.instance.syncFromRemoteIfNeeded(userId),
        ThemeService.instance.syncFromRemote(userId),
        SmsService.instance.syncPreferencesFromRemote(userId),
        SmsService.instance.loadRecentAlertsOnce(userId),
        SuggestionService.instance.syncForUser(userId),
      ]);
    } catch (e) {
      debugPrint('AppSyncService warmup note: $e');
    }
  }
}
