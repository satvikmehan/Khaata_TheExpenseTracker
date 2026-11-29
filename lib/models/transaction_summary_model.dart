import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class TransactionCategory {
  final String id;
  final String label;
  final IconData icon;
  final Color color;

  const TransactionCategory({
    required this.id,
    required this.label,
    required this.icon,
    required this.color,
  });

  static const TransactionCategory food = TransactionCategory(
    id: 'food',
    label: 'Food & Dining',
    icon: Icons.restaurant_rounded,
    color: Color(0xFFEA580C),
  );
  static const TransactionCategory groceries = TransactionCategory(
    id: 'groceries',
    label: 'Groceries',
    icon: Icons.shopping_basket_rounded,
    color: Color(0xFF16A34A),
  );
  static const TransactionCategory clothes = TransactionCategory(
    id: 'clothes',
    label: 'Clothes',
    icon: Icons.checkroom_rounded,
    color: Color(0xFFDB2777),
  );
  static const TransactionCategory entertainment = TransactionCategory(
    id: 'entertainment',
    label: 'Entertainment',
    icon: Icons.movie_outlined,
    color: Color(0xFF7C3AED),
  );
  static const TransactionCategory transport = TransactionCategory(
    id: 'transport',
    label: 'Travel & Commute',
    icon: Icons.directions_car_filled_outlined,
    color: Color(0xFF2563EB),
  );
  static const TransactionCategory fuel = TransactionCategory(
    id: 'fuel',
    label: 'Fuel & Charging',
    icon: Icons.local_gas_station_outlined,
    color: Color(0xFFD97706),
  );
  static const TransactionCategory bills = TransactionCategory(
    id: 'bills',
    label: 'Bills & Utilities',
    icon: Icons.receipt_long_rounded,
    color: Color(0xFF0284C7),
  );
  static const TransactionCategory rent = TransactionCategory(
    id: 'rent',
    label: 'Rent & Housing',
    icon: Icons.home_outlined,
    color: Color(0xFF4F46E5),
  );
  static const TransactionCategory health = TransactionCategory(
    id: 'health',
    label: 'Health & Medical',
    icon: Icons.medical_services_outlined,
    color: Color(0xFFDC2626),
  );
  static const TransactionCategory shopping = TransactionCategory(
    id: 'shopping',
    label: 'Shopping',
    icon: Icons.shopping_bag_outlined,
    color: Color(0xFFE11D48),
  );
  static const TransactionCategory electronics = TransactionCategory(
    id: 'electronics',
    label: 'Tech & Gadgets',
    icon: Icons.devices_outlined,
    color: Color(0xFF0F766E),
  );
  static const TransactionCategory education = TransactionCategory(
    id: 'education',
    label: 'Education',
    icon: Icons.school_outlined,
    color: Color(0xFF0369A1),
  );
  static const TransactionCategory fitness = TransactionCategory(
    id: 'fitness',
    label: 'Fitness & Diet',
    icon: Icons.fitness_center_rounded,
    color: Color(0xFF15803D),
  );
  static const TransactionCategory subscriptions = TransactionCategory(
    id: 'subscriptions',
    label: 'Subscriptions',
    icon: Icons.subscriptions_outlined,
    color: Color(0xFF9333EA),
  );
  static const TransactionCategory personalCare = TransactionCategory(
    id: 'personal_care',
    label: 'Personal Care',
    icon: Icons.spa_outlined,
    color: Color(0xFFC026D3),
  );
  static const TransactionCategory gifts = TransactionCategory(
    id: 'gifts',
    label: 'Gifts & Charity',
    icon: Icons.card_giftcard_outlined,
    color: Color(0xFFB45309),
  );
  static const TransactionCategory pets = TransactionCategory(
    id: 'pets',
    label: 'Pets',
    icon: Icons.pets_rounded,
    color: Color(0xFF65A30D),
  );
  static const TransactionCategory fees = TransactionCategory(
    id: 'fees',
    label: 'Fees & Charges',
    icon: Icons.account_balance_outlined,
    color: Color(0xFF475569),
  );
  static const TransactionCategory miscellaneous = TransactionCategory(
    id: 'miscellaneous',
    label: 'Miscellaneous',
    icon: Icons.category_outlined,
    color: Color(0xFF64748B),
  );

  static const List<TransactionCategory> all = [
    food,
    groceries,
    clothes,
    entertainment,
    transport,
    fuel,
    bills,
    rent,
    health,
    shopping,
    electronics,
    education,
    fitness,
    subscriptions,
    personalCare,
    gifts,
    pets,
    fees,
    miscellaneous,
  ];

  static TransactionCategory byId(String id) {
    final normalized = id.trim().toLowerCase();
    for (final cat in all) {
      if (cat.id == normalized) return cat;
    }
    return miscellaneous;
  }

  static TransactionCategory inferFromText(String title, {String? groupName}) {
    final text = '${title.trim()} ${groupName?.trim() ?? ''}'.toLowerCase();
    if (_matchesAny(text, ['swiggy', 'zomato', 'food', 'mess', 'dinner', 'lunch', 'breakfast', 'cafe', 'coffee', 'tea', 'chai', 'restaurant', 'pizza', 'burger', 'dosa', 'snack', 'meal', 'biryani'])) {
      return food;
    }
    if (_matchesAny(text, ['grocery', 'groceries', 'blinkit', 'zepto', 'instamart', 'bigbasket', 'milk', 'vegetable', 'fruit', 'supermarket', 'mart'])) {
      return groceries;
    }
    if (_matchesAny(text, ['cloth', 'clothes', 'shirt', 'jeans', 'shoe', 'shoes', 'tshirt', 'jacket', 'dress', 'myntra', 'ajio', 'zara', 'fashion', 'apparel'])) {
      return clothes;
    }
    if (_matchesAny(text, ['movie', 'cinema', 'pvr', 'inox', 'game', 'gaming', 'party', 'outing', 'concert', 'event', 'fun', 'entertainment'])) {
      return entertainment;
    }
    if (_matchesAny(text, ['uber', 'ola', 'rapido', 'metro', 'bus', 'train', 'flight', 'cab', 'auto', 'ticket', 'irctc', 'travel', 'toll', 'parking'])) {
      return transport;
    }
    if (_matchesAny(text, ['petrol', 'diesel', 'fuel', 'cng', 'charging', 'ev'])) {
      return fuel;
    }
    if (_matchesAny(text, ['electricity', 'water', 'wifi', 'broadband', 'recharge', 'jio', 'airtel', 'vi ', 'postpaid', 'gas', 'bill', 'utility', 'dth'])) {
      return bills;
    }
    if (_matchesAny(text, ['rent', 'maintenance', 'flat', 'room', 'pg', 'hostel', 'deposit', 'repair', 'plumber', 'electrician'])) {
      return rent;
    }
    if (_matchesAny(text, ['doctor', 'medicine', 'pharmacy', 'apollo', 'hospital', 'clinic', 'lab', 'health', 'medical', 'tablet'])) {
      return health;
    }
    if (_matchesAny(text, ['amazon', 'flipkart', 'meesho', 'shopping', 'order'])) {
      return shopping;
    }
    if (_matchesAny(text, ['phone', 'laptop', 'charger', 'cable', 'earphone', 'headphone', 'keyboard', 'mouse', 'tech', 'gadget', 'electronic'])) {
      return electronics;
    }
    if (_matchesAny(text, ['book', 'course', 'udemy', 'coursera', 'tuition', 'exam', 'college', 'school', 'stationery', 'notebook', 'pen'])) {
      return education;
    }
    if (_matchesAny(text, ['gym', 'diet', 'protein', 'whey', 'Creatine', 'yoga', 'sport', 'badminton', 'cricket', 'workout', 'fitness'])) {
      return fitness;
    }
    if (_matchesAny(text, ['netflix', 'spotify', 'prime', 'youtube', 'hotstar', 'icloud', 'subscription', 'plan'])) {
      return subscriptions;
    }
    if (_matchesAny(text, ['salon', 'haircut', 'barber', 'skincare', 'grooming', 'cosmetic', 'cream', 'soap', 'shampoo'])) {
      return personalCare;
    }
    if (_matchesAny(text, ['gift', 'birthday', 'anniversary', 'charity', 'donation'])) {
      return gifts;
    }
    if (_matchesAny(text, ['pet', 'dog', 'cat', 'vet'])) {
      return pets;
    }
    if (_matchesAny(text, ['fee', 'tax', 'gst', 'fine', 'charge', 'interest', 'emi', 'bank'])) {
      return fees;
    }
    return miscellaneous;
  }

  static bool _matchesAny(String haystack, List<String> needles) {
    for (final n in needles) {
      if (haystack.contains(n.toLowerCase())) return true;
    }
    return false;
  }
}

