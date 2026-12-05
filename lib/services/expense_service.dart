import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:intl/intl.dart';
import '../models/month_model.dart';
import '../models/transaction_model.dart';
import 'auth_service.dart';
import 'suggestion_service.dart';
import 'transaction_summary_service.dart';

class ExpenseService {
  static final ExpenseService instance = ExpenseService._internal();
  ExpenseService._internal();

  static int _localTxCounter = 0;

  // In-memory fallbacks for demo/local testing
  final Map<String, MonthModel> _mockActiveMonths = {};
  final Map<String, List<MonthModel>> _mockCompletedMonths = {};
  final Map<String, List<TransactionModel>> _mockTransactions = {};

  final StreamController<Map<String, MonthModel>> _mockMonthStream =
      StreamController<Map<String, MonthModel>>.broadcast();
  final StreamController<Map<String, List<TransactionModel>>> _mockTxStream =
      StreamController<Map<String, List<TransactionModel>>>.broadcast();

  String _formatMonthKey(DateTime date) {
    return DateFormat('yyyy-MM').format(date);
  }

  // Get or initialize active month for a group
  Future<MonthModel> getOrCreateActiveMonth(String groupId) async {
    final now = DateTime.now();
    final currentKey = _formatMonthKey(now);

    if (Firebase.apps.isNotEmpty) {
      try {
        final monthsRef = FirebaseFirestore.instance
            .collection('groups')
            .doc(groupId)
            .collection('months');

        // Check if there is an active month
        final activeSnapshot = await monthsRef
            .where('status', isEqualTo: 'active')
            .limit(1)
            .get();

        if (activeSnapshot.docs.isNotEmpty) {
          final doc = activeSnapshot.docs.first;
          return MonthModel.fromMap(doc.id, doc.data());
        }

        // If no active month exists, create for current calendar month
        final newMonthDoc = monthsRef.doc(currentKey);
        final existingDoc = await newMonthDoc.get();

        if (existingDoc.exists && existingDoc.data() != null) {
          return MonthModel.fromMap(existingDoc.id, existingDoc.data()!);
        }

        final defaultMonthName = DateFormat('MMMM yyyy').format(now);
        final newMonth = MonthModel(
          id: currentKey,
          name: defaultMonthName,
          total: 0.0,
          status: 'active',
          createdAt: now,
        );
        await newMonthDoc.set(newMonth.toMap());
        return newMonth;
      } catch (_) {}
    }

    // Mock fallback
    if (!_mockActiveMonths.containsKey(groupId)) {
      final defaultMonthName = DateFormat('MMMM yyyy').format(now);
      final initialMonth = MonthModel(
        id: currentKey,
        name: defaultMonthName,
        total: 0.0,
        status: 'active',
        createdAt: now,
      );
      _mockActiveMonths[groupId] = initialMonth;
      _mockTransactions['${groupId}_$currentKey'] = [];
      _mockMonthStream.add(Map.from(_mockActiveMonths));
    }
    return _mockActiveMonths[groupId]!;
  }

  // Rename an expense list anytime
  Future<void> renameList({
    required String groupId,
    required String listId,
    required String newName,
  }) async {
    final cleanName = newName.trim();
    if (cleanName.isEmpty) return;

    if (Firebase.apps.isNotEmpty) {
      try {
        final listRef = FirebaseFirestore.instance
            .collection('groups')
            .doc(groupId)
            .collection('months')
            .doc(listId);

        await listRef.update({
          'name': cleanName,
        });
      } catch (_) {}
    }

    // Mock fallback
    final active = _mockActiveMonths[groupId];
    if (active != null && active.id == listId) {
      _mockActiveMonths[groupId] = active.copyWith(name: cleanName);
      _mockMonthStream.add(Map.from(_mockActiveMonths));
    } else {
      final history = _mockCompletedMonths[groupId];
      if (history != null) {
        final idx = history.indexWhere((m) => m.id == listId);
        if (idx != -1) {
          history[idx] = history[idx].copyWith(name: cleanName);
        }
      }
    }
  }

  // Stream active month
  Stream<MonthModel?> streamActiveMonth(String groupId) {
    if (Firebase.apps.isNotEmpty) {
      try {
        return FirebaseFirestore.instance
            .collection('groups')
            .doc(groupId)
            .collection('months')
            .where('status', isEqualTo: 'active')
            .limit(1)
            .snapshots()
            .map((snapshot) {
          if (snapshot.docs.isNotEmpty) {
            final doc = snapshot.docs.first;
            return MonthModel.fromMap(doc.id, doc.data());
          }
          return null;
        });
      } catch (_) {}
    }

    return _mockMonthStream.stream.map((map) => map[groupId]);
  }

