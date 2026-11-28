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

  final Map<String, List<UnsettledSmsModel>> _unsettledByUser = {};
  final Map<String, Set<String>> _processedIdsByUser = {};
  final Map<String, List<_TxSignature>> _recentSignaturesByUser = {};
  final StreamController<Map<String, List<UnsettledSmsModel>>> _unsettledStreamController =
      StreamController<Map<String, List<UnsettledSmsModel>>>.broadcast();

  bool get isSmsSupportedPlatform => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> initialize() async {
    try {
      _prefs ??= await SharedPreferences.getInstance();
    } catch (e) {
      debugPrint('SharedPreferences init note in SmsService: $e');
    }
  }

  void clearMockData() {
    _unsettledByUser.clear();
    _processedIdsByUser.clear();
    _recentSignaturesByUser.clear();
    _unsettledStreamController.add({});
  }

  String _unsettledStorageKey(String userId) => 'unsettled_sms_list_$userId';
  String _processedStorageKey(String userId) => 'processed_sms_ids_$userId';
  String _signaturesStorageKey(String userId) => 'recent_tx_sigs_$userId';
  String _lastSyncKey(String userId) => 'sms_last_sync_ms_$userId';

  void _ensureUserLoaded(String userId) {
    if (_unsettledByUser.containsKey(userId)) return;

    final rawList = _prefs?.getString(_unsettledStorageKey(userId));
    if (rawList != null && rawList.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawList) as List<dynamic>;
        _unsettledByUser[userId] = decoded
            .map((item) => UnsettledSmsModel.fromMap(
                  (item['id'] as String?) ?? '',
                  Map<String, dynamic>.from(item as Map),
                ))
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
      } catch (_) {
        _unsettledByUser[userId] = [];
      }
    } else {
      _unsettledByUser[userId] = [];
    }

    final rawProcessed = _prefs?.getStringList(_processedStorageKey(userId)) ?? [];
    _processedIdsByUser[userId] = rawProcessed.toSet();

    final rawSigs = _prefs?.getString(_signaturesStorageKey(userId));
    if (rawSigs != null && rawSigs.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawSigs) as List<dynamic>;
        _recentSignaturesByUser[userId] = decoded
            .map((item) => _TxSignature.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList();
      } catch (_) {
        _recentSignaturesByUser[userId] = [];
      }
    } else {
      _recentSignaturesByUser[userId] = [];
    }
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
      final bounded = processed.length > 500
          ? processed.skip(processed.length - 500).toList()
          : processed.toList();
      await _prefs?.setStringList(_processedStorageKey(userId), bounded);

      final sigs = _recentSignaturesByUser[userId] ?? [];
      final cutoffMs = DateTime.now().subtract(const Duration(days: 30)).millisecondsSinceEpoch;
      final recentSigs = sigs.where((s) => s.dateMs >= cutoffMs).toList();
      final boundedSigs = recentSigs.length > 300
          ? recentSigs.sublist(recentSigs.length - 300)
          : recentSigs;
      _recentSignaturesByUser[userId] = boundedSigs;
      await _prefs?.setString(
        _signaturesStorageKey(userId),
        jsonEncode(boundedSigs.map((s) => s.toJson()).toList()),
      );
    } catch (e) {
      debugPrint('Error saving local SMS state: $e');
    }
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
          final filtered = remote.where((item) => !processed.contains(item.id)).toList()
            ..sort((a, b) => b.date.compareTo(a.date));
          _unsettledByUser[userId] = filtered;
          _saveLocalState(userId);
          return filtered;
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
    final permitted = await hasSmsPermission();
    if (!permitted) return;

    if (await isBackgroundServiceEnabled()) {
      await startBackgroundService();
    }

    _attachLiveListener();
    await consumePendingBackgroundSms(userId);
    await scanRecentSms(userId);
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
    } catch (e) {
      debugPrint('Error consuming pending background SMS: $e');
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
            ingestRawSms(
              userId: uid,
              sender: event['sender']?.toString() ?? '',
              body: event['body']?.toString() ?? '',
              timestampMs: (event['timestampMs'] as num?)?.toInt() ??
                  DateTime.now().millisecondsSinceEpoch,
              smsId: event['smsId']?.toString() ?? '',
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
      'noreply',
      'info',
      'upi',
      'hdfc',
      'icici',
      'sbi',
      'axis',
      'kotak',
    };
    return party
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where((t) => t.length >= 3 && !generic.contains(t))
        .toSet();
  }

  bool _isDuplicateSignature(_TxSignature existing, _TxSignature candidate) {
    if (existing.id == candidate.id) return true;
    if (existing.type != candidate.type) return false;
    if ((existing.amount - candidate.amount).abs() >= 0.01) return false;

    // If both have a transaction/UPI reference ID, rely on exact ref match
    if (existing.refId.isNotEmpty && candidate.refId.isNotEmpty) {
      return existing.refId == candidate.refId;
    }

    // Cross-channel (SMS <-> Email) deduplication
    if (existing.source != candidate.source) {
      final timeDiffMs = (existing.dateMs - candidate.dateMs).abs();

      // Within 15 minutes with same amount & type
      if (timeDiffMs <= const Duration(minutes: 15).inMilliseconds) {
        // If both specify account digits and they differ (e.g. 1234 vs 5678), keep both
        if (existing.accountDigits.isNotEmpty &&
            candidate.accountDigits.isNotEmpty &&
            existing.accountDigits != candidate.accountDigits) {
          return false;
        }

        // If both have specific merchant tokens that clearly conflict, keep both
        final aTokens = _partyTokens(existing.party);
        final bTokens = _partyTokens(candidate.party);
        if (aTokens.isNotEmpty &&
            bTokens.isNotEmpty &&
            aTokens.intersection(bTokens).isEmpty) {
          return false;
        }
        return true;
      }

      // Within 24 hours when both account digits AND merchant token match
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
    required String source, // 'sms' | 'email'
    required String sender,
    required String body,
    required int timestampMs,
    String externalId = '',
  }) async {
    final parsed = SmsTransactionParser.parse(body: body, sender: sender);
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
    for (final existing in currentList) {
      final existingSig = _TxSignature(
        id: existing.id,
        source: existing.source,
        type: existing.type,
        amount: existing.amount,
        dateMs: existing.date.millisecondsSinceEpoch,
        accountDigits: _extractDigits(existing.accountHint),
        party: existing.merchantOrParty,
        refId: existing.refId,
      );
      if (_isDuplicateSignature(existingSig, candidateSig)) {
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
    await _saveLocalState(userId);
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
  }) async {
    await _removeAndMarkProcessed(userId: userId, entryId: entryId);
  }

  Future<void> markSettled({
    required String userId,
    required String entryId,
  }) async {
    await _removeAndMarkProcessed(userId: userId, entryId: entryId);
  }

  Future<void> _removeAndMarkProcessed({
    required String userId,
    required String entryId,
  }) async {
    _ensureUserLoaded(userId);
    final list = _unsettledByUser[userId] ?? [];
    final removed = list.where((e) => e.id == entryId).toList();
    if (removed.isNotEmpty) {
      final item = removed.first;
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
