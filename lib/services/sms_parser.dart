class ParsedSmsTransaction {
  final double amount;
  final String type; // 'debit' | 'credit'
  final String merchantOrParty;
  final String accountHint;
  final String refId;

  const ParsedSmsTransaction({
    required this.amount,
    required this.type,
    required this.merchantOrParty,
    this.accountHint = '',
    this.refId = '',
  });
}

class SmsTransactionParser {
  static final RegExp _otpRegex = RegExp(
    r'\b(otp|one[\s\-]?time[\s\-]?password|verification\s+code|login\s+code|auth\s+code|pin\s+is)\b',
    caseSensitive: false,
  );

  static final RegExp _rejectRegex = RegExp(
    r'\b(failed|declined|unsuccessful|could\s+not\s+be\s+processed|will\s+be\s+debited|auto[\s\-]?debit\s+scheduled|is\s+due|minimum\s+due|bill\s+generated|statement\s+generated|pre[\s\-]?approved|loan\s+offer|apply\s+now|cashback\s+offer|reward\s+points|kyc\s+pending|will\s+expire|recharge\s+now|avail\s+offer|flat\s+\d+%\s+off|promo\s*code|promotional|unsubscribe)\b',
    caseSensitive: false,
  );

  static final RegExp _debitRegex = RegExp(
    r'\b(debited|spent|paid|sent|withdrawn|transferred|purchase|deducted|payment\s+of|txn\s+of|used\s+at|charged|dr)\b',
    caseSensitive: false,
  );

  static final RegExp _creditRegex = RegExp(
    r'\b(credited|received|deposited|refunded|refund\s+of|cashback\s+credited|added\s+to|cr)\b',
    caseSensitive: false,
  );

  static final RegExp _accountContextRegex = RegExp(
    r'\b(a/c|ac|acct|account|card|bank|upi|vpa|wallet|neft|imps|rtgs|pos|atm)\b',
    caseSensitive: false,
  );

  static final RegExp _amountPrefixRegex = RegExp(
    r'(?:rs\.?|inr|₹)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)',
    caseSensitive: false,
  );

  static final RegExp _amountSuffixRegex = RegExp(
    r'([0-9][0-9,]*(?:\.[0-9]{1,2})?)\s*(?:rs\.?|inr)',
    caseSensitive: false,
  );

  static final RegExp _accountHintRegex = RegExp(
    r'(?:a/c|ac|acct|account|card)\s*(?:no\.?|ending(?:\s+with)?|with|number)?\s*[:\-]?\s*([xX*]{0,6}\d{3,4})',
    caseSensitive: false,
  );

  static final RegExp _refIdRegex = RegExp(
    r'(?:upi\s*ref(?:\s*no\.?)?|utr(?:\s*no\.?)?|ref(?:erence)?\s*(?:no\.?|number|id|#)?|txn\s*(?:id|ref|no\.?))\s*(?:is|:|\-)?\s*([A-Za-z0-9]{6,22})',
    caseSensitive: false,
  );

  static ParsedSmsTransaction? parse({
    required String body,
    String sender = '',
  }) {
    final normalized = body.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (normalized.isEmpty) return null;

    // 1. Ignore OTPs and promotional / failed / reminder messages
    if (_otpRegex.hasMatch(normalized)) return null;
    if (_rejectRegex.hasMatch(normalized)) return null;

    // Require financial/account context so random messages with numbers aren't caught
    if (!_accountContextRegex.hasMatch(normalized) &&
        !RegExp(r'(?:rs\.?|inr|₹)', caseSensitive: false).hasMatch(normalized)) {
      return null;
    }

    // 2. Determine debit vs credit
    final String? type = _detectType(normalized);
    if (type == null) return null;

    // 3. Extract transaction amount (first valid amount, avoiding available balance)
    final double? amount = _extractAmount(normalized);
    if (amount == null || amount <= 0 || amount >= 100000000) return null;

    // 4. Extract account hint, ref ID, and party/merchant name
    final accountHint = _extractAccountHint(normalized);
    final refId = _extractRefId(normalized);
    final party = _extractParty(normalized, type, sender);

    return ParsedSmsTransaction(
      amount: amount,
      type: type,
      merchantOrParty: party,
      accountHint: accountHint,
      refId: refId,
    );
  }

  static String? _detectType(String text) {
    final lower = text.toLowerCase();

    // Check explicit account-level phrasing first because bank debit alerts often say:
    // "Your A/c XX1234 is debited for Rs.500 and credited to Aman"
    if (RegExp(r'(?:a/c|ac|acct|account|card)[^.]{0,50}\b(?:debited|charged|spent)\b', caseSensitive: false)
            .hasMatch(lower) ||
        RegExp(r'\bdebited\b[^.]{0,60}\bcredited\s+to\b', caseSensitive: false).hasMatch(lower)) {
      return 'debit';
    }

    if (RegExp(r'(?:a/c|ac|acct|account)[^.]{0,50}\b(?:credited|deposited)\b', caseSensitive: false)
            .hasMatch(lower) ||
        RegExp(r'\bcredited\s+(?:to|in)\s+(?:your\s+)?(?:a/c|ac|acct|account)\b', caseSensitive: false)
            .hasMatch(lower)) {
      return 'credit';
    }

    final debitMatch = _debitRegex.firstMatch(lower);
    final creditMatch = _creditRegex.firstMatch(lower);

    if (debitMatch != null && creditMatch == null) return 'debit';
    if (creditMatch != null && debitMatch == null) return 'credit';
    if (debitMatch != null && creditMatch != null) {
      return debitMatch.start <= creditMatch.start ? 'debit' : 'credit';
    }
    return null;
  }