  // Get cached transactions synchronously for initialData
  List<TransactionModel> getCachedTransactions(String groupId, String monthId) {
    final key = '${groupId}_$monthId';
    final list = List<TransactionModel>.from(_mockTransactions[key] ?? []);
    list.sort((a, b) {
      final dateComp = b.date.compareTo(a.date);
      if (dateComp != 0) return dateComp;
      return b.createdAt.compareTo(a.createdAt);
    });
    return list;
  }

  // Stream transactions for a specific month
  Stream<List<TransactionModel>> streamTransactions(
    String groupId,
    String monthId,
  ) async* {
    if (Firebase.apps.isNotEmpty) {
      try {
        yield* FirebaseFirestore.instance
            .collection('groups')
            .doc(groupId)
            .collection('months')
            .doc(monthId)
            .collection('transactions')
            .orderBy('date', descending: true)
            .snapshots()
            .map((snapshot) {
          final list = snapshot.docs
              .map((doc) => TransactionModel.fromMap(doc.id, doc.data()))
              .toList();
          // Secondary sort newest createdAt first for transactions on the same date
          list.sort((a, b) {
            final dateComp = b.date.compareTo(a.date);
            if (dateComp != 0) return dateComp;
            return b.createdAt.compareTo(a.createdAt);
          });
          SuggestionService.instance.recordDescriptions(list.map((t) => t.name));
          SuggestionService.instance.recordNames(
            list.expand((t) => t.receivedEntries.map((e) => e.fromName)),
          );
          return list;
        });
        return;
      } catch (_) {}
    }

    final key = '${groupId}_$monthId';
    yield getCachedTransactions(groupId, monthId);
    yield* _mockTxStream.stream.map((map) {
      final list = List<TransactionModel>.from(map[key] ?? []);
      list.sort((a, b) {
        final dateComp = b.date.compareTo(a.date);
        if (dateComp != 0) return dateComp;
        return b.createdAt.compareTo(a.createdAt);
      });
      return list;
    });
  }

  // Fetch transactions once for a specific month
  Future<List<TransactionModel>> getTransactionsOnce(
    String groupId,
    String monthId,
  ) async {
    if (Firebase.apps.isNotEmpty) {
      try {
        final snapshot = await FirebaseFirestore.instance
            .collection('groups')
            .doc(groupId)
            .collection('months')
            .doc(monthId)
            .collection('transactions')
            .orderBy('date', descending: true)
            .get();
        final list = snapshot.docs
            .map((doc) => TransactionModel.fromMap(doc.id, doc.data()))
            .toList();
        list.sort((a, b) {
          final dateComp = b.date.compareTo(a.date);
          if (dateComp != 0) return dateComp;
          return b.createdAt.compareTo(a.createdAt);
        });
        return list;
      } catch (_) {}
    }

    final key = '${groupId}_$monthId';
    final list = List<TransactionModel>.from(_mockTransactions[key] ?? []);
    list.sort((a, b) {
      final dateComp = b.date.compareTo(a.date);
      if (dateComp != 0) return dateComp;
      return b.createdAt.compareTo(a.createdAt);
    });
    return list;
  }

  /// Fetch all transactions across active and archived/completed months of a group.
  Future<List<TransactionModel>> getAllGroupTransactionsOnce(String groupId) async {
    final Map<String, TransactionModel> byId = {};

    if (Firebase.apps.isNotEmpty) {
      try {
        final monthsSnap = await FirebaseFirestore.instance
            .collection('groups')
            .doc(groupId)
            .collection('months')
            .get();
        for (final monthDoc in monthsSnap.docs) {
          final txSnap = await monthDoc.reference
              .collection('transactions')
              .orderBy('date', descending: true)
              .get();
          for (final doc in txSnap.docs) {
            byId[doc.id] = TransactionModel.fromMap(doc.id, doc.data());
          }
        }
        final remoteList = byId.values.toList()
          ..sort((a, b) {
            final d = b.date.compareTo(a.date);
            return d != 0 ? d : b.createdAt.compareTo(a.createdAt);
          });
        return remoteList;
      } catch (_) {}
    }

    final prefix = '${groupId}_';
    for (final entry in _mockTransactions.entries) {
      if (entry.key.startsWith(prefix)) {
        for (final tx in entry.value) {
          byId[tx.id] = tx;
        }
      }
    }

    final list = byId.values.toList()
      ..sort((a, b) {
        final d = b.date.compareTo(a.date);
        return d != 0 ? d : b.createdAt.compareTo(a.createdAt);
      });
    return list;
  }

