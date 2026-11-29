import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'sms_service.dart';

class EmailScanResult {
  final int scannedCount;
  final int addedCount;
  final String? error;
  final DateTime? checkedAt;

  const EmailScanResult({
    this.scannedCount = 0,
    this.addedCount = 0,
    this.error,
    this.checkedAt,
  });

  bool get ok => error == null;
}

class EmailService {
  static final EmailService instance = EmailService._internal();
  EmailService._internal();

  static const String _gmailScope = 'https://www.googleapis.com/auth/gmail.readonly';

  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: ['email', _gmailScope],
  );

  SharedPreferences? _prefs;
  GoogleSignInAccount? _currentAccount;
  bool _isScanning = false;

  final ValueNotifier<EmailScanResult?> lastStatus = ValueNotifier<EmailScanResult?>(null);

  String _connectedEmailKey(String userId) => 'connected_gmail_email_$userId';
  String _enabledKey(String userId) => 'connected_gmail_enabled_$userId';

  Future<void> initialize() async {
    try {
      _prefs ??= await SharedPreferences.getInstance();
    } catch (_) {}
  }

  String? getConnectedEmail(String userId) {
    if (_currentAccount?.email.isNotEmpty == true) {
      return _currentAccount!.email;
    }
    return _prefs?.getString(_connectedEmailKey(userId));
  }

  bool isGmailEnabled(String userId) {
    return _prefs?.getBool(_enabledKey(userId)) ?? false;
  }

  Future<EmailScanResult> connectAndSync(String userId) async {
    if (kIsWeb) {
      const res = EmailScanResult(error: 'Gmail sync is supported on mobile devices.');
      lastStatus.value = res;
      return res;
    }

    try {
      _prefs ??= await SharedPreferences.getInstance();
      GoogleSignInAccount? account = await _googleSignIn
          .signInSilently()
          .timeout(const Duration(seconds: 8), onTimeout: () => null);
      account ??= await _googleSignIn
          .signIn()
          .timeout(const Duration(seconds: 30), onTimeout: () => null);
      if (account == null) {
        const res = EmailScanResult(error: 'Gmail sign-in cancelled.');
        lastStatus.value = res;
        return res;
      }

      final hasScope = await _googleSignIn
          .requestScopes([_gmailScope])
          .timeout(const Duration(seconds: 20), onTimeout: () => false);
      if (!hasScope) {
        const res = EmailScanResult(error: 'Gmail read permission was not granted.');
        lastStatus.value = res;
        return res;
      }

      // Clear cached auth token so the newly granted gmail.readonly scope is included
      try {
        await account.clearAuthCache();
      } catch (_) {}

      _currentAccount = account;
      await _prefs?.setString(_connectedEmailKey(userId), account.email);
      await _prefs?.setBool(_enabledKey(userId), true);

      return await scanRecentEmails(userId);
    } catch (e) {
      final res = EmailScanResult(error: 'Could not connect Gmail: $e');
      lastStatus.value = res;
      return res;
    }
  }

  Future<void> disconnect(String userId) async {
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs?.remove(_connectedEmailKey(userId));
      await _prefs?.setBool(_enabledKey(userId), false);
      _currentAccount = null;
      lastStatus.value = null;
      await _googleSignIn.signOut();
    } catch (e) {
      debugPrint('Error disconnecting Gmail: $e');
    }
  }

  Future<void> syncIfConnected(String userId) async {
    _prefs ??= await SharedPreferences.getInstance();
    if (!isGmailEnabled(userId)) return;
    await scanRecentEmails(userId);
  }

  Future<EmailScanResult> scanRecentEmails(
    String userId, {
    int lookbackDays = 14,
  }) async {
    if (kIsWeb) {
      return const EmailScanResult();
    }
    if (_isScanning) {
      return lastStatus.value ?? const EmailScanResult();
    }

    _isScanning = true;
    try {
      _prefs ??= await SharedPreferences.getInstance();
      _currentAccount ??= await _googleSignIn
          .signInSilently()
          .timeout(const Duration(seconds: 8), onTimeout: () => null);
      if (_currentAccount == null) {
        final res = EmailScanResult(
          error: 'Session expired. Tap Reconnect Gmail.',
          checkedAt: DateTime.now(),
        );
        lastStatus.value = res;
        return res;
      }

      var headers = await _currentAccount!.authHeaders
          .timeout(const Duration(seconds: 8));
      var authHeader = headers['Authorization'];
      if (authHeader == null || authHeader.isEmpty) {
        final res = EmailScanResult(
          error: 'Missing Gmail authorization token. Tap Reconnect.',
          checkedAt: DateTime.now(),
        );
        lastStatus.value = res;
        return res;
      }

      final query = Uri.encodeQueryComponent(
        'newer_than:${lookbackDays}d (debited OR credited OR spent OR paid OR received OR payment OR deposited OR withdrawn OR upi OR inr OR "rs." OR alert)',
      );
      final listUri = Uri.parse(
        'https://gmail.googleapis.com/gmail/v1/users/me/messages?q=$query&maxResults=35',
      );

      var listResp = await _getJsonWithStatus(listUri, authHeader);

      // If 401/403 insufficient scope, refresh OAuth token and retry once
      if (listResp.statusCode == 401 ||
          (listResp.statusCode == 403 &&
              listResp.errorReason.toLowerCase().contains('insufficient'))) {
        try {
          await _currentAccount!.clearAuthCache();
          await _googleSignIn.requestScopes([_gmailScope]);
          headers = await _currentAccount!.authHeaders
              .timeout(const Duration(seconds: 8));
          authHeader = headers['Authorization'] ?? authHeader;
          listResp = await _getJsonWithStatus(listUri, authHeader);
        } catch (_) {}
      }

      if (listResp.data.containsKey('error') || listResp.statusCode >= 400) {
        final rawMsg = listResp.data['error']?['message']?.toString() ??
            'Gmail API HTTP ${listResp.statusCode}';
        final friendly = _friendlyGmailError(rawMsg, listResp.statusCode);
        final res = EmailScanResult(error: friendly, checkedAt: DateTime.now());
        lastStatus.value = res;
        return res;
      }

      final messages = listResp.data['messages'] as List<dynamic>? ?? [];
      final unseenIds = <String>[];
      for (final item in messages) {
        if (item is! Map) continue;
        final msgId = item['id']?.toString() ?? '';
        if (msgId.isEmpty) continue;
        if (!SmsService.instance.isAlreadyKnownExternalId(userId, 'email', msgId)) {
          unseenIds.add(msgId);
        }
      }

      int addedCount = 0;
      if (unseenIds.isNotEmpty) {
        const batchSize = 6;
        for (int i = 0; i < unseenIds.length; i += batchSize) {
          final chunk = unseenIds.sublist(
            i,
            (i + batchSize) > unseenIds.length ? unseenIds.length : i + batchSize,
          );
          final results = await Future.wait(
            chunk.map((msgId) => _fetchAndIngestMessage(userId, msgId, authHeader!)),
          );
          for (final added in results) {
            if (added) addedCount++;
          }
        }
      }

      final res = EmailScanResult(
        scannedCount: messages.length,
        addedCount: addedCount,
        checkedAt: DateTime.now(),
      );
      lastStatus.value = res;
      return res;
    } catch (e) {
      debugPrint('Error scanning Gmail messages: $e');
      final res = EmailScanResult(
        error: 'Email scan failed: $e',
        checkedAt: DateTime.now(),
      );
      lastStatus.value = res;
      return res;
    } finally {
      _isScanning = false;
    }
  }

  String _friendlyGmailError(String raw, int statusCode) {
    final lower = raw.toLowerCase();
    if (lower.contains('has not been used in project') ||
        lower.contains('is disabled') ||
        lower.contains('accessnotconfigured')) {
      return 'Gmail API is not enabled in Google Cloud Console for this Firebase project. Enable "Gmail API" there, or use Notification Backup below.';
    }
    if (statusCode == 401 || lower.contains('invalid credentials')) {
      return 'Gmail token expired. Disconnect & Connect Gmail again.';
    }
    if (lower.contains('insufficient') || lower.contains('scope')) {
      return 'Gmail read permission missing. Disconnect & Connect Gmail again and allow mail access.';
    }
    return raw;
  }

  Future<bool> _fetchAndIngestMessage(
    String userId,
    String msgId,
    String authHeader,
  ) async {
    try {
      final msgUri = Uri.parse(
        'https://gmail.googleapis.com/gmail/v1/users/me/messages/$msgId?format=full',
      );
      final resp = await _getJsonWithStatus(msgUri, authHeader);
      if (resp.statusCode >= 400 || resp.data.containsKey('error')) return false;

      final msgJson = resp.data;
      final payload = msgJson['payload'] as Map<String, dynamic>?;
      final msgHeaders = (payload?['headers'] as List<dynamic>?) ?? [];
      String from = '';
      String subject = '';
      for (final h in msgHeaders) {
        if (h is! Map) continue;
        final name = (h['name']?.toString() ?? '').toLowerCase();
        if (name == 'from') from = h['value']?.toString() ?? '';
        if (name == 'subject') subject = h['value']?.toString() ?? '';
      }

      final internalDateMs =
          int.tryParse(msgJson['internalDate']?.toString() ?? '') ??
              DateTime.now().millisecondsSinceEpoch;

      final extractedBody =
          _extractBodyText(payload) ?? (msgJson['snippet']?.toString() ?? '');
      final combined = [subject, extractedBody].where((s) => s.trim().isNotEmpty).join('\n');

      return await SmsService.instance.ingestRawMessage(
        userId: userId,
        source: 'email',
        sender: from,
        body: combined,
        timestampMs: internalDateMs,
        externalId: msgId,
      );
    } catch (_) {
      return false;
    }
  }

  Future<_HttpJsonResult> _getJsonWithStatus(Uri uri, String authHeader) async {
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client.getUrl(uri).timeout(const Duration(seconds: 8));
      request.headers.set('Authorization', authHeader);
      request.headers.set('Accept', 'application/json');
      final response = await request.close().timeout(const Duration(seconds: 8));
      final body = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 8));
      final decoded = jsonDecode(body);
      final map = decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
      final errReason = map['error']?['errors'] is List && (map['error']['errors'] as List).isNotEmpty
          ? (map['error']['errors'][0]['reason']?.toString() ?? '')
          : '';
      return _HttpJsonResult(
        statusCode: response.statusCode,
        data: map,
        errorReason: errReason,
      );
    } finally {
      client.close(force: true);
    }
  }

  String? _extractBodyText(Map<String, dynamic>? payload) {
    if (payload == null) return null;

    String? plainText;
    String? htmlText;

    void walk(Map<String, dynamic> part) {
      final mime = (part['mimeType']?.toString() ?? '').toLowerCase();
      final data = part['body']?['data']?.toString();
      if (data != null && data.isNotEmpty) {
        final decoded = _decodeBase64Url(data);
        if (decoded != null && decoded.trim().isNotEmpty) {
          if (mime == 'text/plain' && plainText == null) {
            plainText = decoded;
          } else if (mime == 'text/html' && htmlText == null) {
            htmlText = decoded;
          }
        }
      }
      final parts = part['parts'] as List<dynamic>?;
      if (parts != null) {
        for (final child in parts) {
          if (child is Map<String, dynamic>) {
            walk(child);
          } else if (child is Map) {
            walk(Map<String, dynamic>.from(child));
          }
        }
      }
    }

    walk(payload);

    if (plainText != null && plainText!.trim().isNotEmpty) {
      return plainText;
    }
    if (htmlText != null && htmlText!.trim().isNotEmpty) {
      return _stripHtml(htmlText!);
    }
    return null;
  }

  String? _decodeBase64Url(String raw) {
    try {
      var normalized = raw.replaceAll('-', '+').replaceAll('_', '/');
      while (normalized.length % 4 != 0) {
        normalized += '=';
      }
      return utf8.decode(base64Decode(normalized), allowMalformed: true);
    } catch (_) {
      return null;
    }
  }

  String _stripHtml(String html) {
    return html
        .replaceAll(RegExp(r'<style[^>]*>[\s\S]*?</style>', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'<script[^>]*>[\s\S]*?</script>', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&rsquo;', "'")
        .replaceAll('&#8377;', '₹')
        .replaceAll('&#x20b9;', '₹')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}

class _HttpJsonResult {
  final int statusCode;
  final Map<String, dynamic> data;
  final String errorReason;

  const _HttpJsonResult({
    required this.statusCode,
    required this.data,
    this.errorReason = '',
  });
}