class SummaryTransactionModel {
  final String id;
  final String userId;
  final String title;
  final double amount;
  final String categoryId;
  final String type; // 'expense' | 'refund'
  final DateTime date;
  final String note;
  final String? sourceGroupId;
  final String? sourceGroupName;
  final String? sourceTransactionId;
  final DateTime createdAt;
  final DateTime updatedAt;

  const SummaryTransactionModel({
    required this.id,
    required this.userId,
    required this.title,
    required this.amount,
    required this.categoryId,
    this.type = 'expense',
    required this.date,
    this.note = '',
    this.sourceGroupId,
    this.sourceGroupName,
    this.sourceTransactionId,
    required this.createdAt,
    required this.updatedAt,
  });

  TransactionCategory get category => TransactionCategory.byId(categoryId);
  bool get isRefund => type == 'refund';
  bool get isFromGroup => sourceGroupId != null && sourceGroupId!.isNotEmpty;

  /// Positive amount for expenses, negative for refunds/credits.
  double get signedAmount => isRefund ? -amount : amount;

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

  String get formattedAmount => formatCurrencyValue(amount);
  String get formattedSignedAmount {
    if (isRefund) return '-${formatCurrencyValue(amount)}';
    return formatCurrencyValue(amount);
  }

  String get dateLabel => DateFormat('d MMM yyyy').format(date);

