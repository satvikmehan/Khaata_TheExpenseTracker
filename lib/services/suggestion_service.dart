import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
    _loaded = true;
  }

  void _ensureLoaded() {
    if (_loaded) return;
    _loaded = true;
    final savedDesc = _prefs?.getStringList(_descKey);
    if (savedDesc != null) {
      _descriptions.addAll(savedDesc.where((e) => e.trim().isNotEmpty));
    }
    final savedNames = _prefs?.getStringList(_nameKey);
    if (savedNames != null) {
      _names.addAll(savedNames.where((e) => e.trim().isNotEmpty));
    }
  }

  void recordDescription(String raw) {
    _record(_descriptions, _descKey, raw);
  }

  void recordDescriptions(Iterable<String> items) {
    for (final item in items) {
      _record(_descriptions, _descKey, item, persist: false);
    }
    _persist(_descriptions, _descKey);
  }

  void recordName(String raw) {
    _record(_names, _nameKey, raw);
  }

  void recordNames(Iterable<String> items) {
    for (final item in items) {
      _record(_names, _nameKey, item, persist: false);
    }
    _persist(_names, _nameKey);
  }

  void _record(
    List<String> target,
    String prefsKey,
    String raw, {
    bool persist = true,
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
    }
  }

  void _persist(List<String> target, String prefsKey) {
    try {
      _prefs?.setStringList(prefsKey, List<String>.from(target));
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

