import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'auth_service.dart';

class SuggestionService {
  static final SuggestionService instance = SuggestionService._internal();
  SuggestionService._internal();

  static const String _descKey = 'autofill_descriptions_v1';
  static const String _nameKey = 'autofill_names_v1';
  static const int _maxItems = 150;

  SharedPreferences? _prefs;
  final List<String> _descriptions = [];
  final List<String> _names = [];
  bool _loaded = false;

  Future<void> initialize() async {
    try {
      _prefs ??= await SharedPreferences.getInstance();
      _ensureLoaded();
    } catch (e) {
      debugPrint('SharedPreferences init note in SuggestionService: $e');
    }
  }

  void clearMockData() {
    _descriptions.clear();
    _names.clear();
    _prefs = null;
    _loaded = false;
  }

  void _ensureLoaded() {
    if (_loaded || _prefs == null) return;
    _loaded = true;
    _mergeSaved(_descriptions, _prefs?.getStringList(_descKey));
    _mergeSaved(_names, _prefs?.getStringList(_nameKey));
  }

  void _mergeSaved(List<String> target, List<String>? saved) {
    if (saved == null) return;
    final existing = target.map((e) => e.toLowerCase()).toSet();
    for (final raw in saved) {
      final clean = raw.trim();
      if (clean.isEmpty) continue;
      if (existing.add(clean.toLowerCase())) {
        target.add(clean);
      }
    }
  }

  String? _activeUserId;

  Future<void> syncForUser(String userId) async {
    if (userId.isEmpty) return;
    _activeUserId = userId;
    await initialize();
    if (Firebase.apps.isEmpty) return;

    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .get()
          .timeout(const Duration(seconds: 3));
      final data = doc.data();
      if (data == null) return;

      bool changed = false;
      final remoteDescs = data['savedDescriptions'];
      if (remoteDescs is List) {
        for (final item in remoteDescs.reversed) {
          if (item is String && item.trim().isNotEmpty) {
            _record(_descriptions, _descKey, item, persist: false, syncRemote: false);
            changed = true;
          }
        }
      }
      final remoteNames = data['savedNames'];
      if (remoteNames is List) {
        for (final item in remoteNames.reversed) {
          if (item is String && item.trim().isNotEmpty) {
            _record(_names, _nameKey, item, persist: false, syncRemote: false);
            changed = true;
          }
        }
      }
      if (changed) {
        _persist(_descriptions, _descKey);
        _persist(_names, _nameKey);
      } else if (_descriptions.isNotEmpty || _names.isNotEmpty) {
        _syncListsToFirestore(userId);
      }
    } catch (e) {
      debugPrint('Suggestion remote sync note: $e');
    }
  }

  void _syncListsToFirestore(String userId) {
    if (Firebase.apps.isEmpty || userId.isEmpty) return;
    try {
      FirebaseFirestore.instance.collection('users').doc(userId).set({
        'savedDescriptions': List<String>.from(_descriptions),
        'savedNames': List<String>.from(_names),
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  void recordDescription(String raw) {
    _record(_descriptions, _descKey, raw);
  }

  void recordDescriptions(Iterable<String> items) {
    for (final item in items) {
      _record(_descriptions, _descKey, item, persist: false, syncRemote: false);
    }
    _persist(_descriptions, _descKey);
    final uid = _activeUserId ?? AuthService.instance.currentUser?.id;
    if (uid != null && uid.isNotEmpty) _syncListsToFirestore(uid);
  }

  void recordName(String raw) {
    _record(_names, _nameKey, raw);
  }

  void recordNames(Iterable<String> items) {
    for (final item in items) {
      _record(_names, _nameKey, item, persist: false, syncRemote: false);
    }
    _persist(_names, _nameKey);
    final uid = _activeUserId ?? AuthService.instance.currentUser?.id;
    if (uid != null && uid.isNotEmpty) _syncListsToFirestore(uid);
  }

  void _record(
    List<String> target,
    String prefsKey,
    String raw, {
    bool persist = true,
    bool syncRemote = true,
  }) {
    _ensureLoaded();
    final clean = raw.trim();
    if (clean.length < 2) return;
    // Ignore pure numbers
    if (RegExp(r'^\d+(\.\d+)?$').hasMatch(clean)) return;

    final lower = clean.toLowerCase();
    target.removeWhere((e) => e.toLowerCase() == lower);
    target.insert(0, clean);
    if (target.length > _maxItems) {
      target.removeRange(_maxItems, target.length);
    }
    if (persist) {
      _persist(target, prefsKey);
      if (syncRemote) {
        final uid = _activeUserId ?? AuthService.instance.currentUser?.id;
        if (uid != null && uid.isNotEmpty) _syncListsToFirestore(uid);
      }
    }
  }

  void _persist(List<String> target, String prefsKey) {
    final snapshot = List<String>.from(target);
    try {
      if (_prefs != null) {
        _prefs!.setStringList(prefsKey, snapshot);
      } else {
        SharedPreferences.getInstance().then((p) {
          _prefs ??= p;
          p.setStringList(prefsKey, snapshot);
        }).catchError((_) {});
      }
    } catch (_) {}
  }

  List<String> getDescriptionSuggestions(String query, {int limit = 6}) {
    _ensureLoaded();
    return _match(_descriptions, query, limit: limit);
  }

  List<String> getNameSuggestions(String query, {int limit = 6}) {
    _ensureLoaded();
    return _match(_names, query, limit: limit);
  }

  List<String> _match(List<String> source, String query, {int limit = 6}) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) {
      return source.take(limit).toList();
    }

    final prefixMatches = <String>[];
    final containsMatches = <String>[];

    for (final item in source) {
      final lower = item.toLowerCase();
      if (lower == q) continue; // Already exact match
      if (lower.startsWith(q)) {
        prefixMatches.add(item);
      } else if (lower.contains(q)) {
        containsMatches.add(item);
      }
      if (prefixMatches.length >= limit) break;
    }

    return [...prefixMatches, ...containsMatches].take(limit).toList();
  }
}