  static double? _extractAmount(String text) {
    // Strip trailing available balance clause so we don't accidentally pick Avl Bal
    final cleanedForAmount = text.replaceAll(
      RegExp(
        r'(?:avl\.?\s*bal|avail\.?\s*bal|available\s+balance|clear\s+bal|bal(?:ance)?\s*(?:is|:))\s*(?:rs\.?|inr|₹)?\s*[0-9][0-9,]*(?:\.[0-9]{1,2})?',
        caseSensitive: false,
      ),
      '',
    );

    final prefixMatch = _amountPrefixRegex.firstMatch(cleanedForAmount);
    if (prefixMatch != null) {
      final parsed = double.tryParse(prefixMatch.group(1)!.replaceAll(',', ''));
      if (parsed != null && parsed > 0) return parsed;
    }

    final suffixMatch = _amountSuffixRegex.firstMatch(cleanedForAmount);
    if (suffixMatch != null) {
      final parsed = double.tryParse(suffixMatch.group(1)!.replaceAll(',', ''));
      if (parsed != null && parsed > 0) return parsed;
    }

    return null;
  }

  static String _extractAccountHint(String text) {
    final match = _accountHintRegex.firstMatch(text);
    if (match != null) {
      return match.group(1)?.toUpperCase() ?? '';
    }
    return '';
  }

  static String _extractRefId(String text) {
    for (final match in _refIdRegex.allMatches(text)) {
      final candidate = (match.group(1) ?? '').trim();
      // Require at least 6 digits so we never capture words like "number"
      final digitCount = RegExp(r'\d').allMatches(candidate).length;
      if (digitCount >= 6) {
        return candidate.toUpperCase();
      }
    }
    return '';
  }

  static String _extractParty(String text, String type, String sender) {
    final patterns = type == 'debit'
        ? [
            RegExp(r'\b(?:at|to|towards|info[:\s]*|merchant[:\s]*|vpa\s+)\s*([A-Za-z0-9@._\-/ ]{2,45})', caseSensitive: false),
            RegExp(r'\bcredited\s+to\s+([A-Za-z0-9@._\-/ ]{2,45})', caseSensitive: false),
          ]
        : [
            RegExp(r'\b(?:from|by|via\s+upi\s+from|info[:\s]*)\s*([A-Za-z0-9@._\-/ ]{2,45})', caseSensitive: false),
          ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(text);
      if (match != null) {
        var candidate = match.group(1) ?? '';
        candidate = _cleanPartyCandidate(candidate);
        if (candidate.isNotEmpty) {
          return candidate;
        }
      }
    }

    // Extract display name from email "Bank Alerts <alerts@hdfcbank.net>"
    final emailNameMatch = RegExp(r'^([^<@]+)<').firstMatch(sender.trim());
    if (emailNameMatch != null) {
      final display = emailNameMatch.group(1)!.replaceAll('"', '').trim();
      if (display.length >= 2) {
        return display;
      }
    }

    final cleanSender = sender.replaceAll(RegExp(r'^[A-Z]{2}-'), '').trim();
    if (cleanSender.isNotEmpty && !RegExp(r'^\+?\d+$').hasMatch(cleanSender)) {
      return cleanSender.length > 36 ? cleanSender.substring(0, 36).trim() : cleanSender;
    }
    return type == 'debit' ? 'Bank Debit' : 'Bank Credit';
  }

  static String _cleanPartyCandidate(String raw) {
    var s = raw.trim();

    // Stop at common bank SMS/email trailing keywords
    final stopMatch = RegExp(
      r'\b(on|via|ref|upi\s*ref|utr|avl|bal|not\s+you|if\s+not|call|http|www|for\s+any|a/c|ac|acct|txnid|txn|date|using)\b',
      caseSensitive: false,
    ).firstMatch(s);
    if (stopMatch != null && stopMatch.start > 0) {
      s = s.substring(0, stopMatch.start);
    }

    // Stop at punctuation delimiters
    final punctIdx = s.indexOf(RegExp(r'[(\[,;]'));
    if (punctIdx > 0) {
      s = s.substring(0, punctIdx);
    }

    // Remove trailing dots/hyphens/slashes
    s = s.replaceAll(RegExp(r'[\.\-\/\s]+$'), '').trim();

    // If it's a UPI VPA like rahul.sharma@okicici, format the handle cleanly
    if (s.contains('@')) {
      final handle = s.split('@').first.trim();
      if (handle.length >= 2) {
        s = handle.replaceAll(RegExp(r'[._]+'), ' ');
      }
    }

    // Ignore generic words like "your", "a/c", "account", pure digits
    final lower = s.toLowerCase();
    if (s.length < 2 ||
        lower == 'your' ||
        lower == 'you' ||
        lower == 'upi' ||
        RegExp(r'^\d+$').hasMatch(s)) {
      return '';
    }

    // Title-case if all uppercase
    if (s == s.toUpperCase() && s.length > 3) {
      s = s
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .map((w) => '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
          .join(' ');
    }

    return s.length > 36 ? s.substring(0, 36).trim() : s;
  }
}
