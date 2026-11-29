import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class UpiService {
  static final UpiService instance = UpiService._internal();
  UpiService._internal();

  SharedPreferences? _prefs;
  final Map<String, String> _upiIdByUser = {};
  final Map<String, String> _payeeNameByUser = {};

  static final RegExp _upiRegex = RegExp(r'^[a-zA-Z0-9.\-_]{2,}@[a-zA-Z0-9]{2,}$');

  Future<void> initialize() async {
    try {
      _prefs ??= await SharedPreferences.getInstance();
    } catch (e) {
      debugPrint('SharedPreferences init note in UpiService: $e');
    }
  }

  void clearMockData() {
    _upiIdByUser.clear();
    _payeeNameByUser.clear();
  }

  String _upiKey(String userId) => 'upi_id_$userId';
  String _nameKey(String userId) => 'upi_payee_name_$userId';

  static bool isValidUpiId(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return false;
    return _upiRegex.hasMatch(trimmed);
  }

  void _ensureLoaded(String userId) {
    if (!_upiIdByUser.containsKey(userId)) {
      _upiIdByUser[userId] = _prefs?.getString(_upiKey(userId)) ?? '';
    }
    if (!_payeeNameByUser.containsKey(userId)) {
      _payeeNameByUser[userId] = _prefs?.getString(_nameKey(userId)) ?? '';
    }
  }

  String getUpiId(String userId) {
    _ensureLoaded(userId);
    return _upiIdByUser[userId] ?? '';
  }

  String getPayeeName(String userId, {String fallback = ''}) {
    _ensureLoaded(userId);
    final saved = (_payeeNameByUser[userId] ?? '').trim();
    return saved.isNotEmpty ? saved : fallback.trim();
  }

  /// Syncs UPI settings from Firestore if Firebase is active and local cache is empty.
  Future<void> syncFromRemoteIfNeeded(String userId) async {
    _ensureLoaded(userId);
    if ((_upiIdByUser[userId] ?? '').isNotEmpty) return;
    if (Firebase.apps.isEmpty) return;

    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .get()
          .timeout(const Duration(seconds: 3));
      final data = doc.data();
      if (data == null) return;
      final remoteUpi = (data['upiId'] as String?)?.trim() ?? '';
      final remoteName = (data['upiPayeeName'] as String?)?.trim() ?? '';
      if (remoteUpi.isNotEmpty) {
        _upiIdByUser[userId] = remoteUpi;
        _payeeNameByUser[userId] = remoteName;
        _prefs ??= await SharedPreferences.getInstance();
        await _prefs?.setString(_upiKey(userId), remoteUpi);
        await _prefs?.setString(_nameKey(userId), remoteName);
      }
    } catch (e) {
      debugPrint('Remote UPI sync note: $e');
    }
  }

  Future<void> saveUpiSettings({
    required String userId,
    required String upiId,
    String payeeName = '',
  }) async {
    final cleanUpi = upiId.trim();
    final cleanName = payeeName.trim();

    _upiIdByUser[userId] = cleanUpi;
    _payeeNameByUser[userId] = cleanName;

    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs?.setString(_upiKey(userId), cleanUpi);
      await _prefs?.setString(_nameKey(userId), cleanName);
    } catch (e) {
      debugPrint('Error saving local UPI settings: $e');
    }

    if (Firebase.apps.isNotEmpty) {
      try {
        await FirebaseFirestore.instance.collection('users').doc(userId).set({
          'upiId': cleanUpi,
          'upiPayeeName': cleanName,
        }, SetOptions(merge: true));
      } catch (e) {
        debugPrint('Error syncing UPI settings to Firestore: $e');
      }
    }
  }

  /// Builds a standard NPCI UPI intent URI scannable by GPay, PhonePe, Paytm, BHIM, etc.
  /// Percent-encodes spaces with `%20` (avoiding `+` literal issues in some UPI apps).
  static String buildUpiUri({
    required String upiId,
    required String payeeName,
    double? amount,
    String note = '',
  }) {
    final cleanUpi = upiId.trim();
    final cleanName = payeeName.trim().isNotEmpty ? payeeName.trim() : 'Khaata User';
    final cleanNote = note.trim();

    final params = <String, String>{
      'pa': cleanUpi,
      'pn': cleanName,
      'cu': 'INR',
    };

    if (amount != null && amount > 0) {
      params['am'] = amount.toStringAsFixed(2);
    }
    if (cleanNote.isNotEmpty) {
      params['tn'] = cleanNote;
    }

    final query = params.entries
        .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
        .join('&');
    return 'upi://pay?$query';
  }
}