  // Add transaction and update monthly total
  Future<TransactionModel> addTransaction({
    required String groupId,
    required String monthId,
    required String name,
    required double amount,
    double receivedAmount = 0.0,
    List<ReceivedEntry> receivedEntries = const [],
    required String type, // 'expense' | 'withdrawal'
    required DateTime date,
    required String createdBy,
  }) async {
    final now = DateTime.now();
    final cleanEntries = receivedEntries.where((e) => e.amount > 0).toList();
    SuggestionService.instance.recordDescription(name);
    SuggestionService.instance.recordNames(cleanEntries.map((e) => e.fromName));
    final cleanReceived = cleanEntries.isNotEmpty
        ? cleanEntries.fold(0.0, (s, e) => s + e.amount)
        : (receivedAmount < 0 ? 0.0 : receivedAmount);

    if (Firebase.apps.isNotEmpty) {
      try {
        final monthRef = FirebaseFirestore.instance
            .collection('groups')
            .doc(groupId)
            .collection('months')
            .doc(monthId);

        final txRef = monthRef.collection('transactions').doc();

        final tx = TransactionModel(
          id: txRef.id,
          name: name.trim(),
          amount: amount,
          receivedAmount: cleanReceived,
          receivedEntries: cleanEntries,
          type: type,
          date: date,
          createdBy: createdBy,
          createdAt: now,
        );

        // Run batch or transaction to update total accurately
        await FirebaseFirestore.instance.runTransaction((transaction) async {
          final monthSnap = await transaction.get(monthRef);
          final currentTotal = (monthSnap.data()?['total'] as num?)?.toDouble() ?? 0.0;
          final newTotal = currentTotal + tx.signedAmount;

          transaction.set(txRef, tx.toMap());
          transaction.update(monthRef, {'total': newTotal});
        });

        return tx;
      } catch (_) {}
    }

    // Mock fallback
    final key = '${groupId}_$monthId';
    final txList = _mockTransactions.putIfAbsent(key, () => []);
    final tx = TransactionModel(
      id: 'tx_${now.microsecondsSinceEpoch}_${++_localTxCounter}',
      name: name.trim(),
      amount: amount,
      receivedAmount: cleanReceived,
      receivedEntries: cleanEntries,
      type: type,
      date: date,
      createdBy: createdBy,
      createdAt: now,
    );
    txList.add(tx);

    // Calculate total: sum of net expenses - sum of net withdrawals
    double newTotal = 0.0;
    for (final item in txList) {
      newTotal += item.signedAmount;
    }

    final currentMonth = _mockActiveMonths[groupId];
    if (currentMonth != null && currentMonth.id == monthId) {
      _mockActiveMonths[groupId] = currentMonth.copyWith(total: newTotal);
      _mockMonthStream.add(Map.from(_mockActiveMonths));
    }
    _mockTxStream.add(Map.from(_mockTransactions));
    return tx;
  }

  // Delete transaction and update monthly total
  Future<void> deleteTransaction({
    required String groupId,
    required String monthId,
    required TransactionModel transaction,
    bool syncSummary = true,
  }) async {
    await _deleteTransactionRecord(
      groupId: groupId,
      monthId: monthId,
      transaction: transaction,
    );
    if (syncSummary) {
      final userId = AuthService.instance.currentUser?.id;
      if (userId != null && userId.isNotEmpty) {
        await TransactionSummaryService.instance.deleteBySourceTransactionId(
          userId: userId,
          sourceTransactionId: transaction.id,
        );
      }
    }
  }

