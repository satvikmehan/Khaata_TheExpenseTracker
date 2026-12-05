import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/udhaar_model.dart';
import 'suggestion_service.dart';

class UdhaarPassbookEntry {
  final UdhaarPersonModel person;
  final UdhaarTransactionModel tx;
  final double runningBalance;

  const UdhaarPassbookEntry({
    required this.person,
    required this.tx,
    required this.runningBalance,
  });
}

class UdhaarContactPassbook {
  final UdhaarPersonModel person;
  final bool showPreviousPending;
  final double openingBalance;
  final List<UdhaarPassbookEntry> entries;
  final double pageClosingBalance;
  final double closingBalance;
  final int totalEntries;

  const UdhaarContactPassbook({
    required this.person,
    required this.showPreviousPending,
    required this.openingBalance,
    required this.entries,
    required this.pageClosingBalance,
    required this.closingBalance,
    required this.totalEntries,
  });
}

class UdhaarPassbookStatement {
  final String filterLabel;
  final bool isLastNMode;
  final int currentPage;
  final int totalPages;
  final int totalEntriesCount;
  final int pageStartIndex;
  final int pageEndIndex;
  final double overallClosingBalance;
  final List<UdhaarContactPassbook> contacts;

  const UdhaarPassbookStatement({
    required this.filterLabel,
    required this.isLastNMode,
    required this.currentPage,
    required this.totalPages,
    required this.totalEntriesCount,
    required this.pageStartIndex,
    required this.pageEndIndex,
    required this.overallClosingBalance,
    required this.contacts,
  });
}

class UdhaarService {
  static final UdhaarService instance = UdhaarService._internal();
  UdhaarService._internal();

  SharedPreferences? _prefs;

  // In-memory mock & local cache
  final Map<String, List<UdhaarPersonModel>> _mockPersonsByUser = {};
  final Map<String, List<UdhaarTransactionModel>> _mockTxByPerson = {};
  final Map<String, List<String>> _mockUserPersonOrders = {};

  final StreamController<Map<String, List<UdhaarPersonModel>>> _personsStreamController =
      StreamController<Map<String, List<UdhaarPersonModel>>>.broadcast();
  final StreamController<Map<String, List<UdhaarTransactionModel>>> _txStreamController =
      StreamController<Map<String, List<UdhaarTransactionModel>>>.broadcast();

  Future<void> initialize() async {
    try {
      _prefs ??= await SharedPreferences.getInstance();
    } catch (e) {
      debugPrint('SharedPreferences init note in UdhaarService: $e');
    }
  }

  void clearMockData() {
    _mockPersonsByUser.clear();
    _mockTxByPerson.clear();
    _mockUserPersonOrders.clear();
    _prefs = null;
    _personsStreamController.add({});
    _txStreamController.add({});
  }

  String _personsCacheKey(String userId) => 'udhaar_persons_cache_$userId';

  Map<String, dynamic> _personToJsonMap(UdhaarPersonModel p) => {
        'id': p.id,
        'userId': p.userId,
        'name': p.name,
        'total': p.total,
        'createdAt': p.createdAt.millisecondsSinceEpoch,
        'updatedAt': p.updatedAt.millisecondsSinceEpoch,
      };

