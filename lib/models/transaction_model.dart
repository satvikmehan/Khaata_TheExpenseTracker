import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

class ReceivedEntry {
  final String id;
  final String fromName;
  final double amount;
  final DateTime date;

  const ReceivedEntry({
    required this.id,
    required this.fromName,
    required this.amount,
    required this.date,
  });

  ReceivedEntry copyWith({
    String? id,
    String? fromName,
    double? amount,
    DateTime? date,
  }) {
    return ReceivedEntry(
      id: id ?? this.id,
      fromName: fromName ?? this.fromName,
      amount: amount ?? this.amount,
      date: date ?? this.date,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'fromName': fromName,
      'amount': amount,
      'date': Timestamp.fromDate(date),
    };
  }

  factory ReceivedEntry.fromMap(Map<String, dynamic> map) {
    DateTime parseDate(dynamic val) {
      if (val is Timestamp) return val.toDate();
      if (val is int) return DateTime.fromMillisecondsSinceEpoch(val);
      if (val is String) return DateTime.tryParse(val) ?? DateTime.now();
      return DateTime.now();
    }

    final rawAmt = map['amount'];
    final parsedAmt = rawAmt is num ? rawAmt.toDouble() : 0.0;

    return ReceivedEntry(
      id: map['id'] as String? ?? 'rec_${DateTime.now().microsecondsSinceEpoch}',
      fromName: (map['fromName'] as String? ?? '').trim(),
      amount: parsedAmt < 0 ? 0.0 : parsedAmt,
      date: parseDate(map['date']),
    );
  }
}

class TransactionModel {
  final String id;
  final String name;
  final double amount; // Spend / original entry amount
  final double receivedAmount; // Total money received back on this entry
  final List<ReceivedEntry> receivedEntries; // Individual received entries with payer name
  final String type; // 'expense' | 'withdrawal'
  final DateTime date;
  final String createdBy;
  final DateTime createdAt;

  const TransactionModel({
    required this.id,
    required this.name,
    required this.amount,
    this.receivedAmount = 0.0,
    this.receivedEntries = const [],
    required this.type,
    required this.date,
    required this.createdBy,
    required this.createdAt,
  });

  bool get isExpense => type == 'expense';
  bool get isWithdrawal => type == 'withdrawal';

  /// Effective total received back (sum of entries if present, else receivedAmount).
  double get effectiveReceivedAmount {
    if (receivedEntries.isNotEmpty) {
      return receivedEntries.fold(0.0, (total, e) => total + e.amount);
    }
    return receivedAmount;
  }

  /// True when at least one received-back amount has been recorded on this entry.
  bool get hasReceived => effectiveReceivedAmount > 0;

  /// Net amount after subtracting any received-back money.
  double get netAmount => amount - effectiveReceivedAmount;

  /// Signed net amount contributed to the list total.
  double get signedAmount => isExpense ? netAmount : -netAmount;

  static String formatCurrencyValue(double value) {
    final absVal = value.abs();
    final formatter = NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: absVal.truncateToDouble() == absVal ? 0 : 2,
    );
    final formatted = formatter.format(absVal);
    return value < 0 ? '-$formatted' : formatted;
  }

  String get formattedSpendAmount => formatCurrencyValue(amount);

  String get formattedReceivedAmount => formatCurrencyValue(effectiveReceivedAmount);

  String get receivedFromSummary {
    final names = receivedEntries
        .map((e) => e.fromName.trim())
        .where((n) => n.isNotEmpty)
        .toList();
    return names.join(', ');
  }

  String get formattedSignedAmount {
    final net = netAmount;
    final formattedAbs = formatCurrencyValue(net.abs());
    if (isExpense) {
      return net < 0 ? '-$formattedAbs' : '+$formattedAbs';
    } else {
      return net < 0 ? '+$formattedAbs' : '-$formattedAbs';
    }
  }

  // E.g. "26 Oct"
  String get dateGroupKey {
    return DateFormat('d MMM').format(date);
  }

  // Exact date string e.g. "26 Oct 2026"
  String get fullDateString {
    return DateFormat('d MMM yyyy').format(date);
  }

  TransactionModel copyWith({
    String? id,
    String? name,
    double? amount,
    double? receivedAmount,
    List<ReceivedEntry>? receivedEntries,
    String? type,
    DateTime? date,
    String? createdBy,
    DateTime? createdAt,
  }) {
    final entries = receivedEntries ?? this.receivedEntries;
    final effectiveRec = receivedEntries != null
        ? entries.fold(0.0, (s, e) => s + e.amount)
        : (receivedAmount ?? this.receivedAmount);
    return TransactionModel(
      id: id ?? this.id,
      name: name ?? this.name,
      amount: amount ?? this.amount,
      receivedAmount: effectiveRec,
      receivedEntries: entries,
      type: type ?? this.type,
      date: date ?? this.date,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'amount': amount,
      'receivedAmount': effectiveReceivedAmount,
      'receivedEntries': receivedEntries.map((e) => e.toMap()).toList(),
      'type': type,
      'date': Timestamp.fromDate(date),
      'createdBy': createdBy,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  factory TransactionModel.fromMap(String id, Map<String, dynamic> map) {
    DateTime parseDate(dynamic val) {
      if (val is Timestamp) return val.toDate();
      if (val is String) return DateTime.tryParse(val) ?? DateTime.now();
      return DateTime.now();
    }

    final rawAmount = map['amount'];
    double parsedAmount = 0.0;
    if (rawAmount is num) {
      parsedAmount = rawAmount.toDouble();
    }

    final rawEntries = map['receivedEntries'];
    final List<ReceivedEntry> parsedEntries = [];
    if (rawEntries is List) {
      for (final item in rawEntries) {
        if (item is Map) {
          final entry = ReceivedEntry.fromMap(Map<String, dynamic>.from(item));
          if (entry.amount > 0) {
            parsedEntries.add(entry);
          }
        }
      }
    }

    final rawReceived = map['receivedAmount'];
    double parsedReceived = 0.0;
    if (rawReceived is num) {
      parsedReceived = rawReceived.toDouble();
    }
    if (parsedReceived < 0) parsedReceived = 0.0;

    final txDate = parseDate(map['date']);
    if (parsedEntries.isEmpty && parsedReceived > 0) {
      parsedEntries.add(
        ReceivedEntry(
          id: 'rec_legacy',
          fromName: '',
          amount: parsedReceived,
          date: txDate,
        ),
      );
    }

    final effectiveTotalReceived = parsedEntries.isNotEmpty
        ? parsedEntries.fold(0.0, (s, e) => s + e.amount)
        : parsedReceived;

    return TransactionModel(
      id: id,
      name: map['name'] as String? ?? '',
      amount: parsedAmount,
      receivedAmount: effectiveTotalReceived,
      receivedEntries: parsedEntries,
      type: map['type'] as String? ?? 'expense',
      date: txDate,
      createdBy: map['createdBy'] as String? ?? '',
      createdAt: parseDate(map['createdAt']),
    );
  }
}