  Future<void> _deleteTransactionRecord({
    required String groupId,
    required String monthId,
    required TransactionModel transaction,
  }) async {
    if (Firebase.apps.isNotEmpty) {
      try {
        final monthRef = FirebaseFirestore.instance
            .collection('groups')
            .doc(groupId)
            .collection('months')
            .doc(monthId);

        final txRef = monthRef.collection('transactions').doc(transaction.id);

        await FirebaseFirestore.instance.runTransaction((t) async {
          final monthSnap = await t.get(monthRef);
          final currentTotal =
              (monthSnap.data()?['total'] as num?)?.toDouble() ?? 0.0;
          final newTotal = currentTotal - transaction.signedAmount;

          t.delete(txRef);
          t.update(monthRef, {'total': newTotal});
        });
        return;
      } catch (_) {}
    }

    final key = '${groupId}_$monthId';
    final txList = _mockTransactions[key] ?? [];
    txList.removeWhere((t) => t.id == transaction.id);

    _syncMockMonthTotal(groupId, monthId);
    _mockMonthStream.add(Map.from(_mockActiveMonths));
    _mockTxStream.add(Map.from(_mockTransactions));
  }

  /// Deletes a transaction by [transactionId] across any month of [groupId].
  Future<void> deleteTransactionById({
    required String groupId,
    required String transactionId,
    bool syncSummary = true,
  }) async {
    if (groupId.isEmpty || transactionId.isEmpty) return;

    if (Firebase.apps.isNotEmpty) {
      try {
        final monthsSnap = await FirebaseFirestore.instance
            .collection('groups')
            .doc(groupId)
            .collection('months')
            .get();
        for (final monthDoc in monthsSnap.docs) {
          final txRef =
              monthDoc.reference.collection('transactions').doc(transactionId);
          final deleted =
              await FirebaseFirestore.instance.runTransaction<bool>((t) async {
            final txSnap = await t.get(txRef);
            final monthSnap = await t.get(monthDoc.reference);
            if (!txSnap.exists) return false;
            final tx = TransactionModel.fromMap(txSnap.id, txSnap.data()!);
            final currentTotal =
                (monthSnap.data()?['total'] as num?)?.toDouble() ?? 0.0;
            t.delete(txRef);
            t.update(
              monthDoc.reference,
              {'total': currentTotal - tx.signedAmount},
            );
            return true;
          });
          if (deleted) {
            if (syncSummary) {
              final userId = AuthService.instance.currentUser?.id;
              if (userId != null && userId.isNotEmpty) {
                await TransactionSummaryService.instance
                    .deleteBySourceTransactionId(
                  userId: userId,
                  sourceTransactionId: transactionId,
                );
              }
            }
            return;
          }
        }
      } catch (_) {}
    }

    final prefix = '${groupId}_';
    for (final entry in _mockTransactions.entries) {
      if (!entry.key.startsWith(prefix)) continue;
      final list = entry.value;
      final idx = list.indexWhere((t) => t.id == transactionId);
      if (idx != -1) {
        final tx = list[idx];
        final monthId = entry.key.substring(prefix.length);
        await deleteTransaction(
          groupId: groupId,
          monthId: monthId,
          transaction: tx,
          syncSummary: syncSummary,
        );
        return;
      }
    }
  }

  void _syncMockMonthTotal(String groupId, String monthId) {
    final key = '${groupId}_$monthId';
    final txList = _mockTransactions[key] ?? [];
    double newTotal = 0.0;
    for (final item in txList) {
      newTotal += item.signedAmount;
    }

    final currentMonth = _mockActiveMonths[groupId];
    if (currentMonth != null && currentMonth.id == monthId) {
      _mockActiveMonths[groupId] = currentMonth.copyWith(total: newTotal);
    } else {
      final completedList = _mockCompletedMonths[groupId];
      if (completedList != null) {
        final idx = completedList.indexWhere((m) => m.id == monthId);
        if (idx != -1) {
          completedList[idx] = completedList[idx].copyWith(total: newTotal);
        }
      }
    }
  }

