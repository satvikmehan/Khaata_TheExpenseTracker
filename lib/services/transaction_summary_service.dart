import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/transaction_summary_model.dart';
import 'expense_service.dart';
import 'suggestion_service.dart';

enum SummaryPeriod { week, month, year, lifetime }

class SummaryTotals {
  final double weekTotal;
  final double monthTotal;
  final double yearTotal;
  final double lifetimeTotal;
  final String weekLabel;
  final String monthLabel;
  final String yearLabel;

  const SummaryTotals({
    required this.weekTotal,
    required this.monthTotal,
    required this.yearTotal,
    required this.lifetimeTotal,
    required this.weekLabel,
    required this.monthLabel,
    required this.yearLabel,
  });
}

class MonthlySummaryBucket {
  final int year;
  final int month;
  final String label;
  final double total;
  final int count;

  const MonthlySummaryBucket({
    required this.year,
    required this.month,
    required this.label,
    required this.total,
    required this.count,
  });
}

class CategoryBreakdownItem {
  final TransactionCategory category;
  final double total;
  final int count;
  final double fraction;

  const CategoryBreakdownItem({
    required this.category,
    required this.total,
    required this.count,
    required this.fraction,
  });
}

class PeriodOption {
  final DateTime anchorDate;
  final String title;
  final String subtitle;
  final double total;
  final int count;
  final bool isCurrent;

  const PeriodOption({
    required this.anchorDate,
    required this.title,
    required this.subtitle,
    required this.total,
    required this.count,
    this.isCurrent = false,
  });
}

class TransactionSummaryService {
  static final TransactionSummaryService instance = TransactionSummaryService._internal();
  TransactionSummaryService._internal();

  static const String _storageKeyPrefix = 'tx_summary_v1_';
  static int _localIdCounter = 0;

  SharedPreferences? _prefs;
  final Map<String, List<SummaryTransactionModel>> _byUser = {};
  final StreamController<Map<String, List<SummaryTransactionModel>>> _streamController =
      StreamController<Map<String, List<SummaryTransactionModel>>>.broadcast();

  Future<void> initialize() async {
    _prefs ??= await SharedPreferences.getInstance();
  }

  Future<void> preloadForUser(String userId) async {
    if (userId.isEmpty) return;
    await _ensurePrefs();
    _ensureUserLoaded(userId);
    if (Firebase.apps.isNotEmpty) {
      try {
        final snapshot = await FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('transaction_summary')
            .orderBy('date', descending: true)
            .get()
            .timeout(const Duration(seconds: 4));
        final remoteList = snapshot.docs
            .map((doc) => SummaryTransactionModel.fromMap(doc.id, doc.data()))
            .toList();
        final existingLocal = _byUser[userId] ?? [];
        final remoteIds = remoteList.map((e) => e.id).toSet();
        final localOnly = existingLocal
            .where((e) => e.id.startsWith('sum_') && !remoteIds.contains(e.id))
            .toList();
        final merged = [...remoteList, ...localOnly];
        _deduplicateAndSort(merged);
        _byUser[userId] = merged;
        await _saveLocal(userId);
        _streamController.add(Map.from(_byUser));
      } catch (_) {}
    }
  }

  void clearMockData() {
    _byUser.clear();
    _prefs = null;
  }

  Future<void> _ensurePrefs() async {
    _prefs ??= await SharedPreferences.getInstance();
  }

