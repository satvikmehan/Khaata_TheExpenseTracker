import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

class UnsettledSmsModel {
  final String id;
  final String userId;
  final String source; // 'sms' | 'email' | 'notification'
  final String sender;
  final String body;
  final double amount;
  final String type; // 'debit' | 'credit'
  final String merchantOrParty;
  final String accountHint;
  final String refId;
  final DateTime date;
  final DateTime createdAt;

  const UnsettledSmsModel({
    required this.id,
    required this.userId,
    this.source = 'sms',
    required this.sender,
    required this.body,
    required this.amount,
    required this.type,
    required this.merchantOrParty,
    this.accountHint = '',
    this.refId = '',
    required this.date,
    required this.createdAt,
  });

  bool get isDebit => type == 'debit';
  bool get isCredit => type == 'credit';
  bool get isEmail => source == 'email';
  bool get isNotification => source == 'notification';
  bool get isSms => source != 'email' && source != 'notification';

  String get sourceLabel {
    if (isEmail) return 'MAIL';
    if (isNotification) return 'NOTIF';
    return 'SMS';
  }

  String get formattedAmount {
    final absAmt = amount.abs();
    final formatter = NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹',
      decimalDigits: absAmt.truncateToDouble() == absAmt ? 0 : 2,
    );
    return formatter.format(absAmt);
  }

  String get displayTitle {
    if (merchantOrParty.trim().isNotEmpty) {
      return merchantOrParty.trim();
    }
    return isDebit ? 'Account Debit' : 'Account Credit';
  }

  String get formattedDateTime {
    return DateFormat('d MMM, h:mm a').format(date);
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'source': source,
      'sender': sender,
      'body': body,
      'amount': amount,
      'type': type,
      'merchantOrParty': merchantOrParty,
      'accountHint': accountHint,
      'refId': refId,
      'date': Timestamp.fromDate(date),
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  Map<String, dynamic> toJsonMap() {
    return {
      'id': id,
      'userId': userId,
      'source': source,
      'sender': sender,
      'body': body,
      'amount': amount,
      'type': type,
      'merchantOrParty': merchantOrParty,
      'accountHint': accountHint,
      'refId': refId,
      'dateMs': date.millisecondsSinceEpoch,
      'createdAtMs': createdAt.millisecondsSinceEpoch,
    };
  }

  factory UnsettledSmsModel.fromMap(String id, Map<String, dynamic> map) {
    DateTime parseDate(dynamic val) {
      if (val is Timestamp) return val.toDate();
      if (val is int) return DateTime.fromMillisecondsSinceEpoch(val);
      if (val is String) return DateTime.tryParse(val) ?? DateTime.now();
      return DateTime.now();
    }

    final rawAmt = map['amount'];
    final parsedAmt = rawAmt is num ? rawAmt.toDouble() : 0.0;

    return UnsettledSmsModel(
      id: id,
      userId: map['userId'] as String? ?? '',
      source: map['source'] as String? ?? 'sms',
      sender: map['sender'] as String? ?? '',
      body: map['body'] as String? ?? '',
      amount: parsedAmt,
      type: map['type'] as String? ?? 'debit',
      merchantOrParty: map['merchantOrParty'] as String? ?? '',
      accountHint: map['accountHint'] as String? ?? '',
      refId: map['refId'] as String? ?? '',
      date: map.containsKey('dateMs')
          ? DateTime.fromMillisecondsSinceEpoch((map['dateMs'] as num?)?.toInt() ?? 0)
          : parseDate(map['date']),
      createdAt: map.containsKey('createdAtMs')
          ? DateTime.fromMillisecondsSinceEpoch((map['createdAtMs'] as num?)?.toInt() ?? 0)
          : parseDate(map['createdAt']),
    );
  }
}

/// Snapshot of a recently detected or handled alert, capped to the last 10.
class RecentAlertModel {
  final UnsettledSmsModel alert;
  final String status; // 'pending' | 'added' | 'declined'
  final DateTime recordedAt;

  const RecentAlertModel({
    required this.alert,
    required this.status,
    required this.recordedAt,
  });

  String get statusLabel {
    switch (status) {
      case 'added':
        return 'Added';
      case 'declined':
        return 'Declined';
      default:
        return 'Pending';
    }
  }

  Map<String, dynamic> toJsonMap() => {
        'alert': alert.toJsonMap(),
        'status': status,
        'recordedAtMs': recordedAt.millisecondsSinceEpoch,
      };

  factory RecentAlertModel.fromJson(Map<String, dynamic> map) {
    final alertMap = Map<String, dynamic>.from(
      (map['alert'] as Map?) ?? const <String, dynamic>{},
    );
    final alert = UnsettledSmsModel.fromMap(
      alertMap['id'] as String? ?? '',
      alertMap,
    );
    return RecentAlertModel(
      alert: alert,
      status: map['status'] as String? ?? 'pending',
      recordedAt: DateTime.fromMillisecondsSinceEpoch(
        (map['recordedAtMs'] as num?)?.toInt() ??
            alert.createdAt.millisecondsSinceEpoch,
      ),
    );
  }
}