  void _ensurePersonsLoaded(String userId) {
    if (userId.isEmpty || _mockPersonsByUser.containsKey(userId)) return;
    final raw = _prefs?.getString(_personsCacheKey(userId));
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      final list = decoded
          .whereType<Map>()
          .map((m) {
            final map = Map<String, dynamic>.from(m);
            return UdhaarPersonModel.fromMap(
              map['id'] as String? ?? '',
              map,
            );
          })
          .where((p) => p.id.isNotEmpty)
          .toList();
      _mockPersonsByUser[userId] = list;
      SuggestionService.instance.recordNames(list.map((p) => p.name));
    } catch (_) {}
  }

  Future<void> _savePersonsCache(
    String userId,
    List<UdhaarPersonModel> list,
  ) async {
    if (userId.isEmpty) return;
    try {
      _prefs ??= await SharedPreferences.getInstance();
      final encoded = jsonEncode(list.map(_personToJsonMap).toList());
      await _prefs?.setString(_personsCacheKey(userId), encoded);
    } catch (_) {}
  }

  Future<List<UdhaarPersonModel>> getPersonsOnce(String userId) async {
    await initialize();
    _ensurePersonsLoaded(userId);
    if (Firebase.apps.isNotEmpty) {
      try {
        try {
          final userDoc = await FirebaseFirestore.instance
              .collection('users')
              .doc(userId)
              .get()
              .timeout(const Duration(seconds: 3));
          final data = userDoc.data();
          final rawOrder = data?['udhaarOrder'];
          if (rawOrder is List && rawOrder.isNotEmpty) {
            final ord = rawOrder.map((e) => e.toString()).toList();
            _mockUserPersonOrders[userId] = ord;
            await _prefs?.setStringList('user_udhaar_order_$userId', ord);
          }
        } catch (_) {}

        final snapshot = await FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('udhaar_persons')
            .get()
            .timeout(const Duration(seconds: 4));
        final list = snapshot.docs
            .map((doc) => UdhaarPersonModel.fromMap(doc.id, doc.data()))
            .toList();
        final order = getCachedUserPersonOrder(userId);
        final sorted = sortPersonsByOrder(list, order);
        _mockPersonsByUser[userId] = sorted;
        SuggestionService.instance.recordNames(sorted.map((p) => p.name));
        await _savePersonsCache(userId, sorted);
        _personsStreamController.add(Map.from(_mockPersonsByUser));
        return sorted;
      } catch (e) {
        debugPrint('Udhaar getPersonsOnce note: $e');
      }
    }
    return getCachedPersons(userId);
  }

  Future<void> preloadForUser(String userId) async {
    if (userId.isEmpty) return;
    await getPersonsOnce(userId);
  }

  List<UdhaarPersonModel> sortPersonsByOrder(List<UdhaarPersonModel> persons, [List<String>? order]) {
    final sorted = List<UdhaarPersonModel>.from(persons);
    sorted.sort((a, b) {
      // 1. Primary sort: Mod of amount debt or owe (|total|) in descending order
      final modA = a.total.abs();
      final modB = b.total.abs();
      final modDiff = modB.compareTo(modA);
      if (modDiff != 0) {
        return modDiff;
      }

      // 2. Secondary sort: Most recently updated
      return b.updatedAt.compareTo(a.updatedAt);
    });

    return sorted;
  }

  List<String> getCachedUserPersonOrder(String userId) {
    if (_mockUserPersonOrders.containsKey(userId) && _mockUserPersonOrders[userId]!.isNotEmpty) {
      return _mockUserPersonOrders[userId]!;
    }
    final fromPrefs = _prefs?.getStringList('user_udhaar_order_$userId');
    if (fromPrefs != null && fromPrefs.isNotEmpty) {
      _mockUserPersonOrders[userId] = List.from(fromPrefs);
      return fromPrefs;
    }
    return [];
  }

  Future<void> saveUserPersonOrder(String userId, List<String> personIds) async {
    _mockUserPersonOrders[userId] = List.from(personIds);
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs?.setStringList('user_udhaar_order_$userId', personIds);
    } catch (_) {}

    if (Firebase.apps.isNotEmpty) {
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .set({'udhaarOrder': personIds}, SetOptions(merge: true));
      } catch (e) {
        debugPrint('Error saving udhaar order to Firestore: $e');
      }
    }
  }

  List<UdhaarPersonModel> getCachedPersons(String userId) {
    _ensurePersonsLoaded(userId);
    final list = _mockPersonsByUser[userId] ?? [];
    final order = getCachedUserPersonOrder(userId);
    return sortPersonsByOrder(list, order);
  }

  List<UdhaarTransactionModel> getCachedTransactions(String personId) {
    return List.unmodifiable(_mockTxByPerson[personId] ?? []);
  }

  Stream<List<UdhaarPersonModel>> streamPersons(String userId) {
    if (Firebase.apps.isNotEmpty) {
      try {
        return FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('udhaar_persons')
            .snapshots()
            .map((snapshot) {
          final list = snapshot.docs
              .map((doc) => UdhaarPersonModel.fromMap(doc.id, doc.data()))
              .toList();
          final order = getCachedUserPersonOrder(userId);
          final sorted = sortPersonsByOrder(list, order);
          _mockPersonsByUser[userId] = sorted;
          SuggestionService.instance.recordNames(sorted.map((p) => p.name));
          _savePersonsCache(userId, sorted);
          return sorted;
        }).handleError((e) {
          debugPrint('Udhaar persons stream error (using cache): $e');
          final fallback = _mockPersonsByUser[userId] ?? <UdhaarPersonModel>[];
          final order = getCachedUserPersonOrder(userId);
          return sortPersonsByOrder(fallback, order);
        });
      } catch (e) {
        debugPrint('Failed to attach Firestore udhaar persons stream: $e');
      }
    }

    return _personsStreamController.stream.map((map) {
      final list = List<UdhaarPersonModel>.from(map[userId] ?? []);
      final order = getCachedUserPersonOrder(userId);
      return sortPersonsByOrder(list, order);
    });
  }

  Stream<List<UdhaarTransactionModel>> streamTransactions(String userId, String personId) {
    if (Firebase.apps.isNotEmpty) {
      try {
        return FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('udhaar_persons')
            .doc(personId)
            .collection('transactions')
            .orderBy('date', descending: true)
            .snapshots()
            .map((snapshot) {
          final list = snapshot.docs
              .map((doc) => UdhaarTransactionModel.fromMap(doc.id, doc.data()))
              .toList();
          list.sort((a, b) {
            final dateComp = b.date.compareTo(a.date);
            if (dateComp != 0) return dateComp;
            return b.createdAt.compareTo(a.createdAt);
          });
          _mockTxByPerson[personId] = list;
          SuggestionService.instance.recordDescriptions(list.map((t) => t.note));
          return list;
        }).handleError((e) {
          debugPrint('Udhaar tx stream error (using cache): $e');
          return _mockTxByPerson[personId] ?? <UdhaarTransactionModel>[];
        });
      } catch (e) {
        debugPrint('Failed to attach Firestore udhaar tx stream: $e');
      }
    }

    return _txStreamController.stream.map((map) {
      final list = List<UdhaarTransactionModel>.from(map[personId] ?? []);
      list.sort((a, b) {
        final dateComp = b.date.compareTo(a.date);
        if (dateComp != 0) return dateComp;
        return b.createdAt.compareTo(a.createdAt);
      });
      return list;
    });
  }

  Future<UdhaarPersonModel> addPerson({
    required String userId,
    required String name,
  }) async {
    final now = DateTime.now();
    SuggestionService.instance.recordName(name);
    final randomSuffix = Random().nextInt(900000) + 100000;
    final personId = 'person_${now.microsecondsSinceEpoch}_$randomSuffix';

    final person = UdhaarPersonModel(
      id: personId,
      userId: userId,
      name: name.trim(),
      total: 0.0,
      createdAt: now,
      updatedAt: now,
    );

    // Update in-memory mock
    final currentList = _mockPersonsByUser[userId] ?? [];
    _mockPersonsByUser[userId] = [person, ...currentList];
    _mockTxByPerson[personId] = [];
    _savePersonsCache(userId, _mockPersonsByUser[userId]!);

    // Prepend to order list if custom order exists
    final currentOrder = getCachedUserPersonOrder(userId);
    if (currentOrder.isNotEmpty) {
      final updatedOrder = [personId, ...currentOrder.where((id) => id != personId)];
      saveUserPersonOrder(userId, updatedOrder);
    }

    _personsStreamController.add(Map.from(_mockPersonsByUser));
    _txStreamController.add(Map.from(_mockTxByPerson));

    // Persist to Firestore if available
    if (Firebase.apps.isNotEmpty) {
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('udhaar_persons')
            .doc(personId)
            .set(person.toMap());
      } catch (e) {
        debugPrint('Error saving udhaar person to Firestore: $e');
      }
    }

    return person;
  }

  Future<void> deletePerson({
    required String userId,
    required String personId,
  }) async {
    // Remove from mock
    final currentList = _mockPersonsByUser[userId] ?? [];
    _mockPersonsByUser[userId] = currentList.where((p) => p.id != personId).toList();
    _mockTxByPerson.remove(personId);
    _savePersonsCache(userId, _mockPersonsByUser[userId]!);

    final currentOrder = getCachedUserPersonOrder(userId);
    if (currentOrder.contains(personId)) {
      final updatedOrder = currentOrder.where((id) => id != personId).toList();
      saveUserPersonOrder(userId, updatedOrder);
    }
    _personsStreamController.add(Map.from(_mockPersonsByUser));
    _txStreamController.add(Map.from(_mockTxByPerson));

    if (Firebase.apps.isNotEmpty) {
      try {
        final personDoc = FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('udhaar_persons')
            .doc(personId);

        // Delete subcollection transactions
        final txDocs = await personDoc.collection('transactions').get();
        final batch = FirebaseFirestore.instance.batch();
        for (final doc in txDocs.docs) {
          batch.delete(doc.reference);
        }
        batch.delete(personDoc);
        await batch.commit();
      } catch (e) {
        debugPrint('Error deleting udhaar person from Firestore: $e');
      }
    }
  }

  Future<void> updatePersonName({
    required String userId,
    required String personId,
    required String newName,
  }) async {
    final now = DateTime.now();
    SuggestionService.instance.recordName(newName);
    final currentList = _mockPersonsByUser[userId] ?? [];
    final idx = currentList.indexWhere((p) => p.id == personId);
    if (idx != -1) {
      final updated = currentList[idx].copyWith(name: newName.trim(), updatedAt: now);
      currentList[idx] = updated;
      _mockPersonsByUser[userId] = List.from(currentList);
      _personsStreamController.add(Map.from(_mockPersonsByUser));
    }

    if (Firebase.apps.isNotEmpty) {
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('udhaar_persons')
            .doc(personId)
            .update({
          'name': newName.trim(),
          'updatedAt': Timestamp.fromDate(now),
        });
      } catch (e) {
        debugPrint('Error updating udhaar person name: $e');
      }
    }
  }

  Future<UdhaarTransactionModel> addTransaction({
    required String userId,
    required String personId,
    required String type, // '+' or '-'
    required double amount,
    required String note,
    required DateTime date,
  }) async {
    final now = DateTime.now();
    SuggestionService.instance.recordDescription(note);
    final randomSuffix = Random().nextInt(900000) + 100000;
    final txId = 'tx_${now.microsecondsSinceEpoch}_$randomSuffix';

    final tx = UdhaarTransactionModel(
      id: txId,
      personId: personId,
      userId: userId,
      type: type == '-' ? '-' : '+',
      amount: amount.abs(),
      note: note.trim(),
      date: date,
      createdAt: now,
    );

    // Update in-memory transactions
    final txList = _mockTxByPerson[personId] ?? [];
    final updatedTxList = [tx, ...txList];
    updatedTxList.sort((a, b) {
      final dateComp = b.date.compareTo(a.date);
      if (dateComp != 0) return dateComp;
      return b.createdAt.compareTo(a.createdAt);
    });
    _mockTxByPerson[personId] = updatedTxList;

    // Recalculate person total
    final personList = _mockPersonsByUser[userId] ?? [];
    final pIdx = personList.indexWhere((p) => p.id == personId);
    final double newTotal;
    if (txList.isNotEmpty) {
      newTotal = _calculateTotal(updatedTxList);
    } else if (pIdx != -1) {
      final delta = (type == '-' ? -amount.abs() : amount.abs());
      newTotal = personList[pIdx].total + delta;
    } else {
      newTotal = _calculateTotal(updatedTxList);
    }

    // Update person model in mock
    if (pIdx != -1) {
      personList[pIdx] = personList[pIdx].copyWith(
        total: newTotal,
        updatedAt: now,
      );
      _mockPersonsByUser[userId] = List.from(personList);
      _savePersonsCache(userId, _mockPersonsByUser[userId]!);
    }

    _txStreamController.add(Map.from(_mockTxByPerson));
    _personsStreamController.add(Map.from(_mockPersonsByUser));

    // Persist to Firestore if available
    if (Firebase.apps.isNotEmpty) {
      try {
        final personDoc = FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('udhaar_persons')
            .doc(personId);

        await personDoc.collection('transactions').doc(txId).set(tx.toMap());

        // Fetch all transactions from Firestore to compute exact total
        final allDocs = await personDoc.collection('transactions').get();
        final allTx = allDocs.docs
            .map((d) => UdhaarTransactionModel.fromMap(d.id, d.data()))
            .toList();
        allTx.sort((a, b) {
          final dateComp = b.date.compareTo(a.date);
          if (dateComp != 0) return dateComp;
          return b.createdAt.compareTo(a.createdAt);
        });

        _mockTxByPerson[personId] = allTx;
        final exactTotal = _calculateTotal(allTx);

        final personList = _mockPersonsByUser[userId] ?? [];
        final pIdx = personList.indexWhere((p) => p.id == personId);
        if (pIdx != -1) {
          personList[pIdx] = personList[pIdx].copyWith(
            total: exactTotal,
            updatedAt: now,
          );
          _mockPersonsByUser[userId] = List.from(personList);
          _savePersonsCache(userId, _mockPersonsByUser[userId]!);
        }

        _txStreamController.add(Map.from(_mockTxByPerson));
        _personsStreamController.add(Map.from(_mockPersonsByUser));

        await personDoc.update({
          'total': exactTotal,
          'updatedAt': Timestamp.fromDate(now),
        });

        return tx;
      } catch (e) {
        debugPrint('Error saving udhaar transaction to Firestore: $e');
      }
    }

    return tx;
  }

  Future<void> updateTransaction({
    required String userId,
    required String personId,
    required UdhaarTransactionModel oldTransaction,
    required String type, // '+' or '-'
    required double amount,
    required String note,
    required DateTime date,
  }) async {
    final now = DateTime.now();
    SuggestionService.instance.recordDescription(note);
    final updatedTx = UdhaarTransactionModel(
      id: oldTransaction.id,
      personId: personId,
      userId: userId,
      type: type == '-' ? '-' : '+',
      amount: amount.abs(),
      note: note.trim(),
      date: date,
      createdAt: oldTransaction.createdAt,
    );

    final txList = _mockTxByPerson[personId] ?? [];
    final updatedTxList = txList
        .map((t) => t.id == oldTransaction.id ? updatedTx : t)
        .toList()
      ..sort((a, b) {
        final dateComp = b.date.compareTo(a.date);
        if (dateComp != 0) return dateComp;
        return b.createdAt.compareTo(a.createdAt);
      });
    _mockTxByPerson[personId] = updatedTxList;

    final newTotal = _calculateTotal(updatedTxList);
    final personList = _mockPersonsByUser[userId] ?? [];
    final pIdx = personList.indexWhere((p) => p.id == personId);
    if (pIdx != -1) {
      personList[pIdx] = personList[pIdx].copyWith(
        total: newTotal,
        updatedAt: now,
      );
      _mockPersonsByUser[userId] = List.from(personList);
      _savePersonsCache(userId, _mockPersonsByUser[userId]!);
    }

    _txStreamController.add(Map.from(_mockTxByPerson));
    _personsStreamController.add(Map.from(_mockPersonsByUser));

    if (Firebase.apps.isNotEmpty) {
      try {
        final personDoc = FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('udhaar_persons')
            .doc(personId);

        await personDoc
            .collection('transactions')
            .doc(oldTransaction.id)
            .update({
          'type': updatedTx.type,
          'amount': updatedTx.amount,
          'note': updatedTx.note,
          'date': Timestamp.fromDate(updatedTx.date),
        });

        final allDocs = await personDoc.collection('transactions').get();
        final allTx = allDocs.docs
            .map((d) => UdhaarTransactionModel.fromMap(d.id, d.data()))
            .toList()
          ..sort((a, b) {
            final dateComp = b.date.compareTo(a.date);
            if (dateComp != 0) return dateComp;
            return b.createdAt.compareTo(a.createdAt);
          });

        _mockTxByPerson[personId] = allTx;
        final exactTotal = _calculateTotal(allTx);

        final pList = _mockPersonsByUser[userId] ?? [];
        final idx = pList.indexWhere((p) => p.id == personId);
        if (idx != -1) {
          pList[idx] = pList[idx].copyWith(total: exactTotal, updatedAt: now);
          _mockPersonsByUser[userId] = List.from(pList);
        }

        _txStreamController.add(Map.from(_mockTxByPerson));
        _personsStreamController.add(Map.from(_mockPersonsByUser));

        await personDoc.update({
          'total': exactTotal,
          'updatedAt': Timestamp.fromDate(now),
        });
      } catch (e) {
        debugPrint('Error updating udhaar transaction: $e');
      }
    }
  }

  Future<void> deleteTransaction({
    required String userId,
    required String personId,
    required String transactionId,
  }) async {
    final now = DateTime.now();
    final txList = _mockTxByPerson[personId] ?? [];
    final updatedTxList = txList.where((t) => t.id != transactionId).toList();
    _mockTxByPerson[personId] = updatedTxList;

    final newTotal = _calculateTotal(updatedTxList);

    final personList = _mockPersonsByUser[userId] ?? [];
    final pIdx = personList.indexWhere((p) => p.id == personId);
    if (pIdx != -1) {
      personList[pIdx] = personList[pIdx].copyWith(
        total: newTotal,
        updatedAt: now,
      );
      _mockPersonsByUser[userId] = List.from(personList);
      _savePersonsCache(userId, _mockPersonsByUser[userId]!);
    }

    _txStreamController.add(Map.from(_mockTxByPerson));
    _personsStreamController.add(Map.from(_mockPersonsByUser));

    if (Firebase.apps.isNotEmpty) {
      try {
        final personDoc = FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('udhaar_persons')
            .doc(personId);

        await personDoc.collection('transactions').doc(transactionId).delete();

        // Fetch all remaining transactions from Firestore to compute exact total
        final allDocs = await personDoc.collection('transactions').get();
        final allTx = allDocs.docs
            .map((d) => UdhaarTransactionModel.fromMap(d.id, d.data()))
            .toList();
        allTx.sort((a, b) {
          final dateComp = b.date.compareTo(a.date);
          if (dateComp != 0) return dateComp;
          return b.createdAt.compareTo(a.createdAt);
        });

        _mockTxByPerson[personId] = allTx;
        final exactTotal = _calculateTotal(allTx);

        final pList = _mockPersonsByUser[userId] ?? [];
        final idx = pList.indexWhere((p) => p.id == personId);
        if (idx != -1) {
          pList[idx] = pList[idx].copyWith(
            total: exactTotal,
            updatedAt: now,
          );
          _mockPersonsByUser[userId] = List.from(pList);
          _savePersonsCache(userId, _mockPersonsByUser[userId]!);
        }

        _txStreamController.add(Map.from(_mockTxByPerson));
        _personsStreamController.add(Map.from(_mockPersonsByUser));

        await personDoc.update({
          'total': exactTotal,
          'updatedAt': Timestamp.fromDate(now),
        });
      } catch (e) {
        debugPrint('Error deleting udhaar transaction: $e');
      }
    }
  }

  Future<void> syncPersonTotal({
    required String userId,
    required String personId,
    required double total,
  }) async {
    final now = DateTime.now();
    final personList = _mockPersonsByUser[userId] ?? [];
    final pIdx = personList.indexWhere((p) => p.id == personId);
    if (pIdx != -1 && (personList[pIdx].total - total).abs() > 0.001) {
      personList[pIdx] = personList[pIdx].copyWith(total: total, updatedAt: now);
      _mockPersonsByUser[userId] = List.from(personList);
      _personsStreamController.add(Map.from(_mockPersonsByUser));
    }

    if (Firebase.apps.isNotEmpty) {
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('udhaar_persons')
            .doc(personId)
            .update({
          'total': total,
          'updatedAt': Timestamp.fromDate(now),
        });
      } catch (e) {
        debugPrint('Error syncing udhaar person total: $e');
      }
    }
  }

  Future<List<UdhaarTransactionModel>> getTransactionsOnce(
    String userId,
    String personId,
  ) async {
    if (Firebase.apps.isNotEmpty) {
      try {
        final snapshot = await FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .collection('udhaar_persons')
            .doc(personId)
            .collection('transactions')
            .orderBy('date', descending: true)
            .get();
        final list = snapshot.docs
            .map((d) => UdhaarTransactionModel.fromMap(d.id, d.data()))
            .toList()
          ..sort((a, b) {
            final dateComp = b.date.compareTo(a.date);
            if (dateComp != 0) return dateComp;
            return b.createdAt.compareTo(a.createdAt);
          });
        _mockTxByPerson[personId] = list;
        return list;
      } catch (e) {
        debugPrint('Error loading udhaar transactions once: $e');
      }
    }

    final cached = List<UdhaarTransactionModel>.from(_mockTxByPerson[personId] ?? []);
    cached.sort((a, b) {
      final dateComp = b.date.compareTo(a.date);
      if (dateComp != 0) return dateComp;
      return b.createdAt.compareTo(a.createdAt);
    });
    return cached;
  }

  static const int statementPageSize = 25;

  static String _fmtNum(double amount) {
    final absAmt = amount.abs();
    return absAmt.truncateToDouble() == absAmt
        ? absAmt.toInt().toString()
        : absAmt.toStringAsFixed(2);
  }

  static String _fmtSigned(double amount) {
    if (amount > 0.001) return '₹${_fmtNum(amount)}';
    if (amount < -0.001) return '-₹${_fmtNum(amount)}';
    return '₹0';
  }

  static String _fmtWithSign(double amount) {
    if (amount > 0.001) return '+₹${_fmtNum(amount)}';
    if (amount < -0.001) return '-₹${_fmtNum(amount)}';
    return '₹0';
  }

  static double _signedTotal(Iterable<UdhaarTransactionModel> txs) {
    double sum = 0.0;
    for (final tx in txs) {
      sum += tx.type == '-' ? -tx.amount : tx.amount;
    }
    return sum;
  }

  static int _chronologicalCompare(
    UdhaarTransactionModel a,
    UdhaarTransactionModel b,
  ) {
    final d = DateTime(a.date.year, a.date.month, a.date.day)
        .compareTo(DateTime(b.date.year, b.date.month, b.date.day));
    if (d != 0) return d;
    final exactDate = a.date.compareTo(b.date);
    if (exactDate != 0) return exactDate;
    return a.createdAt.compareTo(b.createdAt);
  }

  static UdhaarPassbookStatement buildPassbookStatement({
    required Map<UdhaarPersonModel, List<UdhaarTransactionModel>> personTransactions,
    DateTime? fromDate,
    DateTime? tillDate,
    bool isSinglePerson = false,
    int? lastNEntries,
    int page = 0,
    int pageSize = statementPageSize,
  }) {
    final isLastNMode = lastNEntries != null && lastNEntries > 0;
    final now = DateTime.now();
    var start = DateTime(
      (fromDate ?? now).year,
      (fromDate ?? now).month,
      (fromDate ?? now).day,
    );
    var end = DateTime(
      (tillDate ?? now).year,
      (tillDate ?? now).month,
      (tillDate ?? now).day,
    );
    if (start.isAfter(end)) {
      final tmp = start;
      start = end;
      end = tmp;
    }

    final dateFmt = DateFormat('dd MMM yyyy');
    final filterLabel = isLastNMode
        ? 'Last $lastNEntries ${lastNEntries == 1 ? 'entry' : 'entries'}'
        : '${dateFmt.format(start)} to ${dateFmt.format(end)}';

    final Map<String, List<UdhaarTransactionModel>> priorByPersonId = {};
    final Map<String, List<UdhaarTransactionModel>> selectedByPersonId = {};

    if (isLastNMode) {
      final globalItems = <({UdhaarPersonModel person, UdhaarTransactionModel tx})>[];
      for (final entry in personTransactions.entries) {
        priorByPersonId[entry.key.id] = [];
        selectedByPersonId[entry.key.id] = [];
        for (final tx in entry.value) {
          globalItems.add((person: entry.key, tx: tx));
        }
      }
      globalItems.sort((a, b) => _chronologicalCompare(a.tx, b.tx));
      final splitIdx = max(0, globalItems.length - lastNEntries);
      for (int i = 0; i < globalItems.length; i++) {
        final item = globalItems[i];
        if (i < splitIdx) {
          priorByPersonId[item.person.id]!.add(item.tx);
        } else {
          selectedByPersonId[item.person.id]!.add(item.tx);
        }
      }
    } else {
      for (final entry in personTransactions.entries) {
        final sorted = List<UdhaarTransactionModel>.from(entry.value)
          ..sort(_chronologicalCompare);
        final prior = <UdhaarTransactionModel>[];
        final selected = <UdhaarTransactionModel>[];
        for (final tx in sorted) {
          final d = DateTime(tx.date.year, tx.date.month, tx.date.day);
          if (d.isBefore(start)) {
            prior.add(tx);
          } else if (!d.isAfter(end)) {
            selected.add(tx);
          }
        }
        priorByPersonId[entry.key.id] = prior;
        selectedByPersonId[entry.key.id] = selected;
      }
    }

    final fullContacts = <({
      UdhaarPersonModel person,
      bool hasPrior,
      double opening,
      double closing,
      List<UdhaarPassbookEntry> entries,
    })>[];

    for (final entry in personTransactions.entries) {
      final person = entry.key;
      final prior = priorByPersonId[person.id] ?? [];
      final selected = selectedByPersonId[person.id] ?? [];

      if (!isSinglePerson && selected.isEmpty) {
        continue;
      }

      final opening = _signedTotal(prior);
      double running = opening;
      final passbookEntries = <UdhaarPassbookEntry>[];
      for (final tx in selected) {
        running += tx.type == '-' ? -tx.amount : tx.amount;
        passbookEntries.add(
          UdhaarPassbookEntry(
            person: person,
            tx: tx,
            runningBalance: running,
          ),
        );
      }

      final closing = selected.isNotEmpty
          ? running
          : (prior.isNotEmpty
              ? opening
              : (entry.value.isEmpty ? person.total : 0.0));

      fullContacts.add((
        person: person,
        hasPrior: prior.isNotEmpty,
        opening: opening,
        closing: closing,
        entries: passbookEntries,
      ));
    }

    final flatEntries = <UdhaarPassbookEntry>[];
    for (final c in fullContacts) {
      flatEntries.addAll(c.entries);
    }

    final safePageSize = pageSize > 0 ? pageSize : statementPageSize;
    final totalEntriesCount = flatEntries.length;
    final totalPages = totalEntriesCount == 0
        ? 1
        : ((totalEntriesCount + safePageSize - 1) ~/ safePageSize);
    final safePage = page.clamp(0, totalPages - 1);
    final startIdx = safePage * safePageSize;
    final endIdx = min(startIdx + safePageSize, totalEntriesCount);
    final pageSlice = totalEntriesCount == 0
        ? <UdhaarPassbookEntry>[]
        : flatEntries.sublist(startIdx, endIdx);

    final pageContacts = <UdhaarContactPassbook>[];
    double overallClosing = 0.0;
    for (final c in fullContacts) {
      overallClosing += c.closing;
      final forContactOnPage =
          pageSlice.where((e) => e.person.id == c.person.id).toList();
      if (forContactOnPage.isEmpty && !isSinglePerson) {
        continue;
      }

      double pageOpening = c.opening;
      bool showPrev = c.hasPrior;
      if (forContactOnPage.isNotEmpty) {
        final firstIdxInFull = c.entries.indexOf(forContactOnPage.first);
        if (firstIdxInFull > 0) {
          pageOpening = c.entries[firstIdxInFull - 1].runningBalance;
          showPrev = true;
        }
      } else if (safePage > 0) {
        showPrev = true;
        pageOpening = c.closing;
      }

      final pageClosing = forContactOnPage.isNotEmpty
          ? forContactOnPage.last.runningBalance
          : pageOpening;

      pageContacts.add(
        UdhaarContactPassbook(
          person: c.person,
          showPreviousPending: showPrev,
          openingBalance: pageOpening,
          entries: forContactOnPage,
          pageClosingBalance: pageClosing,
          closingBalance: c.closing,
          totalEntries: c.entries.length,
        ),
      );
    }

    return UdhaarPassbookStatement(
      filterLabel: filterLabel,
      isLastNMode: isLastNMode,
      currentPage: safePage,
      totalPages: totalPages,
      totalEntriesCount: totalEntriesCount,
      pageStartIndex: totalEntriesCount == 0 ? 0 : startIdx + 1,
      pageEndIndex: endIdx,
      overallClosingBalance: overallClosing,
      contacts: pageContacts,
    );
  }

  static String buildReadableStatement({
    required Map<UdhaarPersonModel, List<UdhaarTransactionModel>> personTransactions,
    DateTime? fromDate,
    DateTime? tillDate,
    bool isSinglePerson = false,
    int? lastNEntries,
    int page = 0,
    int pageSize = statementPageSize,
  }) {
    final st = buildPassbookStatement(
      personTransactions: personTransactions,
      fromDate: fromDate,
      tillDate: tillDate,
      isSinglePerson: isSinglePerson,
      lastNEntries: lastNEntries,
      page: page,
      pageSize: pageSize,
    );

    final dateFmt = DateFormat('dd MMM yyyy');
    final buffer = StringBuffer();
    final pageNote = st.totalPages > 1
        ? ' (Page ${st.currentPage + 1} of ${st.totalPages})'
        : '';

    if (isSinglePerson && st.contacts.length == 1) {
      final contact = st.contacts.first;
      buffer.writeln('Udhaar Statement — ${contact.person.name}');
      buffer.writeln(
        '${st.isLastNMode ? 'Entries' : 'Period'}: ${st.filterLabel}$pageNote',
      );
      buffer.writeln('────────────────────');

      if (contact.showPreviousPending) {
        final prevLabel =
            st.currentPage > 0 ? 'Brought Forward' : 'Previous Pending Balance';
        buffer.writeln('• $prevLabel: ${_fmtWithSign(contact.openingBalance)}');
      }

      if (contact.entries.isEmpty) {
        buffer.writeln('No transactions in this selection.');
      } else {
        for (final e in contact.entries) {
          final sign = e.tx.type == '-' ? '-' : '+';
          final notePart =
              e.tx.note.trim().isNotEmpty ? ' (${e.tx.note.trim()})' : '';
          buffer.writeln(
            '• ${dateFmt.format(e.tx.date)} | $sign ₹${_fmtNum(e.tx.amount)}$notePart | Bal: ${_fmtSigned(e.runningBalance)}',
          );
        }
      }

      buffer.writeln('────────────────────');
      if (st.currentPage < st.totalPages - 1) {
        buffer.writeln(
          'Carried Forward (Page ${st.currentPage + 1}): ${_fmtSigned(contact.pageClosingBalance)}',
        );
      }
      final balHint = contact.closingBalance > 0.001
          ? 'You will get'
          : (contact.closingBalance < -0.001 ? 'You owe' : 'Settled');
      buffer.writeln(
        'Net Balance: ${_fmtSigned(contact.closingBalance)} ($balHint)',
      );
      buffer.write('Shared via Khaata');
      return buffer.toString();
    }

    buffer.writeln('Udhaar Statement (All Contacts)');
    buffer.writeln(
      '${st.isLastNMode ? 'Entries' : 'Period'}: ${st.filterLabel}$pageNote',
    );
    buffer.writeln('────────────────────');

    if (st.contacts.isEmpty) {
      buffer.writeln('');
      buffer.writeln('No transactions found in this selection.');
    } else {
      int contactCount = 0;
      for (final c in st.contacts) {
        contactCount++;
        final hint = c.closingBalance > 0.001
            ? 'You will get'
            : (c.closingBalance < -0.001 ? 'You owe' : 'Settled');
        buffer.writeln('');
        buffer.writeln(
          '$contactCount. ${c.person.name} (${_fmtSigned(c.closingBalance)} • $hint)',
        );
        if (c.showPreviousPending) {
          final prevLabel =
              st.currentPage > 0 ? 'Brought Forward' : 'Previous Pending Balance';
          buffer.writeln('  • $prevLabel: ${_fmtWithSign(c.openingBalance)}');
        }
        for (final e in c.entries) {
          final sign = e.tx.type == '-' ? '-' : '+';
          final notePart =
              e.tx.note.trim().isNotEmpty ? ' (${e.tx.note.trim()})' : '';
          buffer.writeln(
            '  • ${dateFmt.format(e.tx.date)} | $sign ₹${_fmtNum(e.tx.amount)}$notePart | Bal: ${_fmtSigned(e.runningBalance)}',
          );
        }
      }
    }

    buffer.writeln('');
    buffer.writeln('────────────────────');
    final shownCount = st.totalEntriesCount == 0
        ? 0
        : (st.pageEndIndex - st.pageStartIndex + 1);
    final overallHint = st.overallClosingBalance > 0.001
        ? 'You will get'
        : (st.overallClosingBalance < -0.001 ? 'You owe' : 'Settled');
    buffer.writeln('Contacts: ${st.contacts.length} | Entries: $shownCount/${st.totalEntriesCount}');
    buffer.writeln(
      'Net Balance: ${_fmtSigned(st.overallClosingBalance)} ($overallHint)',
    );
    buffer.write('Shared via Khaata');
    return buffer.toString();
  }

  double _calculateTotal(List<UdhaarTransactionModel> transactions) {
    double total = 0.0;
    for (final tx in transactions) {
      if (tx.type == '+') {
        total += tx.amount;
      } else {
        total -= tx.amount;
      }
    }
    return total;
  }
}
