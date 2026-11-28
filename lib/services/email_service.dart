import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'sms_service.dart';

class EmailScanResult {
  final int addedCount;
  final String? error;

  const EmailScanResult({this.addedCount = 0, this.error});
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
      return const EmailScanResult(error: 'Gmail sync is supported on mobile devices.');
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
        return const EmailScanResult(error: 'Gmail sign-in cancelled.');
      }

      final hasScope = await _googleSignIn
          .requestScopes([_gmailScope])
          .timeout(const Duration(seconds: 20), onTimeout: () => false);
      if (!hasScope) {
        return const EmailScanResult(error: 'Gmail read permission was not granted.');
      }

      _currentAccount = account;
      await _prefs?.setString(_connectedEmailKey(userId), account.email);
      await _prefs?.setBool(_enabledKey(userId), true);

      return await scanRecentEmails(userId);
    } catch (e) {
      return EmailScanResult(error: 'Could not connect Gmail: $e');
    }
  }

  Future<void> disconnect(String userId) async {
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs?.remove(_connectedEmailKey(userId));
      await _prefs?.setBool(_enabledKey(userId), false);
      _currentAccount = null;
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
      return const EmailScanResult();
    }

    _isScanning = true;
    try {
      _prefs ??= await SharedPreferences.getInstance();
      _currentAccount ??= await _googleSignIn
          .signInSilently()
          .timeout(const Duration(seconds: 8), onTimeout: () => null);
      if (_currentAccount == null) {
        return const EmailScanResult(error: 'Please reconnect Gmail to scan emails.');
      }

      final headers = await _currentAccount!.authHeaders
          .timeout(const Duration(seconds: 8));
      final authHeader = headers['Authorization'];
      if (authHeader == null || authHeader.isEmpty) {
        return const EmailScanResult(error: 'Missing Gmail authorization token.');
      }

      final query = Uri.encodeQueryComponent(
        'newer_than:${lookbackDays}d (debited OR credited OR spent OR paid OR received OR upi OR transaction)',
      );
      final listUri = Uri.parse(
        'https://gmail.googleapis.com/gmail/v1/users/me/messages?q=$query&maxResults=30',
      );

      final listJson = await _getJson(listUri, authHeader);
      if (listJson.containsKey('error')) {
        final errMsg = listJson['error']?['message']?.toString() ?? 'Gmail API error';
        return EmailScanResult(error: errMsg);
      }

      final messages = listJson['messages'] as List<dynamic>? ?? [];
      final unseenIds = <String>[];
      for (final item in messages) {
        if (item is! Map) continue;
        final msgId = item['id']?.toString() ?? '';
        if (msgId.isEmpty) continue;
        if (!SmsService.instance.isAlreadyKnownExternalId(userId, 'email', msgId)) {
          unseenIds.add(msgId);
        }
      }

      if (unseenIds.isEmpty) {
        return const EmailScanResult(addedCount: 0);
      }

      int addedCount = 0;
      const batchSize = 6;
      for (int i = 0; i < unseenIds.length; i += batchSize) {
        final chunk = unseenIds.sublist(
          i,
          (i + batchSize) > unseenIds.length ? unseenIds.length : i + batchSize,
        );
        final results = await Future.wait(
          chunk.map((msgId) => _fetchAndIngestMessage(userId, msgId, authHeader)),
        );
        for (final added in results) {
          if (added) addedCount++;
        }
      }

      return EmailScanResult(addedCount: addedCount);
    } catch (e) {
      debugPrint('Error scanning Gmail messages: $e');
      return EmailScanResult(error: 'Failed to read emails: $e');
    } finally {
      _isScanning = false;
    }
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
      final msgJson = await _getJson(msgUri, authHeader);
      if (msgJson.containsKey('error')) return false;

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

  Future<Map<String, dynamic>> _getJson(Uri uri, String authHeader) async {
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client.getUrl(uri).timeout(const Duration(seconds: 8));
      request.headers.set('Authorization', authHeader);
      request.headers.set('Accept', 'application/json');
      final response = await request.close().timeout(const Duration(seconds: 8));
      final body = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 8));
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      return {};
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
        .replaceAll('&#8377;', '₹')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