  SummaryTransactionModel copyWith({
    String? id,
    String? userId,
    String? title,
    double? amount,
    String? categoryId,
    String? type,
    DateTime? date,
    String? note,
    String? sourceGroupId,
    String? sourceGroupName,
    String? sourceTransactionId,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return SummaryTransactionModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      categoryId: categoryId ?? this.categoryId,
      type: type ?? this.type,
      date: date ?? this.date,
      note: note ?? this.note,
      sourceGroupId: sourceGroupId ?? this.sourceGroupId,
      sourceGroupName: sourceGroupName ?? this.sourceGroupName,
      sourceTransactionId: sourceTransactionId ?? this.sourceTransactionId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'title': title,
      'amount': amount,
      'categoryId': categoryId,
      'type': type,
      'date': Timestamp.fromDate(date),
      'note': note,
      if (sourceGroupId != null) 'sourceGroupId': sourceGroupId,
      if (sourceGroupName != null) 'sourceGroupName': sourceGroupName,
      if (sourceTransactionId != null) 'sourceTransactionId': sourceTransactionId,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  Map<String, dynamic> toJsonMap() {
    return {
      'id': id,
      'userId': userId,
      'title': title,
      'amount': amount,
      'categoryId': categoryId,
      'type': type,
      'date': date.millisecondsSinceEpoch,
      'note': note,
      'sourceGroupId': sourceGroupId,
      'sourceGroupName': sourceGroupName,
      'sourceTransactionId': sourceTransactionId,
      'createdAt': createdAt.millisecondsSinceEpoch,
      'updatedAt': updatedAt.millisecondsSinceEpoch,
    };
  }

  factory SummaryTransactionModel.fromMap(String id, Map<String, dynamic> map) {
    DateTime parseDate(dynamic val) {
      if (val is Timestamp) return val.toDate();
      if (val is int) return DateTime.fromMillisecondsSinceEpoch(val);
      if (val is String) return DateTime.tryParse(val) ?? DateTime.now();
      return DateTime.now();
    }

    final rawAmount = map['amount'];
    final parsedAmt = rawAmount is num ? rawAmount.toDouble().abs() : 0.0;

    return SummaryTransactionModel(
      id: id,
      userId: (map['userId'] as String? ?? '').trim(),
      title: (map['title'] as String? ?? '').trim(),
      amount: parsedAmt,
      categoryId: (map['categoryId'] as String? ?? 'miscellaneous').trim(),
      type: (map['type'] as String? ?? 'expense').trim(),
      date: parseDate(map['date']),
      note: (map['note'] as String? ?? '').trim(),
      sourceGroupId: map['sourceGroupId'] as String?,
      sourceGroupName: map['sourceGroupName'] as String?,
      sourceTransactionId: map['sourceTransactionId'] as String?,
      createdAt: parseDate(map['createdAt']),
      updatedAt: parseDate(map['updatedAt']),
    );
  }
}