  /// Move an existing transaction cleanly from [sourceGroupId]/[sourceMonthId]
  /// into the active month of [targetGroupId], preserving its id and updating
  /// both months' totals atomically.
  Future<void> moveTransactionToGroup({
    required String sourceGroupId,
    required String sourceMonthId,
    required String targetGroupId,
    required TransactionModel transaction,
  }) async {
    if (sourceGroupId == targetGroupId) return;

    final targetMonth = await getOrCreateActiveMonth(targetGroupId);

    if (Firebase.apps.isNotEmpty) {
      try {
        final sourceMonthRef = FirebaseFirestore.instance
            .collection('groups')
            .doc(sourceGroupId)
            .collection('months')
            .doc(sourceMonthId);
        final sourceTxRef = sourceMonthRef
            .collection('transactions')
            .doc(transaction.id);

        final targetMonthRef = FirebaseFirestore.instance
            .collection('groups')
            .doc(targetGroupId)
            .collection('months')
            .doc(targetMonth.id);
        final targetTxRef = targetMonthRef
            .collection('transactions')
            .doc(transaction.id);

        await FirebaseFirestore.instance.runTransaction((t) async {
          final sourceMonthSnap = await t.get(sourceMonthRef);
          final targetMonthSnap = await t.get(targetMonthRef);
          final sourceTxSnap = await t.get(sourceTxRef);
          if (!sourceTxSnap.exists) return;

          final currentSourceTotal =
              (sourceMonthSnap.data()?['total'] as num?)?.toDouble() ?? 0.0;
          final currentTargetTotal =
              (targetMonthSnap.data()?['total'] as num?)?.toDouble() ?? 0.0;

          final delta = transaction.signedAmount;
          final txData = sourceTxSnap.data() ?? transaction.toMap();

          t.set(targetTxRef, txData);
          t.delete(sourceTxRef);
          t.update(sourceMonthRef, {'total': currentSourceTotal - delta});
          t.update(targetMonthRef, {'total': currentTargetTotal + delta});
        });
        return;
      } catch (_) {}
    }

    // Mock fallback
    final sourceKey = '${sourceGroupId}_$sourceMonthId';
    final sourceList = _mockTransactions[sourceKey] ?? [];
    final removedIdx = sourceList.indexWhere((t) => t.id == transaction.id);
    if (removedIdx == -1) return;
    final movedTx = sourceList.removeAt(removedIdx);

    final targetKey = '${targetGroupId}_${targetMonth.id}';
    final targetList = _mockTransactions.putIfAbsent(targetKey, () => []);
    targetList.add(movedTx);

    _syncMockMonthTotal(sourceGroupId, sourceMonthId);
    _syncMockMonthTotal(targetGroupId, targetMonth.id);
    _mockMonthStream.add(Map.from(_mockActiveMonths));
    _mockTxStream.add(Map.from(_mockTransactions));
  }

  // Update transaction and re-calculate monthly total
  Future<void> updateTransaction({
    required String groupId,
    required String monthId,
    required TransactionModel oldTransaction,
    required String name,
    required double amount,
    double? receivedAmount,
    List<ReceivedEntry>? receivedEntries,
    required String type, // 'expense' | 'withdrawal'
    required DateTime date,
  }) async {
    final effEntries = (receivedEntries ?? oldTransaction.receivedEntries)
        .where((e) => e.amount > 0)
        .toList();
    SuggestionService.instance.recordDescription(name);
    SuggestionService.instance.recordNames(effEntries.map((e) => e.fromName));
    final double effReceived;
    if (receivedEntries != null) {
      effReceived = effEntries.fold(0.0, (s, e) => s + e.amount);
    } else if (receivedAmount != null) {
      effReceived = receivedAmount < 0 ? 0.0 : receivedAmount;
    } else {
      effReceived = oldTransaction.effectiveReceivedAmount;
    }

    final oldSigned = oldTransaction.signedAmount;
    final newNet = amount - effReceived;
    final newSigned = type == 'expense' ? newNet : -newNet;
    final diff = newSigned - oldSigned;

    if (Firebase.apps.isNotEmpty) {
      try {
        final monthRef = FirebaseFirestore.instance
            .collection('groups')
            .doc(groupId)
            .collection('months')
            .doc(monthId);

        final txRef = monthRef.collection('transactions').doc(oldTransaction.id);

        await FirebaseFirestore.instance.runTransaction((t) async {
          final monthSnap = await t.get(monthRef);
          final currentTotal = (monthSnap.data()?['total'] as num?)?.toDouble() ?? 0.0;
          final newTotal = currentTotal + diff;

          t.update(txRef, {
            'name': name.trim(),
            'amount': amount,
            'receivedAmount': effReceived,
            'receivedEntries': effEntries.map((e) => e.toMap()).toList(),
            'type': type,
            'date': Timestamp.fromDate(date),
          });
          t.update(monthRef, {'total': newTotal});
        });
        return;
      } catch (_) {}
    }

    // Mock fallback
    final key = '${groupId}_$monthId';
    final txList = _mockTransactions[key] ?? [];
    final idx = txList.indexWhere((t) => t.id == oldTransaction.id);
    if (idx != -1) {
      txList[idx] = TransactionModel(
        id: oldTransaction.id,
        name: name.trim(),
        amount: amount,
        receivedAmount: effReceived,
        receivedEntries: effEntries,
        type: type,
        date: date,
        createdBy: oldTransaction.createdBy,
        createdAt: oldTransaction.createdAt,
      );
    }

    double newTotal = 0.0;
    for (final item in txList) {
      newTotal += item.signedAmount;
    }

    final currentMonth = _mockActiveMonths[groupId];
    if (currentMonth != null && currentMonth.id == monthId) {
      _mockActiveMonths[groupId] = currentMonth.copyWith(total: newTotal);
      _mockMonthStream.add(Map.from(_mockActiveMonths));
    } else {
      final completedList = _mockCompletedMonths[groupId];
      if (completedList != null) {
        final mIdx = completedList.indexWhere((m) => m.id == monthId);
        if (mIdx != -1) {
          completedList[mIdx] = completedList[mIdx].copyWith(total: newTotal);
        }
      }
    }
    _mockTxStream.add(Map.from(_mockTransactions));
  }