  void _ensureUserLoaded(String userId) {
    if (userId.isEmpty || _byUser.containsKey(userId)) return;
    final raw = _prefs?.getString('$_storageKeyPrefix$userId');
    if (raw == null || raw.isEmpty) {
      _byUser[userId] = [];
      return;
    }
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      final list = decoded
          .whereType<Map<String, dynamic>>()
          .map((m) => SummaryTransactionModel.fromMap(
                m['id'] as String? ?? 'sum_${DateTime.now().microsecondsSinceEpoch}',
                m,
              ))
          .toList();
      final originalCount = list.length;
      _deduplicateAndSort(list);
      _byUser[userId] = list;
      if (list.length != originalCount) {
        _saveLocal(userId);
      }
    } catch (_) {
      _byUser[userId] = [];
    }
  }

  void _deduplicateAndSort(List<SummaryTransactionModel> list) {
    final seenIds = <String>{};
    list.retainWhere((t) => t.id.isNotEmpty && seenIds.add(t.id));
    _sortTransactions(list);
  }

  void _upsertEntry(String userId, SummaryTransactionModel entry) {
    final list = _byUser.putIfAbsent(userId, () => []);
    final idx = list.indexWhere((t) => t.id == entry.id);
    if (idx != -1) {
      list[idx] = entry;
    } else {
      list.insert(0, entry);
    }
    _deduplicateAndSort(list);
  }

  void _sortTransactions(List<SummaryTransactionModel> list) {
    list.sort((a, b) {
      final dateComp = b.date.compareTo(a.date);
      if (dateComp != 0) return dateComp;
      return b.createdAt.compareTo(a.createdAt);
    });
  }

  Future<void> _saveLocal(String userId) async {
    await _ensurePrefs();
    final list = _byUser[userId] ?? [];
    final encoded = jsonEncode(list.map((e) => e.toJsonMap()).toList());
    await _prefs?.setString('$_storageKeyPrefix$userId', encoded);
  }

  List<SummaryTransactionModel> getCachedTransactions(String userId) {
    _ensureUserLoaded(userId);
    final list = List<SummaryTransactionModel>.from(_byUser[userId] ?? []);
    _deduplicateAndSort(list);
    return list;
  }

  bool hasTransferredGroupTransaction(String userId, String sourceTransactionId) {
    if (sourceTransactionId.isEmpty) return false;
    _ensureUserLoaded(userId);
    final list = _byUser[userId] ?? [];
    return list.any((t) => t.sourceTransactionId == sourceTransactionId);
  }

  Set<String> getTransferredSourceTransactionIds(String userId) {
    _ensureUserLoaded(userId);
    return (_byUser[userId] ?? [])
        .map((t) => t.sourceTransactionId)
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet();
  }

  Stream<List<SummaryTransactionModel>> streamTransactions(String userId) {
    final controller = StreamController<List<SummaryTransactionModel>>();
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? remoteSub;
    StreamSubscription<Map<String, List<SummaryTransactionModel>>>? localSub;

    void emitCurrent() {
      if (!controller.isClosed) {
        controller.add(getCachedTransactions(userId));
      }
    }

    controller.onListen = () async {
      await _ensurePrefs();
      emitCurrent();

      localSub = _streamController.stream.listen((map) {
        if (!controller.isClosed) {
          final list = List<SummaryTransactionModel>.from(
            map[userId] ?? _byUser[userId] ?? [],
          );
          _deduplicateAndSort(list);
          controller.add(list);
        }
      });

      if (Firebase.apps.isNotEmpty) {
        try {
          remoteSub = FirebaseFirestore.instance
              .collection('users')
              .doc(userId)
              .collection('transaction_summary')
              .orderBy('date', descending: true)
              .snapshots()
              .listen(
            (snapshot) {
              final remoteList = snapshot.docs
                  .map((doc) =>
                      SummaryTransactionModel.fromMap(doc.id, doc.data()))
                  .toList();
              // Preserve any offline/local pending entries whose IDs aren't in Firestore yet
              final existingLocal = _byUser[userId] ?? [];
              final remoteIds = remoteList.map((e) => e.id).toSet();
              final localOnly = existingLocal
                  .where((e) => e.id.startsWith('sum_') && !remoteIds.contains(e.id))
                  .toList();
              final merged = [...remoteList, ...localOnly];
              _deduplicateAndSort(merged);
              _byUser[userId] = merged;
              _saveLocal(userId);
              if (!controller.isClosed) {
                controller.add(List<SummaryTransactionModel>.from(merged));
              }
            },
            onError: (_) {
              // If Firestore rules reject read/write, keep serving live local cache smoothly
              emitCurrent();
            },
          );
        } catch (_) {
          emitCurrent();
        }
      }
    };

    controller.onCancel = () async {
      await remoteSub?.cancel();
      await localSub?.cancel();
      await controller.close();
    };

    return controller.stream;
  }

  Future<SummaryTransactionModel> addTransaction({
    required String userId,
    required String title,
    required double amount,
    required String categoryId,
    required DateTime date,
    String type = 'expense',
    String note = '',
    String? sourceGroupId,
    String? sourceGroupName,
    String? sourceTransactionId,
  }) async {
    await _ensurePrefs();
    _ensureUserLoaded(userId);

    final now = DateTime.now();
    final cleanTitle = title.trim();
    final cleanAmount = amount.abs();

    if (sourceTransactionId != null && sourceTransactionId.isNotEmpty) {
      final list = _byUser[userId] ?? [];
      final existingIdx =
          list.indexWhere((t) => t.sourceTransactionId == sourceTransactionId);
      if (existingIdx != -1) {
        final existing = list[existingIdx];
        await updateTransaction(
          userId: userId,
          existing: existing,
          title: cleanTitle,
          amount: cleanAmount,
          categoryId: categoryId,
          date: date,
          type: type,
          note: note,
        );
        return _byUser[userId]!.firstWhere(
          (t) => t.id == existing.id,
          orElse: () => existing,
        );
      }
    }

    final id = 'sum_${now.microsecondsSinceEpoch}_${++_localIdCounter}';
    final entry = SummaryTransactionModel(
      id: id,
      userId: userId,
      title: cleanTitle,
      amount: cleanAmount,
      categoryId: TransactionCategory.byId(categoryId).id,
      type: type == 'refund' ? 'refund' : 'expense',
      date: date,
      note: note.trim(),
      sourceGroupId: sourceGroupId,
      sourceGroupName: sourceGroupName,
      sourceTransactionId: sourceTransactionId,
      createdAt: now,
      updatedAt: now,
    );

    SuggestionService.instance.recordDescription(cleanTitle);

    if (Firebase.apps.isNotEmpty) {
      try {
        final col = FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('transaction_summary');
        final docRef = col.doc();
        final remoteEntry = entry.copyWith(id: docRef.id);
        await docRef.set(remoteEntry.toMap());
        _upsertEntry(userId, remoteEntry);
        await _saveLocal(userId);
        _streamController.add(Map.from(_byUser));
        return remoteEntry;
      } catch (_) {}
    }

    _upsertEntry(userId, entry);
    await _saveLocal(userId);
    _streamController.add(Map.from(_byUser));
    return entry;
  }

  Future<void> updateTransaction({
    required String userId,
    required SummaryTransactionModel existing,
    required String title,
    required double amount,
    required String categoryId,
    required DateTime date,
    String type = 'expense',
    String note = '',
  }) async {
    await _ensurePrefs();
    _ensureUserLoaded(userId);

    final cleanTitle = title.trim();
    final updated = existing.copyWith(
      title: cleanTitle,
      amount: amount.abs(),
      categoryId: TransactionCategory.byId(categoryId).id,
      type: type == 'refund' ? 'refund' : 'expense',
      date: date,
      note: note.trim(),
      updatedAt: DateTime.now(),
    );

    SuggestionService.instance.recordDescription(cleanTitle);

    if (Firebase.apps.isNotEmpty) {
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('transaction_summary')
            .doc(existing.id)
            .set(updated.toMap(), SetOptions(merge: true));
      } catch (_) {}
    }

    final list = _byUser.putIfAbsent(userId, () => []);
    final idx = list.indexWhere((t) => t.id == existing.id);
    if (idx != -1) {
      list[idx] = updated;
    } else {
      list.add(updated);
    }
    _sortTransactions(list);
    await _saveLocal(userId);
    _streamController.add(Map.from(_byUser));
  }

  Future<void> deleteTransaction({
    required String userId,
    required String transactionId,
    bool syncGroup = true,
  }) async {
    await _ensurePrefs();
    _ensureUserLoaded(userId);

    final list = _byUser.putIfAbsent(userId, () => []);
    final existingIdx = list.indexWhere((t) => t.id == transactionId);
    SummaryTransactionModel? removedEntry =
        existingIdx != -1 ? list[existingIdx] : null;

    if (Firebase.apps.isNotEmpty) {
      try {
        final docRef = FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('transaction_summary')
            .doc(transactionId);
        if (removedEntry == null && syncGroup) {
          final snap = await docRef.get();
          if (snap.exists && snap.data() != null) {
            removedEntry =
                SummaryTransactionModel.fromMap(snap.id, snap.data()!);
          }
        }
        await docRef.delete();
      } catch (_) {}
    }

    list.removeWhere((t) => t.id == transactionId);
    await _saveLocal(userId);
    _streamController.add(Map.from(_byUser));

    if (syncGroup &&
        removedEntry != null &&
        removedEntry.sourceGroupId != null &&
        removedEntry.sourceGroupId!.isNotEmpty &&
        removedEntry.sourceTransactionId != null &&
        removedEntry.sourceTransactionId!.isNotEmpty) {
      await ExpenseService.instance.deleteTransactionById(
        groupId: removedEntry.sourceGroupId!,
        transactionId: removedEntry.sourceTransactionId!,
        syncSummary: false,
      );
    }
  }

  /// Removes any summary entry linked to [sourceTransactionId] without
  /// re-triggering group deletion.
  Future<void> deleteBySourceTransactionId({
    required String userId,
    required String sourceTransactionId,
  }) async {
    if (userId.isEmpty || sourceTransactionId.isEmpty) return;
    await _ensurePrefs();
    _ensureUserLoaded(userId);

    final matchingIds = (_byUser[userId] ?? [])
        .where((t) => t.sourceTransactionId == sourceTransactionId)
        .map((t) => t.id)
        .toList();
    for (final sumId in matchingIds) {
      await deleteTransaction(
        userId: userId,
        transactionId: sumId,
        syncGroup: false,
      );
    }
  }

  /// Updates the group metadata on any Summary entry linked to [sourceTransactionId]
  /// after the underlying transaction has been moved to another group.
  Future<void> updateMovedGroupReference({
    required String userId,
    required String sourceTransactionId,
    required String targetGroupId,
    required String targetGroupName,
  }) async {
    if (userId.isEmpty || sourceTransactionId.isEmpty) return;
    await _ensurePrefs();
    _ensureUserLoaded(userId);

    final list = _byUser.putIfAbsent(userId, () => []);
    final cleanTargetName = targetGroupName.trim();
    var changed = false;

    for (var i = 0; i < list.length; i++) {
      final entry = list[i];
      if (entry.sourceTransactionId == sourceTransactionId) {
        final updated = entry.copyWith(
          sourceGroupId: targetGroupId,
          sourceGroupName: cleanTargetName,
          updatedAt: DateTime.now(),
        );
        list[i] = updated;
        changed = true;

        if (Firebase.apps.isNotEmpty) {
          try {
            await FirebaseFirestore.instance
                .collection('users')
                .doc(userId)
                .collection('transaction_summary')
                .doc(entry.id)
                .set(updated.toMap(), SetOptions(merge: true));
          } catch (_) {}
        }
      }
    }

    if (changed) {
      await _saveLocal(userId);
      _streamController.add(Map.from(_byUser));
    }
  }

  /// Start of ISO calendar week (Monday 00:00:00) for [referenceDate].
  static DateTime startOfWeek(DateTime referenceDate) {
    final dayStart = DateTime(referenceDate.year, referenceDate.month, referenceDate.day);
    return dayStart.subtract(Duration(days: dayStart.weekday - 1));
  }

  static bool isInSameWeek(DateTime date, DateTime referenceDate) {
    final start = startOfWeek(referenceDate);
    final endExclusive = start.add(const Duration(days: 7));
    final target = DateTime(date.year, date.month, date.day);
    return !target.isBefore(start) && target.isBefore(endExclusive);
  }

  static bool isInSameMonth(DateTime date, DateTime referenceDate) {
    return date.year == referenceDate.year && date.month == referenceDate.month;
  }

  static bool isInSameYear(DateTime date, DateTime referenceDate) {
    return date.year == referenceDate.year;
  }

  static List<SummaryTransactionModel> filterByPeriod(
    List<SummaryTransactionModel> entries,
    SummaryPeriod period, {
    DateTime? referenceNow,
  }) {
    final now = referenceNow ?? DateTime.now();
    switch (period) {
      case SummaryPeriod.week:
        return entries.where((e) => isInSameWeek(e.date, now)).toList();
      case SummaryPeriod.month:
        return entries.where((e) => isInSameMonth(e.date, now)).toList();
      case SummaryPeriod.year:
        return entries.where((e) => isInSameYear(e.date, now)).toList();
      case SummaryPeriod.lifetime:
        return List<SummaryTransactionModel>.from(entries);
    }
  }

  static double sumSignedAmount(List<SummaryTransactionModel> entries) {
    double total = 0.0;
    for (final e in entries) {
      total += e.signedAmount;
    }
    return total;
  }

  static List<PeriodOption> buildWeeklyOptions(
    List<SummaryTransactionModel> entries, {
    DateTime? referenceNow,
    int minWeeks = 12,
  }) {
    final now = referenceNow ?? DateTime.now();
    final currentWeekStart = startOfWeek(now);
    final Set<DateTime> starts = {
      for (int i = 0; i < minWeeks; i++)
        currentWeekStart.subtract(Duration(days: 7 * i)),
    };
    for (final e in entries) {
      final ws = startOfWeek(e.date);
      if (!ws.isAfter(currentWeekStart)) starts.add(ws);
    }

    final sorted = starts.toList()..sort((a, b) => b.compareTo(a));
    return sorted.map((ws) {
      final we = ws.add(const Duration(days: 6));
      final matches = entries.where((e) => isInSameWeek(e.date, ws)).toList();
      final total = sumSignedAmount(matches);
      final isCurrent = ws == currentWeekStart;
      final isLast =
          ws == currentWeekStart.subtract(const Duration(days: 7));
      final rangeStr =
          '${DateFormat('d MMM').format(ws)} – ${DateFormat('d MMM yyyy').format(we)}';
      final title = isCurrent
          ? 'This Week'
          : (isLast ? 'Last Week' : rangeStr);
      return PeriodOption(
        anchorDate: ws,
        title: title,
        subtitle: isCurrent || isLast ? rangeStr : '${matches.length} entries',
        total: total,
        count: matches.length,
        isCurrent: isCurrent,
      );
    }).toList();
  }

  static List<PeriodOption> buildMonthlyOptions(
    List<SummaryTransactionModel> entries, {
    DateTime? referenceNow,
    int minMonths = 12,
  }) {
    final now = referenceNow ?? DateTime.now();
    final currentMonth = DateTime(now.year, now.month, 1);
    final Set<DateTime> months = {
      for (int i = 0; i < minMonths; i++)
        DateTime(now.year, now.month - i, 1),
    };
    for (final e in entries) {
      final m = DateTime(e.date.year, e.date.month, 1);
      if (!m.isAfter(currentMonth)) months.add(m);
    }

    final sorted = months.toList()..sort((a, b) => b.compareTo(a));
    return sorted.map((m) {
      final matches = entries.where((e) => isInSameMonth(e.date, m)).toList();
      final total = sumSignedAmount(matches);
      final isCurrent = m.year == now.year && m.month == now.month;
      return PeriodOption(
        anchorDate: m,
        title: DateFormat('MMMM yyyy').format(m),
        subtitle: isCurrent ? 'Current Month' : '${matches.length} entries',
        total: total,
        count: matches.length,
        isCurrent: isCurrent,
      );
    }).toList();
  }

  static List<PeriodOption> buildYearlyOptions(
    List<SummaryTransactionModel> entries, {
    DateTime? referenceNow,
    int minYears = 5,
  }) {
    final now = referenceNow ?? DateTime.now();
    final Set<int> years = {
      for (int i = 0; i < minYears; i++) now.year - i,
    };
    for (final e in entries) {
      if (e.date.year <= now.year) years.add(e.date.year);
    }

    final sorted = years.toList()..sort((a, b) => b.compareTo(a));
    return sorted.map((y) {
      final anchor = DateTime(y, 1, 1);
      final matches = entries.where((e) => e.date.year == y).toList();
      final total = sumSignedAmount(matches);
      final isCurrent = y == now.year;
      return PeriodOption(
        anchorDate: anchor,
        title: '$y',
        subtitle: isCurrent ? 'Current Year' : '${matches.length} entries',
        total: total,
        count: matches.length,
        isCurrent: isCurrent,
      );
    }).toList();
  }

  static SummaryTotals calculateTotals(
    List<SummaryTransactionModel> entries, {
    DateTime? referenceNow,
  }) {
    final now = referenceNow ?? DateTime.now();
    final weekStart = startOfWeek(now);
    final weekEnd = weekStart.add(const Duration(days: 6));

    double week = 0.0;
    double month = 0.0;
    double year = 0.0;
    double lifetime = 0.0;

    for (final entry in entries) {
      final val = entry.signedAmount;
      lifetime += val;
      if (isInSameYear(entry.date, now)) {
        year += val;
        if (isInSameMonth(entry.date, now)) {
          month += val;
        }
      }
      if (isInSameWeek(entry.date, now)) {
        week += val;
      }
    }

    final weekLabel =
        '${DateFormat('d MMM').format(weekStart)} - ${DateFormat('d MMM').format(weekEnd)}';
    final monthLabel = DateFormat('MMM yyyy').format(now);
    final yearLabel = DateFormat('yyyy').format(now);

    return SummaryTotals(
      weekTotal: week,
      monthTotal: month,
      yearTotal: year,
      lifetimeTotal: lifetime,
      weekLabel: weekLabel,
      monthLabel: monthLabel,
      yearLabel: yearLabel,
    );
  }

  static List<MonthlySummaryBucket> buildMonthlyHistory(
    List<SummaryTransactionModel> entries,
  ) {
    final Map<String, ({int year, int month, double total, int count})> buckets = {};
    for (final entry in entries) {
      final key = '${entry.date.year}-${entry.date.month.toString().padLeft(2, '0')}';
      final prev = buckets[key];
      if (prev == null) {
        buckets[key] = (
          year: entry.date.year,
          month: entry.date.month,
          total: entry.signedAmount,
          count: 1,
        );
      } else {
        buckets[key] = (
          year: prev.year,
          month: prev.month,
          total: prev.total + entry.signedAmount,
          count: prev.count + 1,
        );
      }
    }

    final sortedKeys = buckets.keys.toList()..sort((a, b) => b.compareTo(a));
    return sortedKeys.map((k) {
      final b = buckets[k]!;
      return MonthlySummaryBucket(
        year: b.year,
        month: b.month,
        label: DateFormat('MMMM yyyy').format(DateTime(b.year, b.month)),
        total: b.total,
        count: b.count,
      );
    }).toList();
  }

  static List<CategoryBreakdownItem> buildCategoryBreakdown(
    List<SummaryTransactionModel> periodEntries,
  ) {
    final Map<String, ({double total, int count})> map = {};
    double absSum = 0.0;

    for (final entry in periodEntries) {
      final prev = map[entry.categoryId];
      final val = entry.signedAmount;
      if (prev == null) {
        map[entry.categoryId] = (total: val, count: 1);
      } else {
        map[entry.categoryId] = (total: prev.total + val, count: prev.count + 1);
      }
    }

    for (final entry in map.values) {
      if (entry.total > 0) absSum += entry.total;
    }

    final items = map.entries.map((e) {
      final cat = TransactionCategory.byId(e.key);
      final frac = absSum > 0 && e.value.total > 0 ? (e.value.total / absSum).clamp(0.0, 1.0) : 0.0;
      return CategoryBreakdownItem(
        category: cat,
        total: e.value.total,
        count: e.value.count,
        fraction: frac,
      );
    }).toList();

    items.sort((a, b) => b.total.compareTo(a.total));
    return items;
  }
}
