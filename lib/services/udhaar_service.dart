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

  static ({double given, double received}) _sumTypes(Iterable<UdhaarTransactionModel> txs) {
    double given = 0.0;
    double received = 0.0;
    for (final tx in txs) {
      if (tx.type == '+') {
        given += tx.amount;
      } else {
        received += tx.amount;
      }
    }
    return (given: given, received: received);
  }

  static void _appendTxLines(
    StringBuffer buffer,
    List<UdhaarTransactionModel> txs,
    DateFormat dateFmt, {
    String indent = '',
  }) {
    for (final tx in txs) {
      final sign = tx.type == '-' ? '-' : '+';
      final notePart = tx.note.trim().isNotEmpty ? ' (${tx.note.trim()})' : '';
      buffer.writeln('$indent• ${dateFmt.format(tx.date)} | $sign ₹${_fmtNum(tx.amount)}$notePart');
    }
  }

  static String buildReadableStatement({
    required Map<UdhaarPersonModel, List<UdhaarTransactionModel>> personTransactions,
    required DateTime fromDate,
    required DateTime tillDate,
    bool isSinglePerson = false,
  }) {
    var start = DateTime(fromDate.year, fromDate.month, fromDate.day);
    var end = DateTime(tillDate.year, tillDate.month, tillDate.day);
    if (start.isAfter(end)) {
      final tmp = start;
      start = end;
      end = tmp;
    }

    final dateFmt = DateFormat('dd MMM yyyy');
    final periodStr = '${dateFmt.format(start)} to ${dateFmt.format(end)}';
    final buffer = StringBuffer();

    bool inRange(DateTime dt) {
      final d = DateTime(dt.year, dt.month, dt.day);
      return !d.isBefore(start) && !d.isAfter(end);
    }

    if (isSinglePerson && personTransactions.length == 1) {
      final entry = personTransactions.entries.first;
      final person = entry.key;
      final filtered = entry.value.where((t) => inRange(t.date)).toList()
        ..sort((a, b) => a.date.compareTo(b.date));

      final periodSums = _sumTypes(filtered);
      final overallSums = _sumTypes(entry.value);
      final currentBal = entry.value.isNotEmpty
          ? (overallSums.given - overallSums.received)
          : person.total;

      buffer.writeln('Udhaar Statement — ${person.name}');
      buffer.writeln('Period: $periodStr');
      buffer.writeln('────────────────────');

      if (filtered.isEmpty) {
        buffer.writeln('No transactions in this period.');
      } else {
        _appendTxLines(buffer, filtered, dateFmt);
      }

      buffer.writeln('────────────────────');
      buffer.writeln('Given (+): ₹${_fmtNum(periodSums.given)}');
      buffer.writeln('Received (-): ₹${_fmtNum(periodSums.received)}');
      buffer.writeln('Period Net: ${_fmtSigned(periodSums.given - periodSums.received)}');
      final balHint = currentBal > 0.001
          ? 'You will get'
          : (currentBal < -0.001 ? 'You owe' : 'Settled');
      buffer.writeln('Current Total Balance: ${_fmtSigned(currentBal)} ($balHint)');
      buffer.write('Shared via Khaata');
      return buffer.toString();
    }

    buffer.writeln('Udhaar Statement (All Contacts)');
    buffer.writeln('Period: $periodStr');
    buffer.writeln('────────────────────');

    int contactCount = 0;
    int totalTxCount = 0;
    double grandGiven = 0.0;
    double grandReceived = 0.0;

    for (final entry in personTransactions.entries) {
      final person = entry.key;
      final filtered = entry.value.where((t) => inRange(t.date)).toList()
        ..sort((a, b) => a.date.compareTo(b.date));
      if (filtered.isEmpty) continue;

      contactCount++;
      totalTxCount += filtered.length;

      final periodSums = _sumTypes(filtered);
      grandGiven += periodSums.given;
      grandReceived += periodSums.received;

      final overallSums = _sumTypes(entry.value);
      final currentBal = entry.value.isNotEmpty
          ? (overallSums.given - overallSums.received)
          : person.total;

      buffer.writeln('');
      buffer.writeln('$contactCount. ${person.name} (Current Balance: ${_fmtSigned(currentBal)})');
      _appendTxLines(buffer, filtered, dateFmt, indent: '  ');
      buffer.writeln('  Given: ₹${_fmtNum(periodSums.given)} | Received: ₹${_fmtNum(periodSums.received)}');
    }

    if (contactCount == 0) {
      buffer.writeln('No transactions found in this period.');
    }

    buffer.writeln('');
    buffer.writeln('────────────────────');
    buffer.writeln('Contacts: $contactCount | Entries: $totalTxCount');
    buffer.writeln('Total Given (+): ₹${_fmtNum(grandGiven)} | Received (-): ₹${_fmtNum(grandReceived)}');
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