  /// Updates the list of received-back entries (with payer names & amounts) and adjusts net total.
  Future<void> updateTransactionReceivedEntries({
    required String groupId,
    required String monthId,
    required TransactionModel transaction,
    required List<ReceivedEntry> receivedEntries,
  }) {
    final cleanEntries = receivedEntries.where((e) => e.amount > 0).toList();
    return updateTransaction(
      groupId: groupId,
      monthId: monthId,
      oldTransaction: transaction,
      name: transaction.name,
      amount: transaction.amount,
      receivedEntries: cleanEntries,
      type: transaction.type,
      date: transaction.date,
    );
  }

  /// Updates how much money was received back for a specific transaction and adjusts net total.
  Future<void> updateTransactionReceivedAmount({
    required String groupId,
    required String monthId,
    required TransactionModel transaction,
    required double receivedAmount,
  }) {
    final clean = receivedAmount < 0 ? 0.0 : receivedAmount;
    final entries = clean > 0
        ? [
            ReceivedEntry(
              id: 'rec_${DateTime.now().microsecondsSinceEpoch}',
              fromName: '',
              amount: clean,
              date: DateTime.now(),
            ),
          ]
        : <ReceivedEntry>[];
    return updateTransactionReceivedEntries(
      groupId: groupId,
      monthId: monthId,
      transaction: transaction,
      receivedEntries: entries,
    );
  }

  Future<void> syncMonthTotal({
    required String groupId,
    required String monthId,
    required double total,
  }) async {
    final currentMonth = _mockActiveMonths[groupId];
    if (currentMonth != null && currentMonth.id == monthId) {
      if ((currentMonth.total - total).abs() > 0.001) {
        _mockActiveMonths[groupId] = currentMonth.copyWith(total: total);
        _mockMonthStream.add(Map.from(_mockActiveMonths));
      }
    } else {
      final completedList = _mockCompletedMonths[groupId];
      if (completedList != null) {
        final mIdx = completedList.indexWhere((m) => m.id == monthId);
        if (mIdx != -1) {
          final oldM = completedList[mIdx];
          if ((oldM.total - total).abs() > 0.001) {
            completedList[mIdx] = oldM.copyWith(total: total);
          }
        }
      }
    }
    if (Firebase.apps.isNotEmpty) {
      try {
        await FirebaseFirestore.instance
            .collection('groups')
            .doc(groupId)
            .collection('months')
            .doc(monthId)
            .update({'total': total});
      } catch (_) {}
    }
  }

  // Stream any month document by ID
  Stream<MonthModel?> streamMonth(String groupId, String monthId) {
    if (Firebase.apps.isNotEmpty) {
      try {
        return FirebaseFirestore.instance
            .collection('groups')
            .doc(groupId)
            .collection('months')
            .doc(monthId)
            .snapshots()
            .map((doc) => doc.exists && doc.data() != null
                ? MonthModel.fromMap(doc.id, doc.data()!)
                : null);
      } catch (_) {}
    }

    return _mockMonthStream.stream.map((map) {
      if (map[groupId]?.id == monthId) {
        return map[groupId];
      }
      final completed = _mockCompletedMonths[groupId];
      return completed?.firstWhere(
        (m) => m.id == monthId,
        orElse: () => MonthModel(
          id: monthId,
          total: 0.0,
          status: 'done',
          createdAt: DateTime.now(),
        ),
      );
    });
  }

