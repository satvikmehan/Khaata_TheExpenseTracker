import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/auth_service.dart';
import '../../services/email_service.dart';
import '../../services/sms_service.dart';
import '../../theme/app_colors.dart';

/// Shows a transient floating snackbar toast on the SMS/Alert screens.
void showAlertQuickToast(
  BuildContext context,
  ScaffoldMessengerState? fallbackMessenger,
  String message, {
  int durationMs = 1400,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context) ?? fallbackMessenger;
  if (messenger == null) return;
  messenger.clearSnackBars();
  messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      duration: Duration(milliseconds: durationMs),
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(16.0, 0.0, 16.0, 16.0),
    ),
  );
}

class AlertSettingsScreen extends StatefulWidget {
  const AlertSettingsScreen({super.key});

  @override
  State<AlertSettingsScreen> createState() => _AlertSettingsScreenState();
}

class _AlertSettingsScreenState extends State<AlertSettingsScreen>
    with WidgetsBindingObserver {
  bool _hasSmsPermission = false;
  bool _isChecking = true;
  bool _isConnectingGmail = false;
  bool _isCheckingGmail = false;
  bool _bgEnabled = false;
  bool _ignoringBatteryOpt = true;
  bool _notifAccessEnabled = false;
  ScaffoldMessengerState? _messenger;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshDevicePermissions();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.of(context);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _messenger?.clearSnackBars();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshDevicePermissions();
    }
  }

  Future<void> _refreshDevicePermissions() async {
    final granted = await SmsService.instance.hasSmsPermission();
    final bgEnabled = await SmsService.instance.isBackgroundServiceEnabled();
    final ignoringBattery =
        await SmsService.instance.isIgnoringBatteryOptimizations();
    final notifEnabled = await SmsService.instance.isNotificationAccessEnabled();
    if (mounted) {
      setState(() {
        _hasSmsPermission = granted;
        _bgEnabled = bgEnabled;
        _ignoringBatteryOpt = ignoringBattery;
        _notifAccessEnabled = notifEnabled;
        _isChecking = false;
      });
    }
  }

  Future<void> _requestSmsPermission() async {
    final granted = await SmsService.instance.requestSmsPermission();
    if (!mounted) return;
    setState(() => _hasSmsPermission = granted);
    if (granted) {
      await SmsService.instance.startBackgroundService();
      final bg = await SmsService.instance.isBackgroundServiceEnabled();
      if (mounted) setState(() => _bgEnabled = bg);
      final userId = AuthService.instance.currentUser?.id;
      if (userId != null) {
        await SmsService.instance.scanRecentSms(userId);
      }
    } else {
      showAlertQuickToast(
        context,
        _messenger,
        'SMS permission is needed to detect credit/debit messages automatically.',
        durationMs: 2200,
      );
    }
  }

  Future<void> _toggleBackgroundMode(bool enable) async {
    if (enable) {
      final started = await SmsService.instance.startBackgroundService();
      if (mounted) {
        setState(() => _bgEnabled = started);
        showAlertQuickToast(
          context,
          _messenger,
          started
              ? 'Background monitoring enabled'
              : 'Could not start background service',
        );
      }
    } else {
      await SmsService.instance.stopBackgroundService();
      if (mounted) {
        setState(() => _bgEnabled = false);
        showAlertQuickToast(context, _messenger, 'Background monitoring paused');
      }
    }
  }

  Future<void> _connectGmail() async {
    final userId = AuthService.instance.currentUser?.id;
    if (userId == null || _isConnectingGmail) return;

    setState(() => _isConnectingGmail = true);
    try {
      final res = await EmailService.instance.connectAndSync(userId);
      if (mounted) {
        if (res.error != null) {
          showAlertQuickToast(context, _messenger, res.error!, durationMs: 3000);
        } else {
          showAlertQuickToast(
            context,
            _messenger,
            res.addedCount > 0
                ? 'Gmail working! Checked ${res.scannedCount} emails, caught ${res.addedCount}.'
                : 'Gmail working! Checked ${res.scannedCount} emails (0 new).',
            durationMs: 2400,
          );
        }
      }
    } finally {
      if (mounted) setState(() => _isConnectingGmail = false);
    }
  }

  Future<void> _checkGmailNow() async {
    final userId = AuthService.instance.currentUser?.id;
    if (userId == null || _isCheckingGmail) return;

    setState(() => _isCheckingGmail = true);
    try {
      final res = await EmailService.instance.scanRecentEmails(userId);
      if (mounted) {
        if (res.error != null) {
          showAlertQuickToast(context, _messenger, res.error!, durationMs: 3200);
        } else {
          showAlertQuickToast(
            context,
            _messenger,
            'Email scan OK: checked ${res.scannedCount} emails, added ${res.addedCount} unique.',
            durationMs: 2400,
          );
        }
      }
    } finally {
      if (mounted) setState(() => _isCheckingGmail = false);
    }
  }

  Future<void> _disconnectGmail() async {
    final userId = AuthService.instance.currentUser?.id;
    if (userId == null) return;
    await EmailService.instance.disconnect(userId);
    if (mounted) {
      setState(() {});
      showAlertQuickToast(context, _messenger, 'Gmail disconnected');
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = AuthService.instance.currentUser;
    if (user == null) {
      return const Scaffold(body: Center(child: Text('Please log in')));
    }

    final isAndroid = SmsService.instance.isSmsSupportedPlatform;
    final gmailEnabled = EmailService.instance.isGmailEnabled(user.id);
    final gmailAddress = EmailService.instance.getConnectedEmail(user.id);

    return Scaffold(
      backgroundColor: context.bgPage,
      appBar: AppBar(title: const Text('Alert Settings')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // SMS Permission banner (Android only when not granted)
            if (isAndroid && !_isChecking && !_hasSmsPermission) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12.0),
                decoration: BoxDecoration(
                  color: context.warningBg,
                  borderRadius: BorderRadius.circular(8.0),
                  border: Border.all(color: context.warningBorder),
                ),
                child: Row(
                  children: [
                    Icon(Icons.sms_outlined, color: context.warningText),
                    const SizedBox(width: 12.0),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Enable SMS Auto-Catch',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: context.warningText,
                            ),
                          ),
                          const SizedBox(height: 2.0),
                          Text(
                            'Allow SMS read permission to catch bank debit & credit messages.',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: context.warningText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8.0),
                    ElevatedButton(
                      onPressed: _requestSmsPermission,
                      child: const Text('Allow'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10.0),
            ],

            // Gmail Mail Reader Card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: 14.0,
                vertical: 11.0,
              ),
              decoration: BoxDecoration(
                color: context.bgSurface,
                borderRadius: BorderRadius.circular(8.0),
                border: Border.all(color: context.borderSubtle),
              ),
              child: ValueListenableBuilder<EmailScanResult?>(
                valueListenable: EmailService.instance.lastStatus,
                builder: (context, status, _) {
                  final hasError = status?.error != null;
                  final statusColor = hasError
                      ? const Color(0xFFDC2626)
                      : (status != null
                          ? const Color(0xFF15803D)
                          : context.textMuted);

                  String statusText = '';
                  if (gmailEnabled) {
                    if (status == null) {
                      statusText = 'Tap Check Now to verify email reading';
                    } else if (status.error != null) {
                      statusText = status.error!;
                    } else {
                      final timeStr = status.checkedAt != null
                          ? DateFormat('h:mm a').format(status.checkedAt!)
                          : '';
                      statusText =
                          'Working • Checked ${status.scannedCount} mails (${status.addedCount} new)${timeStr.isNotEmpty ? " at $timeStr" : ""}';
                    }
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.mail_outline_rounded,
                            size: 20,
                            color: gmailEnabled
                                ? (hasError
                                    ? const Color(0xFFDC2626)
                                    : const Color(0xFF15803D))
                                : context.textPrimary,
                          ),
                          const SizedBox(width: 10.0),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  gmailEnabled
                                      ? 'Gmail Reader Active'
                                      : 'Read Bank Mails (Gmail)',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: context.textPrimary,
                                  ),
                                ),
                                Text(
                                  gmailEnabled
                                      ? (gmailAddress ?? 'Auto-deduplicating with SMS')
                                      : 'Catches bank credit/debit emails & skips SMS duplicates',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: context.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6.0),
                          if (gmailEnabled) ...[
                            OutlinedButton(
                              onPressed:
                                  _isCheckingGmail ? null : _checkGmailNow,
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 32),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10.0,
                                ),
                              ),
                              child: _isCheckingGmail
                                  ? const SizedBox(
                                      width: 13,
                                      height: 13,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Text(
                                      'Check Now',
                                      style: TextStyle(fontSize: 12.0),
                                    ),
                            ),
                            const SizedBox(width: 4.0),
                            TextButton(
                              onPressed: _disconnectGmail,
                              style: TextButton.styleFrom(
                                foregroundColor: context.textSecondary,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6.0,
                                ),
                                minimumSize: const Size(0, 32),
                              ),
                              child: const Text(
                                'Disconnect',
                                style: TextStyle(fontSize: 12.0),
                              ),
                            ),
                          ] else
                            OutlinedButton(
                              onPressed:
                                  _isConnectingGmail ? null : _connectGmail,
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 36),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12.0,
                                ),
                              ),
                              child: _isConnectingGmail
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Text('Connect'),
                            ),
                        ],
                      ),
                      if (gmailEnabled && statusText.isNotEmpty) ...[
                        const SizedBox(height: 6.0),
                        Text(
                          statusText,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: statusColor,
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),

            const SizedBox(height: 10.0),

            // Same-Time Duplicate Guard Card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: 14.0,
                vertical: 6.0,
              ),
              decoration: BoxDecoration(
                color: context.bgSurface,
                borderRadius: BorderRadius.circular(8.0),
                border: Border.all(color: context.borderSubtle),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.filter_none_rounded,
                    size: 19,
                    color: SmsService.instance.sameTimeDedupEnabled
                        ? const Color(0xFF15803D)
                        : context.textMuted,
                  ),
                  const SizedBox(width: 10.0),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Same-Time Duplicate Guard',
                          style: TextStyle(
                            fontSize: 13.0,
                            fontWeight: FontWeight.w700,
                            color: context.textPrimary,
                          ),
                        ),
                        Text(
                          'Merge SMS, Mail & Notification alerts at the same time',
                          style: TextStyle(
                            fontSize: 11.0,
                            color: context.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    key: const Key('same_time_dedup_switch'),
                    value: SmsService.instance.sameTimeDedupEnabled,
                    onChanged: (val) async {
                      await SmsService.instance.setSameTimeDedupEnabled(
                        val,
                        userId: user.id,
                      );
                      if (mounted) setState(() {});
                    },
                  ),
                ],
              ),
            ),

            // Notification Backup Card (Android)
            if (isAndroid && !_isChecking) ...[
              const SizedBox(height: 10.0),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14.0,
                  vertical: 10.0,
                ),
                decoration: BoxDecoration(
                  color: context.bgSurface,
                  borderRadius: BorderRadius.circular(8.0),
                  border: Border.all(color: context.borderSubtle),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.notifications_active_outlined,
                      size: 20,
                      color: _notifAccessEnabled
                          ? const Color(0xFF15803D)
                          : context.textPrimary,
                    ),
                    const SizedBox(width: 10.0),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _notifAccessEnabled
                                ? 'Notification Backup Active'
                                : 'Notification Backup (Email & UPI)',
                            style: TextStyle(
                              fontSize: 13.0,
                              fontWeight: FontWeight.w700,
                              color: context.textPrimary,
                            ),
                          ),
                          Text(
                            _notifAccessEnabled
                                ? 'Catches email & bank alerts if SMS/Mail misses them'
                                : 'Read email/bank notifications as a backup (no duplicates)',
                            style: TextStyle(
                              fontSize: 11.0,
                              color: context.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8.0),
                    OutlinedButton(
                      onPressed: () async {
                        await SmsService.instance
                            .openNotificationAccessSettings();
                      },
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 34),
                        padding: const EdgeInsets.symmetric(horizontal: 10.0),
                      ),
                      child: Text(
                        _notifAccessEnabled ? 'Settings' : 'Enable',
                        style: const TextStyle(fontSize: 12.0),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // Always Run in Background Card (Android)
            if (isAndroid && !_isChecking) ...[
              const SizedBox(height: 10.0),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14.0,
                  vertical: 8.0,
                ),
                decoration: BoxDecoration(
                  color: context.bgSurface,
                  borderRadius: BorderRadius.circular(8.0),
                  border: Border.all(color: context.borderSubtle),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.bolt_rounded,
                          size: 20,
                          color: _bgEnabled
                              ? const Color(0xFF15803D)
                              : context.textMuted,
                        ),
                        const SizedBox(width: 10.0),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Always Run in Background',
                                style: TextStyle(
                                  fontSize: 13.0,
                                  fontWeight: FontWeight.w700,
                                  color: context.textPrimary,
                                ),
                              ),
                              Text(
                                _bgEnabled
                                    ? 'Monitoring SMS, Mail & Notifications 24/7'
                                    : 'Paused — enable to catch alerts when closed',
                                style: TextStyle(
                                  fontSize: 11.0,
                                  color: context.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: _bgEnabled,
                          onChanged: _toggleBackgroundMode,
                        ),
                      ],
                    ),
                    if (_bgEnabled && !_ignoringBatteryOpt) ...[
                      const Divider(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Allow unrestricted battery so the system never stops background alerts.',
                              style: TextStyle(
                                fontSize: 11.0,
                                color: Colors.grey.shade600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8.0),
                          TextButton(
                            onPressed: () async {
                              await SmsService.instance
                                  .requestIgnoreBatteryOptimizations();
                              await Future.delayed(
                                const Duration(milliseconds: 500),
                              );
                              final ignoring = await SmsService.instance
                                  .isIgnoringBatteryOptimizations();
                              if (mounted) {
                                setState(() => _ignoringBatteryOpt = ignoring);
                              }
                            },
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8.0,
                              ),
                            ),
                            child: const Text('Allow'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
