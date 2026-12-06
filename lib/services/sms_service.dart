import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/unsettled_sms_model.dart';
import 'sms_parser.dart';

class _TxSignature {
  final String id;
  final String source; // 'sms' | 'email'
  final String type; // 'debit' | 'credit'
  final double amount;
  final int dateMs;
  final String accountDigits;
  final String party;
  final String refId;

  const _TxSignature({
    required this.id,
    required this.source,
    required this.type,
    required this.amount,
    required this.dateMs,
    required this.accountDigits,
    required this.party,
    required this.refId,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'source': source,
        'type': type,
        'amount': amount,
        'dateMs': dateMs,
        'accountDigits': accountDigits,
        'party': party,
        'refId': refId,
      };

  factory _TxSignature.fromJson(Map<String, dynamic> map) => _TxSignature(
        id: map['id'] as String? ?? '',
        source: map['source'] as String? ?? 'sms',
        type: map['type'] as String? ?? 'debit',
        amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
        dateMs: (map['dateMs'] as num?)?.toInt() ?? 0,
        accountDigits: map['accountDigits'] as String? ?? '',
        party: map['party'] as String? ?? '',
        refId: map['refId'] as String? ?? '',
      );
}

class SmsService {
  static final SmsService instance = SmsService._internal();
  SmsService._internal();

  static const MethodChannel _methodChannel = MethodChannel('com.satvik.expensetracker/sms');
  static const EventChannel _eventChannel = EventChannel('com.satvik.expensetracker/sms_events');

  SharedPreferences? _prefs;
  StreamSubscription<dynamic>? _liveSub;
  String? _activeListeningUserId;
  Future<void>? _ingestTail;
  bool _sameTimeDedupEnabled = true;

  bool get sameTimeDedupEnabled => _sameTimeDedupEnabled;

  final Map<String, List<UnsettledSmsModel>> _unsettledByUser = {};
  final Map<String, Set<String>> _processedIdsByUser = {};
  final Map<String, List<_TxSignature>> _recentSignaturesByUser = {};
  final Map<String, List<RecentAlertModel>> _recentAlertsByUser = {};
  final Set<String> _loadedPrefsUsers = {};
  static const int maxRecentAlerts = 10;
  final StreamController<Map<String, List<UnsettledSmsModel>>> _unsettledStreamController =
      StreamController<Map<String, List<UnsettledSmsModel>>>.broadcast();

  bool get isSmsSupportedPlatform => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> initialize() async {
    try {
      _prefs ??= await SharedPreferences.getInstance();
      _sameTimeDedupEnabled = _prefs?.getBool(_sameTimeDedupKey) ?? true;
    } catch (e) {
      debugPrint('SharedPreferences init note in SmsService: $e');
    }
  }

  void clearMockData() {
    _ingestTail = null;
    _prefs = null;
    _sameTimeDedupEnabled = true;
    _unsettledByUser.clear();
    _processedIdsByUser.clear();
    _recentSignaturesByUser.clear();
    _recentAlertsByUser.clear();
    _loadedPrefsUsers.clear();
    _unsettledStreamController.add({});
  }

  Future<void> syncPreferencesFromRemote(String userId) async {
    if (userId.isEmpty || Firebase.apps.isEmpty) return;
    try {
      _prefs ??= await SharedPreferences.getInstance();
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .get()
          .timeout(const Duration(seconds: 3));
      final data = doc.data();
      if (data != null && data['smsSameTimeDedupEnabled'] is bool) {
        final remoteVal = data['smsSameTimeDedupEnabled'] as bool;
        _sameTimeDedupEnabled = remoteVal;
        await _prefs?.setBool(_sameTimeDedupKey, remoteVal);
      } else if (_prefs?.containsKey(_sameTimeDedupKey) == true) {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .set({'smsSameTimeDedupEnabled': _sameTimeDedupEnabled}, SetOptions(merge: true));
      }
    } catch (_) {}
  }

  Future<void> setSameTimeDedupEnabled(bool enabled, {String? userId}) async {
    _sameTimeDedupEnabled = enabled;
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs?.setBool(_sameTimeDedupKey, enabled);
    } catch (_) {}

    final targetUid = (userId != null && userId.isNotEmpty) ? userId : null;
    if (Firebase.apps.isNotEmpty && targetUid != null) {
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(targetUid)
            .set({'smsSameTimeDedupEnabled': enabled}, SetOptions(merge: true));
      } catch (_) {}
    }