  // Delete a completed month and all its transactions from history
  Future<void> deleteCompletedMonth({
    required String groupId,
    required String monthId,
  }) async {
    if (Firebase.apps.isNotEmpty) {
      try {
        final monthRef = FirebaseFirestore.instance
            .collection('groups')
            .doc(groupId)
            .collection('months')
            .doc(monthId);

        final txSnapshots = await monthRef.collection('transactions').get();
        final batch = FirebaseFirestore.instance.batch();
        for (final doc in txSnapshots.docs) {
          batch.delete(doc.reference);
        }
        batch.delete(monthRef);
        await batch.commit();
        return;
      } catch (_) {}
    }

    _mockCompletedMonths[groupId]?.removeWhere((m) => m.id == monthId);
    _mockTransactions.remove('${groupId}_$monthId');
  }

  // Mark List Done: archives current list and starts a fresh active list with ₹0
  Future<MonthModel> markListDone({
    required String groupId,
    required String currentListId,
    String? nextListName,
  }) async {
    final now = DateTime.now();
    final nextListKey = 'list_${now.millisecondsSinceEpoch}';
    final defaultMonthName = DateFormat('MMMM yyyy').format(now);
    final name = nextListName?.trim().isNotEmpty == true ? nextListName!.trim() : defaultMonthName;

    if (Firebase.apps.isNotEmpty) {
      try {
        final monthsCollection = FirebaseFirestore.instance
            .collection('groups')
            .doc(groupId)
            .collection('months');

        final currentListRef = monthsCollection.doc(currentListId);
        final nextListRef = monthsCollection.doc(nextListKey);

        final batch = FirebaseFirestore.instance.batch();

        // 1. Mark current list as done
        batch.update(currentListRef, {
          'status': 'done',
          'completedAt': Timestamp.fromDate(now),
        });

        // 2. Create fresh active list with total 0
        final nextList = MonthModel(
          id: nextListKey,
          name: name,
          total: 0.0,
          status: 'active',
          createdAt: now,
        );
        batch.set(nextListRef, nextList.toMap());

        await batch.commit();
        return nextList;
      } catch (_) {}
    }

    // Mock fallback
    final active = _mockActiveMonths[groupId];
    if (active != null) {
      final completed = MonthModel(
        id: active.id,
        name: active.name,
        total: active.total,
        status: 'done',
        createdAt: active.createdAt,
        completedAt: now,
      );
      final history = _mockCompletedMonths.putIfAbsent(groupId, () => []);
      history.insert(0, completed);

      final nextList = MonthModel(
        id: nextListKey,
        name: name,
        total: 0.0,
        status: 'active',
        createdAt: now,
      );
      _mockActiveMonths[groupId] = nextList;
      _mockTransactions['${groupId}_$nextListKey'] = [];

      _mockMonthStream.add(Map.from(_mockActiveMonths));
      _mockTxStream.add(Map.from(_mockTransactions));
      return nextList;
    }

    return MonthModel(
      id: nextListKey,
      name: name,
      total: 0.0,
      status: 'active',
      createdAt: now,
    );
  }

  // Backwards compatibility alias for markListDone
  Future<MonthModel> markMonthDone({
    required String groupId,
    required String currentMonthId,
  }) {
    return markListDone(groupId: groupId, currentListId: currentMonthId);
  }

  // Stream Previous / Archived Lists (status: 'done')
  Stream<List<MonthModel>> streamPreviousMonths(String groupId) {
    if (Firebase.apps.isNotEmpty) {
      try {
        return FirebaseFirestore.instance
            .collection('groups')
            .doc(groupId)
            .collection('months')
            .where('status', isEqualTo: 'done')
            .snapshots()
            .map((snapshot) {
          final list = snapshot.docs
              .map((doc) => MonthModel.fromMap(doc.id, doc.data()))
              .toList();
          list.sort((a, b) {
            final aComp = a.completedAt ?? a.createdAt;
            final bComp = b.completedAt ?? b.createdAt;
            return bComp.compareTo(aComp);
          });
          return list;
        });
      } catch (_) {}
    }

    return Stream.value(_mockCompletedMonths[groupId] ?? []);
  }

  // Restore an archived list back to the active front screen.
  // First makes the current front list go into archive (save front list first),
  // then restores the archive list in front.
  Future<void> restoreArchivedMonth({
    required String groupId,
    required String archivedMonthId,
  }) async {
    final now = DateTime.now();

    if (Firebase.apps.isNotEmpty) {
      try {
        final monthsCollection = FirebaseFirestore.instance
            .collection('groups')
            .doc(groupId)
            .collection('months');

        final archivedMonthRef = monthsCollection.doc(archivedMonthId);

        // 1. Find currently active front list(s)
        final activeSnapshot = await monthsCollection
            .where('status', isEqualTo: 'active')
            .get();

        final batch = FirebaseFirestore.instance.batch();

        // 2. Put the front list into archive first (save front list first)
        for (final doc in activeSnapshot.docs) {
          if (doc.id != archivedMonthId) {
            batch.update(doc.reference, {
              'status': 'done',
              'completedAt': Timestamp.fromDate(now),
            });
          }
        }

        // 3. Restore the chosen archived list to front screen (status: 'active')
        batch.update(archivedMonthRef, {
          'status': 'active',
          'completedAt': FieldValue.delete(),
        });

        await batch.commit();
        return;
      } catch (_) {}
    }

    // Mock fallback
    final history = _mockCompletedMonths.putIfAbsent(groupId, () => []);

    // 1. Save current front list into archive first
    final currentFront = _mockActiveMonths[groupId];
    if (currentFront != null && currentFront.id != archivedMonthId) {
      final archivedFront = currentFront.copyWith(
        status: 'done',
        completedAt: now,
      );
      history.insert(0, archivedFront);
    }

    // 2. Restore chosen archive list to front
    final idx = history.indexWhere((m) => m.id == archivedMonthId);
    if (idx != -1) {
      final oldM = history.removeAt(idx);
      final restored = oldM.copyWith(
        status: 'active',
        completedAt: null,
      );
      _mockActiveMonths[groupId] = restored;
      _mockMonthStream.add(Map.from(_mockActiveMonths));
    }
  }

  // Merge all entries of an archived month directly into current active month
  Future<void> mergeArchivedMonthEntriesIntoActive({
    required String groupId,
    required String sourceMonthId,
  }) async {
    if (Firebase.apps.isNotEmpty) {
      try {
        final activeMonth = await getOrCreateActiveMonth(groupId);
        final targetMonthId = activeMonth.id;
        if (targetMonthId == sourceMonthId) {
          await restoreArchivedMonth(groupId: groupId, archivedMonthId: sourceMonthId);
          return;
        }

        final monthsCollection = FirebaseFirestore.instance
            .collection('groups')
            .doc(groupId)
            .collection('months');

        final sourceRef = monthsCollection.doc(sourceMonthId);
        final targetRef = monthsCollection.doc(targetMonthId);

        final sourceTxs = await sourceRef.collection('transactions').get();

        final batch = FirebaseFirestore.instance.batch();
        double transferredDiff = 0.0;

        for (final doc in sourceTxs.docs) {
          final data = doc.data();
          final tx = TransactionModel.fromMap(doc.id, data);
          transferredDiff += tx.signedAmount;

          final newTxRef = targetRef.collection('transactions').doc();
          batch.set(newTxRef, data);
          batch.delete(doc.reference);
        }

        batch.delete(sourceRef);
        await batch.commit();

        final targetSnap = await targetRef.get();
        final currentTotal = (targetSnap.data()?['total'] as num?)?.toDouble() ?? 0.0;
        await targetRef.update({'total': currentTotal + transferredDiff});
        return;
      } catch (_) {}
    }

    // Mock fallback
    final history = _mockCompletedMonths[groupId] ?? [];
    final idx = history.indexWhere((m) => m.id == sourceMonthId);
    if (idx != -1) {
      history.removeAt(idx);
      final active = _mockActiveMonths[groupId];
      if (active != null) {
        final sourceKey = '${groupId}_$sourceMonthId';
        final targetKey = '${groupId}_${active.id}';
        final sourceList = _mockTransactions[sourceKey] ?? [];
        final targetList = _mockTransactions.putIfAbsent(targetKey, () => []);

        targetList.addAll(sourceList);
        _mockTransactions.remove(sourceKey);

        double newTotal = 0.0;
        for (final item in targetList) {
          newTotal += item.signedAmount;
        }

        _mockActiveMonths[groupId] = MonthModel(
          id: active.id,
          total: newTotal,
          status: 'active',
          createdAt: active.createdAt,
        );
        _mockMonthStream.add(Map.from(_mockActiveMonths));
        _mockTxStream.add(Map.from(_mockTransactions));
      }
    }
  }
}