    if (enabled && targetUid != null) {
      await deduplicateStoredEntries(targetUid);
    }
  }

  String _unsettledStorageKey(String userId) => 'unsettled_sms_list_$userId';
  String _processedStorageKey(String userId) => 'processed_sms_ids_$userId';
  String _signaturesStorageKey(String userId) => 'recent_tx_sigs_$userId';
  String _recentAlertsStorageKey(String userId) => 'recent_alerts_log_$userId';
  String _lastSyncKey(String userId) => 'sms_last_sync_ms_$userId';
  static const String _sameTimeDedupKey = 'sms_same_time_dedup_enabled';

  void _ensureUserLoaded(String userId) {
    if (_loadedPrefsUsers.contains(userId)) return;
    if (_prefs != null) {
      _loadedPrefsUsers.add(userId);
    } else if (_unsettledByUser.containsKey(userId)) {
      return;
    }

    final existingUnsettled =
        List<UnsettledSmsModel>.from(_unsettledByUser[userId] ?? const []);
    final existingProcessed =
        Set<String>.from(_processedIdsByUser[userId] ?? const <String>{});
    final existingSigs =
        List<_TxSignature>.from(_recentSignaturesByUser[userId] ?? const []);
    final existingRecent =
        List<RecentAlertModel>.from(_recentAlertsByUser[userId] ?? const []);

    final rawProcessed = _prefs?.getStringList(_processedStorageKey(userId)) ?? [];
    final processedSet = {...rawProcessed, ...existingProcessed};
    _processedIdsByUser[userId] = processedSet;

    final rawList = _prefs?.getString(_unsettledStorageKey(userId));
    if (rawList != null && rawList.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawList) as List<dynamic>;
        final loaded = decoded
            .map((item) => UnsettledSmsModel.fromMap(
                  (item['id'] as String?) ?? '',
                  Map<String, dynamic>.from(item as Map),
                ))
            .where((e) => !processedSet.contains(e.id))
            .toList();
        final byId = <String, UnsettledSmsModel>{
          for (final e in loaded) e.id: e,
          for (final e in existingUnsettled) e.id: e,
        };
        _unsettledByUser[userId] = byId.values.toList()
          ..sort((a, b) => b.date.compareTo(a.date));
      } catch (_) {
        _unsettledByUser[userId] = existingUnsettled;
      }
    } else {
      _unsettledByUser[userId] = existingUnsettled;
    }

    if (_sameTimeDedupEnabled && (_unsettledByUser[userId]?.length ?? 0) > 1) {
      final collapseResult = _collapseDuplicates(_unsettledByUser[userId]!, processedSet);
      _unsettledByUser[userId] = collapseResult.kept;
    }

    final rawSigs = _prefs?.getString(_signaturesStorageKey(userId));
    if (rawSigs != null && rawSigs.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawSigs) as List<dynamic>;
        final loadedSigs = decoded
            .map((item) => _TxSignature.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList();
        final byId = <String, _TxSignature>{
          for (final s in loadedSigs) s.id: s,
          for (final s in existingSigs) s.id: s,
        };
        _recentSignaturesByUser[userId] = byId.values.toList();
      } catch (_) {
        _recentSignaturesByUser[userId] = existingSigs;
      }
    } else {
      _recentSignaturesByUser[userId] = existingSigs;
    }

    final rawRecent = _prefs?.getString(_recentAlertsStorageKey(userId));
    if (rawRecent != null && rawRecent.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawRecent) as List<dynamic>;
        final loadedRecent = decoded
            .whereType<Map>()
            .map((item) => RecentAlertModel.fromJson(Map<String, dynamic>.from(item)))
            .toList();
        _recentAlertsByUser[userId] =
            _mergeRecentAlerts([...loadedRecent, ...existingRecent]);
      } catch (_) {
        _recentAlertsByUser[userId] = _mergeRecentAlerts(existingRecent);
      }
    } else {
      _recentAlertsByUser[userId] = _mergeRecentAlerts(existingRecent);
    }

    // Backfill any currently unsettled alerts if not yet represented in recent list.
    final recentList = _recentAlertsByUser[userId]!;
    if (recentList.length < maxRecentAlerts) {
      for (final item in _unsettledByUser[userId]!) {
        if (recentList.length >= maxRecentAlerts) break;
        if (!recentList.any((r) => r.alert.id == item.id)) {
          recentList.add(
            RecentAlertModel(
              alert: item,
              status: 'pending',
              recordedAt: item.createdAt,
            ),
          );
        }
      }
      _recentAlertsByUser[userId] = _mergeRecentAlerts(recentList);
    }
  }

  List<RecentAlertModel> _mergeRecentAlerts(List<RecentAlertModel> items) {
    final byId = <String, RecentAlertModel>{};
    for (final item in items) {
      final id = item.alert.id;
      if (id.isEmpty) continue;
      final prev = byId[id];
      if (prev == null || item.recordedAt.isAfter(prev.recordedAt)) {
        byId[id] = item;
      }
    }
    final merged = byId.values.toList()
      ..sort((a, b) => b.recordedAt.compareTo(a.recordedAt));
    return merged.take(maxRecentAlerts).toList();
  }

  Future<void> _saveLocalState(String userId) async {
    try {
      _prefs ??= await SharedPreferences.getInstance();
      final list = _unsettledByUser[userId] ?? [];
      await _prefs?.setString(
        _unsettledStorageKey(userId),
        jsonEncode(list.map((e) => e.toJsonMap()).toList()),
      );
      final processed = _processedIdsByUser[userId] ?? <String>{};
      final bounded = processed.length > 2000
          ? processed.skip(processed.length - 2000).toList()
          : processed.toList();
      await _prefs?.setStringList(_processedStorageKey(userId), bounded);

      final sigs = _recentSignaturesByUser[userId] ?? [];
      final cutoffMs = DateTime.now().subtract(const Duration(days: 30)).millisecondsSinceEpoch;
      final recentSigs = sigs.where((s) => s.dateMs >= cutoffMs).toList();
      final boundedSigs = recentSigs.length > 500
          ? recentSigs.sublist(recentSigs.length - 500)
          : recentSigs;
      _recentSignaturesByUser[userId] = boundedSigs;
      await _prefs?.setString(
        _signaturesStorageKey(userId),
        jsonEncode(boundedSigs.map((s) => s.toJson()).toList()),
      );

      final recentAlerts = _recentAlertsByUser[userId] ?? [];
      final boundedAlerts = recentAlerts.take(maxRecentAlerts).toList();
      _recentAlertsByUser[userId] = boundedAlerts;
      await _prefs?.setString(
        _recentAlertsStorageKey(userId),
        jsonEncode(boundedAlerts.map((r) => r.toJsonMap()).toList()),
      );
    } catch (e) {
      debugPrint('Error saving local SMS state: $e');
    }
  }

  void _recordRecentAlert(
    String userId,
    UnsettledSmsModel entry,
    String status, {
    DateTime? at,
  }) {
    final list = _recentAlertsByUser.putIfAbsent(userId, () => []);
    list.removeWhere((r) => r.alert.id == entry.id);
    list.insert(
      0,
      RecentAlertModel(
        alert: entry,
        status: status,
        recordedAt: at ?? DateTime.now(),
      ),
    );
    if (list.length > maxRecentAlerts) {
      list.removeRange(maxRecentAlerts, list.length);
    }
  }

  Future<void> _syncRecentAlertRemote(String userId, RecentAlertModel record) async {
    if (userId.isEmpty || record.alert.id.isEmpty || Firebase.apps.isEmpty) {
      return;
    }
    try {
      final col = FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('recent_alerts');
      await col.doc(record.alert.id).set(record.toJsonMap());
      final snap = await col.orderBy('recordedAtMs', descending: true).get();
      if (snap.docs.length > maxRecentAlerts) {
        for (final extra in snap.docs.skip(maxRecentAlerts)) {
          await extra.reference.delete();
        }
      }
    } catch (_) {}
  }

  /// Returns up to the last [maxRecentAlerts] (10) alerts for [userId].
  List<RecentAlertModel> getRecentAlerts(String userId) {
    _ensureUserLoaded(userId);
    return List.unmodifiable(
      (_recentAlertsByUser[userId] ?? const []).take(maxRecentAlerts),
    );
  }

  /// Loads up to the last [maxRecentAlerts] (10) recent alerts from local
  /// storage and Firestore, ensuring added, declined, and pending alerts persist.
  Future<List<RecentAlertModel>> loadRecentAlertsOnce(String userId) async {
    if (userId.isEmpty) return const [];
    await initialize();
    _ensureUserLoaded(userId);

    if (Firebase.apps.isNotEmpty) {
      try {
        final snap = await FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('recent_alerts')
            .orderBy('recordedAtMs', descending: true)
            .limit(maxRecentAlerts)
            .get()
            .timeout(const Duration(seconds: 4));
        final remote = snap.docs
            .map((doc) => RecentAlertModel.fromJson(doc.data()))
            .toList();
        _recentAlertsByUser[userId] = _mergeRecentAlerts([
          ...(_recentAlertsByUser[userId] ?? const []),
          ...remote,
        ]);
        await _saveLocalState(userId);
      } catch (_) {}
    }

    return getRecentAlerts(userId);
  }

  List<UnsettledSmsModel> getCachedUnsettled(String userId) {
    _ensureUserLoaded(userId);
    return List.unmodifiable(_unsettledByUser[userId] ?? []);
  }

  Stream<List<UnsettledSmsModel>> streamUnsettled(String userId) {
    _ensureUserLoaded(userId);
    if (Firebase.apps.isNotEmpty) {
      try {
        return FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('unsettled_sms')
            .orderBy('date', descending: true)
            .snapshots()
            .map((snapshot) {
          final remote = snapshot.docs
              .map((doc) => UnsettledSmsModel.fromMap(doc.id, doc.data()))
              .toList();
          final processed = _processedIdsByUser[userId] ?? <String>{};
          final rawFiltered = remote.where((item) => !processed.contains(item.id)).toList()
            ..sort((a, b) => b.date.compareTo(a.date));
          final deduped = <UnsettledSmsModel>[];
          final seenSigs = <_TxSignature>[];
          for (final item in rawFiltered) {
            final sig = _signatureFromModel(item);
            if (!seenSigs.any((s) => _isDuplicateSignature(s, sig))) {
              seenSigs.add(sig);
              deduped.add(item);
            }
          }
          _unsettledByUser[userId] = deduped;
          final existingRecent = _recentAlertsByUser.putIfAbsent(userId, () => []);
          for (final item in deduped) {
            if (!existingRecent.any((r) => r.alert.id == item.id)) {
              existingRecent.add(
                RecentAlertModel(
                  alert: item,
                  status: 'pending',
                  recordedAt: item.createdAt,
                ),
              );
            }
          }
          _recentAlertsByUser[userId] = _mergeRecentAlerts(existingRecent);
          _saveLocalState(userId);
          return deduped;
        }).handleError((e) {
          debugPrint('Unsettled SMS stream error (using cache): $e');
          return getCachedUnsettled(userId);
        });
      } catch (e) {
        debugPrint('Failed to attach Firestore unsettled SMS stream: $e');
      }
    }

    return _unsettledStreamController.stream.map((map) {
      final list = List<UnsettledSmsModel>.from(map[userId] ?? _unsettledByUser[userId] ?? []);
      list.sort((a, b) => b.date.compareTo(a.date));
      return list;
    });
  }

  Future<bool> hasSmsPermission() async {
    if (!isSmsSupportedPlatform) return false;
    try {
      final granted = await _methodChannel.invokeMethod<bool>('hasPermission');
      return granted ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestSmsPermission() async {
    if (!isSmsSupportedPlatform) return false;
    try {
      final granted = await _methodChannel.invokeMethod<bool>('requestPermission');
      return granted ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> startListeningAndSync(String userId) async {
    _activeListeningUserId = userId;
    _ensureUserLoaded(userId);

    if (!isSmsSupportedPlatform) return;

    _attachLiveListener();
    await consumePendingBackgroundSms(userId);

    final permitted = await hasSmsPermission();
    final notifEnabled = await isNotificationAccessEnabled();
    if (!permitted && !notifEnabled) return;

    if (await isBackgroundServiceEnabled()) {
      await startBackgroundService();
    }

    if (permitted) {
      await scanRecentSms(userId);
    }
  }

  Future<bool> isBackgroundServiceEnabled() async {
    if (!isSmsSupportedPlatform) return false;
    try {
      final enabled = await _methodChannel.invokeMethod<bool>('isBackgroundServiceEnabled');
      return enabled ?? true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> startBackgroundService() async {
    if (!isSmsSupportedPlatform) return false;
    try {
      final started = await _methodChannel.invokeMethod<bool>('startBackgroundService');
      return started ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> stopBackgroundService() async {
    if (!isSmsSupportedPlatform) return;
    try {
      await _methodChannel.invokeMethod<bool>('stopBackgroundService');
    } catch (_) {}
  }

  Future<bool> isIgnoringBatteryOptimizations() async {
    if (!isSmsSupportedPlatform) return true;
    try {
      final ignoring =
          await _methodChannel.invokeMethod<bool>('isIgnoringBatteryOptimizations');
      return ignoring ?? true;
    } catch (_) {
      return true;
    }
  }

  Future<void> requestIgnoreBatteryOptimizations() async {
    if (!isSmsSupportedPlatform) return;
    try {
      await _methodChannel.invokeMethod<bool>('requestIgnoreBatteryOptimizations');
    } catch (_) {}
  }

  Future<bool> isNotificationAccessEnabled() async {
    if (!isSmsSupportedPlatform) return false;
    try {
      final enabled =
          await _methodChannel.invokeMethod<bool>('isNotificationAccessEnabled');
      return enabled ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> openNotificationAccessSettings() async {
    if (!isSmsSupportedPlatform) return;
    try {
      await _methodChannel.invokeMethod<bool>('openNotificationAccessSettings');
    } catch (_) {}
  }

  Future<int> consumePendingBackgroundSms(String userId) async {
    if (!isSmsSupportedPlatform) return 0;
    int addedCount = 0;
    try {
      final rawList =
          await _methodChannel.invokeMethod<List<dynamic>>('consumePendingBackgroundSms');
      if (rawList != null) {
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        for (final item in rawList) {
          if (item is Map) {
            final source = item['source']?.toString() ?? 'sms';
            final added = await ingestRawMessage(
              userId: userId,
              source: source,
              sender: item['sender']?.toString() ?? '',
              body: item['body']?.toString() ?? '',
              timestampMs: (item['timestampMs'] as num?)?.toInt() ?? nowMs,
              externalId: item['smsId']?.toString() ?? '',
            );
            if (added) addedCount++;
          }
        }
      }
    } catch (e) {
      debugPrint('Error consuming pending background alerts: $e');
    }
    return addedCount;
  }

  void _attachLiveListener() {
    if (_liveSub != null) return;
    try {
      _liveSub = _eventChannel.receiveBroadcastStream().listen(
        (event) {
          final uid = _activeListeningUserId;
          if (uid != null && event is Map) {
            ingestRawMessage(
              userId: uid,
              source: event['source']?.toString() ?? 'sms',
              sender: event['sender']?.toString() ?? '',
              body: event['body']?.toString() ?? '',
              timestampMs: (event['timestampMs'] as num?)?.toInt() ??
                  DateTime.now().millisecondsSinceEpoch,
              externalId: event['smsId']?.toString() ?? '',
            );
          }
        },
        onError: (e) {
          debugPrint('Live SMS listener error: $e');
        },
      );
    } catch (e) {
      debugPrint('Error attaching live SMS listener: $e');
    }
  }

  Future<int> scanRecentSms(String userId, {int lookbackDays = 14}) async {
    _ensureUserLoaded(userId);
    if (!isSmsSupportedPlatform) return 0;

    final permitted = await hasSmsPermission();
    if (!permitted) return 0;

    _attachLiveListener();

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final defaultSinceMs = nowMs - Duration(days: lookbackDays).inMilliseconds;
    final savedLastSync = _prefs?.getInt(_lastSyncKey(userId)) ?? 0;
    final sinceMs = savedLastSync > defaultSinceMs
        ? savedLastSync - 120000
        : defaultSinceMs;

    int addedCount = 0;
    try {
      final rawList = await _methodChannel.invokeMethod<List<dynamic>>(
        'getRecentSms',
        {'sinceTimestampMs': sinceMs, 'limit': 250},
      );

      if (rawList != null) {
        for (final item in rawList) {
          if (item is Map) {
            final added = await ingestRawSms(
              userId: userId,
              sender: item['sender']?.toString() ?? '',
              body: item['body']?.toString() ?? '',
              timestampMs: (item['timestampMs'] as num?)?.toInt() ?? nowMs,
              smsId: item['smsId']?.toString() ?? '',
            );
            if (added) addedCount++;
          }
        }
      }
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs?.setInt(_lastSyncKey(userId), nowMs);
    } catch (e) {
      debugPrint('Error scanning recent SMS: $e');
    }

    return addedCount;
  }

  bool isAlreadyKnownExternalId(String userId, String source, String externalId) {
    if (externalId.trim().isEmpty) return false;
    _ensureUserLoaded(userId);
    final id = buildDeterministicSmsId(
      sender: '',
      body: '',
      timestampMs: 0,
      source: source,
      externalId: externalId,
    );
    final processed = _processedIdsByUser[userId] ?? <String>{};
    if (processed.contains(id)) return true;
    final unsettled = _unsettledByUser[userId] ?? [];
    return unsettled.any((e) => e.id == id);
  }

  /// Generates a deterministic ID for an SMS or Email so re-scans never duplicate it.
  String buildDeterministicSmsId({
    required String sender,
    required String body,
    required int timestampMs,
    String source = 'sms',
    String externalId = '',
  }) {
    if (source == 'email' && externalId.trim().isNotEmpty) {
      final cleanExt = externalId.trim().replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '_');
      return 'email_$cleanExt';
    }
    final bucket = timestampMs ~/ 5000;
    final normalizedBody = body.replaceAll(RegExp(r'\s+'), ' ').trim();
    final key = '$source|${sender.trim().toUpperCase()}|$bucket|$normalizedBody';
    int hash = 0x811c9dc5;
    for (int i = 0; i < key.length; i++) {
      hash ^= key.codeUnitAt(i);
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return '${source}_${bucket}_$hash';
  }

  String _extractDigits(String accountHint) {
    final digits = accountHint.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 4) {
      return digits.substring(digits.length - 4);
    }
    return digits;
  }

  Set<String> _partyTokens(String party) {
    const generic = {
      'bank',
      'debit',
      'credit',
      'alert',
      'alerts',
      'instaalerts',
      'instalerts',
      'noreply',
      'info',
      'upi',
      'hdfc',
      'hdfcbk',
      'icici',
      'icicib',
      'sbi',
      'sbiinb',
      'axis',
      'axisbk',
      'kotak',
      'kotakb',
      'paytm',
      'gpay',
      'google',
      'phonepe',
      'bhim',
      'gmail',
      'outlook',
      'notification',
      'transaction',
      'payment',
      'debited',
      'credited',
      'account',
      'card',
      'ltd',
      'pvt',
      'limited',
      'india',
      'dear',
      'customer',
      'your',
    };
    return party
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where(
          (t) =>
              t.length >= 3 &&
              !generic.contains(t) &&
              !RegExp(r'^\d+$').hasMatch(t),
        )
        .toSet();
  }

  int _entryRichnessScore(UnsettledSmsModel item) {
    int score = 0;
    if (item.source == 'email') score += 2;
    if (item.refId.isNotEmpty) score += 3;
    if (_partyTokens(item.merchantOrParty).isNotEmpty) score += 4;
    return score;
  }

  ({List<UnsettledSmsModel> kept, List<String> droppedIds}) _collapseDuplicates(
    List<UnsettledSmsModel> list,
    Set<String> processed,
  ) {
    final sorted = List<UnsettledSmsModel>.from(list)
      ..sort((a, b) => b.date.compareTo(a.date));
    final kept = <UnsettledSmsModel>[];
    final droppedIds = <String>[];

    for (final item in sorted) {
      final itemSig = _signatureFromModel(item);
      final dupIdx = kept.indexWhere((k) => _isDuplicateSignature(_signatureFromModel(k), itemSig));
      if (dupIdx == -1) {
        kept.add(item);
      } else {
        final existing = kept[dupIdx];
        if (_entryRichnessScore(item) > _entryRichnessScore(existing)) {
          kept[dupIdx] = item;
          processed.add(existing.id);
          droppedIds.add(existing.id);
        } else {
          processed.add(item.id);
          droppedIds.add(item.id);
        }
      }
    }
    return (kept: kept, droppedIds: droppedIds);
  }

  Future<void> deduplicateStoredEntries(String userId) async {
    _ensureUserLoaded(userId);
    final list = List<UnsettledSmsModel>.from(_unsettledByUser[userId] ?? []);
    if (list.length < 2) return;

    final processed = _processedIdsByUser.putIfAbsent(userId, () => <String>{});
    final res = _collapseDuplicates(list, processed);

    if (res.droppedIds.isNotEmpty) {
      _unsettledByUser[userId] = res.kept;
      await _saveLocalState(userId);
      _unsettledStreamController.add(Map.from(_unsettledByUser));

      if (Firebase.apps.isNotEmpty) {
        for (final dropId in res.droppedIds) {
          try {
            await FirebaseFirestore.instance
                .collection('users')
                .doc(userId)
                .collection('unsettled_sms')
                .doc(dropId)
                .delete();
          } catch (_) {}
        }
      }
    }
  }

  _TxSignature _signatureFromModel(UnsettledSmsModel model) {
    return _TxSignature(
      id: model.id,
      source: model.source,
      type: model.type,
      amount: model.amount,
      dateMs: model.date.millisecondsSinceEpoch,
      accountDigits: _extractDigits(model.accountHint),
      party: model.merchantOrParty,
      refId: model.refId,
    );
  }

  bool _isDuplicateSignature(_TxSignature existing, _TxSignature candidate) {
    if (existing.id == candidate.id) return true;
    if (existing.type != candidate.type) return false;
    if ((existing.amount - candidate.amount).abs() >= 0.01) return false;

    // 1. If both have a transaction/UPI reference ID, rely on exact ref match
    if (existing.refId.isNotEmpty && candidate.refId.isNotEmpty) {
      return existing.refId == candidate.refId;
    }

    final timeDiffMs = (existing.dateMs - candidate.dateMs).abs();

    // 2. Same-channel near-duplicate guard (e.g., live SMS broadcast + inbox scan
    //    falling across a 5-second bucket boundary, or notification update)
    if (existing.source == candidate.source) {
      if (timeDiffMs <= const Duration(minutes: 2).inMilliseconds) {
        final acctCompatible = existing.accountDigits.isEmpty ||
            candidate.accountDigits.isEmpty ||
            existing.accountDigits == candidate.accountDigits;
        if (!acctCompatible) return false;

        final aTokens = _partyTokens(existing.party);
        final bTokens = _partyTokens(candidate.party);
        if (aTokens.isEmpty ||
            bTokens.isEmpty ||
            aTokens.intersection(bTokens).isNotEmpty) {
          return true;
        }
      }
      return false;
    }

    // 3. Cross-channel deduplication (SMS <-> Email <-> Notification)
    //    Within 20 minutes with same amount & type
    if (timeDiffMs <= const Duration(minutes: 20).inMilliseconds) {
      // If both specify account digits and they differ (e.g. 1234 vs 5678), keep both
      if (existing.accountDigits.isEmpty == false &&
          candidate.accountDigits.isEmpty == false &&
          existing.accountDigits != candidate.accountDigits) {
        return false;
      }

      // Notification backup acts strictly as a fallback when SMS/Mail missed it:
      // if either side is 'notification', match aggressively within 20 min as long
      // as account digits don't conflict.
      if (existing.source == 'notification' || candidate.source == 'notification') {
        return true;
      }

      // Same-time cross-channel guard (e.g. SMS + Email arriving within 3 mins
      // for the exact same debit/credit amount & account even when bank SMS omits
      // the UPI payee name shown in email).
      if (_sameTimeDedupEnabled &&
          timeDiffMs <= const Duration(minutes: 3).inMilliseconds) {
        return true;
      }

      // Between SMS and Email beyond 3 mins: if both have specific merchant tokens that clearly conflict, keep both
      final aTokens = _partyTokens(existing.party);
      final bTokens = _partyTokens(candidate.party);
      if (aTokens.isNotEmpty &&
          bTokens.isNotEmpty &&
          aTokens.intersection(bTokens).isEmpty) {
        return false;
      }
      return true;
    }

    // 4. Within 24 hours when both account digits AND merchant token match
    if (timeDiffMs <= const Duration(hours: 24).inMilliseconds) {
      final acctMatches = existing.accountDigits.isNotEmpty &&
          existing.accountDigits == candidate.accountDigits;
      final aTokens = _partyTokens(existing.party);
      final bTokens = _partyTokens(candidate.party);
      final partyMatches = aTokens.intersection(bTokens).isNotEmpty;
      if (acctMatches && partyMatches) {
        return true;
      }
    }

    return false;
  }

  Future<bool> ingestRawSms({
    required String userId,
    required String sender,
    required String body,
    required int timestampMs,
    String smsId = '',
  }) {
    return ingestRawMessage(
      userId: userId,
      source: 'sms',
      sender: sender,
      body: body,
      timestampMs: timestampMs,
      externalId: smsId,
    );
  }

  Future<bool> ingestRawMessage({
    required String userId,
    required String source, // 'sms' | 'email' | 'notification'
    required String sender,
    required String body,
    required int timestampMs,
    String externalId = '',
  }) async {
    // Serialize ingestion to prevent concurrent SMS/Email/Notification scans
    // from reading stale state and adding the same transaction twice.
    final prev = _ingestTail;
    final current = Completer<void>();
    _ingestTail = current.future;
    try {
      if (prev != null) {
        await prev.catchError((_) {});
      }
      return await _ingestRawMessageLocked(
        userId: userId,
        source: source,
        sender: sender,
        body: body,
        timestampMs: timestampMs,
        externalId: externalId,
      );
    } finally {
      if (identical(_ingestTail, current.future)) {
        _ingestTail = null;
      }
      if (!current.isCompleted) {
        current.complete();
      }
    }
  }

  Future<bool> _ingestRawMessageLocked({
    required String userId,
    required String source,
    required String sender,
    required String body,
    required int timestampMs,
    String externalId = '',
  }) async {
    final parsed = SmsTransactionParser.parse(
      body: body,
      sender: sender,
      isEmail: source == 'email',
    );
    if (parsed == null) return false;

    _ensureUserLoaded(userId);
    final id = buildDeterministicSmsId(
      sender: sender,
      body: body,
      timestampMs: timestampMs,
      source: source,
      externalId: externalId,
    );

    final processed = _processedIdsByUser.putIfAbsent(userId, () => <String>{});
    if (processed.contains(id)) return false;

    final currentList = _unsettledByUser.putIfAbsent(userId, () => []);
    if (currentList.any((e) => e.id == id)) return false;

    final now = DateTime.now();
    final effectiveMs = timestampMs > 0 ? timestampMs : now.millisecondsSinceEpoch;
    final candidateSig = _TxSignature(
      id: id,
      source: source,
      type: parsed.type,
      amount: parsed.amount,
      dateMs: effectiveMs,
      accountDigits: _extractDigits(parsed.accountHint),
      party: parsed.merchantOrParty,
      refId: parsed.refId,
    );

    // Check against unsettled entries AND recent settled/declined signatures
    for (int i = 0; i < currentList.length; i++) {
      final existing = currentList[i];
      if (_isDuplicateSignature(_signatureFromModel(existing), candidateSig)) {
        final incomingModel = UnsettledSmsModel(
          id: existing.id,
          userId: userId,
          source: source,
          sender: sender.trim(),
          body: body.trim(),
          amount: parsed.amount,
          type: parsed.type,
          merchantOrParty: parsed.merchantOrParty,
          accountHint: parsed.accountHint.isNotEmpty ? parsed.accountHint : existing.accountHint,
          refId: parsed.refId.isNotEmpty ? parsed.refId : existing.refId,
          date: existing.date,
          createdAt: existing.createdAt,
        );
        if (_entryRichnessScore(incomingModel) > _entryRichnessScore(existing)) {
          currentList[i] = incomingModel;
          _recordRecentAlert(userId, incomingModel, 'pending', at: incomingModel.createdAt);
          _unsettledByUser[userId] = List.from(currentList);
          _unsettledStreamController.add(Map.from(_unsettledByUser));
          if (Firebase.apps.isNotEmpty) {
            try {
              await FirebaseFirestore.instance
                  .collection('users')
                  .doc(userId)
                  .collection('unsettled_sms')
                  .doc(existing.id)
                  .set(incomingModel.toMap());
            } catch (_) {}
          }
        }
        processed.add(id);
        await _saveLocalState(userId);
        return false;
      }
    }

    final recentSigs = _recentSignaturesByUser.putIfAbsent(userId, () => []);
    for (final sig in recentSigs) {
      if (_isDuplicateSignature(sig, candidateSig)) {
        processed.add(id);
        await _saveLocalState(userId);
        return false;
      }
    }

    final txDate = DateTime.fromMillisecondsSinceEpoch(effectiveMs);
    final entry = UnsettledSmsModel(
      id: id,
      userId: userId,
      source: source,
      sender: sender.trim(),
      body: body.trim(),
      amount: parsed.amount,
      type: parsed.type,
      merchantOrParty: parsed.merchantOrParty,
      accountHint: parsed.accountHint,
      refId: parsed.refId,
      date: txDate,
      createdAt: now,
    );

    final updated = [entry, ...currentList]..sort((a, b) => b.date.compareTo(a.date));
    _unsettledByUser[userId] = updated;
    recentSigs.add(candidateSig);
    final entryRecord = RecentAlertModel(
      alert: entry,
      status: 'pending',
      recordedAt: now,
    );
    _recordRecentAlert(userId, entry, 'pending', at: now);
    await _saveLocalState(userId);
    await _syncRecentAlertRemote(userId, entryRecord);
    _unsettledStreamController.add(Map.from(_unsettledByUser));

    if (Firebase.apps.isNotEmpty) {
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('unsettled_sms')
            .doc(id)
            .set(entry.toMap());
      } catch (e) {
        debugPrint('Error saving unsettled entry to Firestore: $e');
      }
    }

    return true;
  }

  Future<void> declineEntry({
    required String userId,
    required String entryId,
    UnsettledSmsModel? entry,
  }) async {
    await _removeAndMarkProcessed(
      userId: userId,
      entryId: entryId,
      recentStatus: 'declined',
      fallbackEntry: entry,
    );
  }

  Future<void> markSettled({
    required String userId,
    required String entryId,
    UnsettledSmsModel? entry,
  }) async {
    await _removeAndMarkProcessed(
      userId: userId,
      entryId: entryId,
      recentStatus: 'added',
      fallbackEntry: entry,
    );
  }

  Future<void> _removeAndMarkProcessed({
    required String userId,
    required String entryId,
    required String recentStatus,
    UnsettledSmsModel? fallbackEntry,
  }) async {
    await initialize();
    _ensureUserLoaded(userId);
    final list = _unsettledByUser[userId] ?? [];
    final removed = list.where((e) => e.id == entryId).toList();
    final UnsettledSmsModel? item = removed.isNotEmpty
        ? removed.first
        : (fallbackEntry ??
            (_recentAlertsByUser[userId] ?? const [])
                .cast<RecentAlertModel?>()
                .firstWhere(
                  (r) => r?.alert.id == entryId,
                  orElse: () => null,
                )
                ?.alert);

    RecentAlertModel? recorded;
    if (item != null) {
      final now = DateTime.now();
      _recordRecentAlert(userId, item, recentStatus, at: now);
      recorded = RecentAlertModel(
        alert: item,
        status: recentStatus,
        recordedAt: now,
      );
      final sigs = _recentSignaturesByUser.putIfAbsent(userId, () => []);
      if (!sigs.any((s) => s.id == item.id)) {
        sigs.add(
          _TxSignature(
            id: item.id,
            source: item.source,
            type: item.type,
            amount: item.amount,
            dateMs: item.date.millisecondsSinceEpoch,
            accountDigits: _extractDigits(item.accountHint),
            party: item.merchantOrParty,
            refId: item.refId,
          ),
        );
      }
    }

    _unsettledByUser[userId] = list.where((e) => e.id != entryId).toList();
    _processedIdsByUser.putIfAbsent(userId, () => <String>{}).add(entryId);
    await _saveLocalState(userId);
    if (recorded != null) {
      await _syncRecentAlertRemote(userId, recorded);
    }
    _unsettledStreamController.add(Map.from(_unsettledByUser));

    if (Firebase.apps.isNotEmpty) {
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('unsettled_sms')
            .doc(entryId)
            .delete();
      } catch (e) {
        debugPrint('Error removing unsettled entry from Firestore: $e');
      }
    }
  }
}
