import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/unsettled_sms_model.dart';
import '../../services/auth_service.dart';
import '../../services/email_service.dart';
import '../../services/sms_service.dart';
import '../../theme/app_colors.dart';
import 'settle_sms_sheet.dart';

class UnsettledSmsScreen extends StatefulWidget {
  const UnsettledSmsScreen({super.key});

  @override
  State<UnsettledSmsScreen> createState() => _UnsettledSmsScreenState();
}

class _UnsettledSmsScreenState extends State<UnsettledSmsScreen>
    with WidgetsBindingObserver {
  bool _hasSmsPermission = false;
  bool _isChecking = true;
  bool _isScanning = false;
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
    _checkPermissionsAndScan();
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

  void _showQuickToast(String message, {int durationMs = 1400}) {
    final messenger = ScaffoldMessenger.maybeOf(context) ?? _messenger;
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

  Future<void> _refreshDevicePermissions() async {
    final granted = await SmsService.instance.hasSmsPermission();
    final bgEnabled = await SmsService.instance.isBackgroundServiceEnabled();
    final ignoringBattery = await SmsService.instance.isIgnoringBatteryOptimizations();
    final notifEnabled = await SmsService.instance.isNotificationAccessEnabled();
    final userId = AuthService.instance.currentUser?.id;
    if (userId != null && (granted || notifEnabled)) {
      await SmsService.instance.consumePendingBackgroundSms(userId);
    }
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

  Future<void> _checkPermissionsAndScan() async {
    await _refreshDevicePermissions();
    final userId = AuthService.instance.currentUser?.id;
    if (userId != null) {
      await _scanAllSources(silent: true);
      if (SmsService.instance.sameTimeDedupEnabled) {
        await SmsService.instance.deduplicateStoredEntries(userId);
      }
    }
  }

  Future<void> _requestSmsPermission() async {
    final granted = await SmsService.instance.requestSmsPermission();
    if (mounted) {
      setState(() => _hasSmsPermission = granted);
      if (granted) {
        await SmsService.instance.startBackgroundService();
        final bg = await SmsService.instance.isBackgroundServiceEnabled();
        if (mounted) setState(() => _bgEnabled = bg);
        await _scanAllSources();
      } else {
        _showQuickToast(
          'SMS permission is needed to detect credit/debit messages automatically.',
          durationMs: 2200,
        );
      }
    }
  }

  Future<void> _toggleBackgroundMode(bool enable) async {
    if (enable) {
      final started = await SmsService.instance.startBackgroundService();
      if (mounted) {
        setState(() => _bgEnabled = started);
        _showQuickToast(
          started ? 'Background monitoring enabled' : 'Could not start background service',
        );
      }
    } else {
      await SmsService.instance.stopBackgroundService();
      if (mounted) {
        setState(() => _bgEnabled = false);
        _showQuickToast('Background monitoring paused');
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
          _showQuickToast(res.error!, durationMs: 3000);
        } else {
          _showQuickToast(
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
          _showQuickToast(res.error!, durationMs: 3200);
        } else {
          _showQuickToast(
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
      _showQuickToast('Gmail disconnected');
    }
  }

  Future<void> _scanAllSources({bool silent = false}) async {
    final userId = AuthService.instance.currentUser?.id;
    if (userId == null || _isScanning) return;

    if (!silent) {
      setState(() => _isScanning = true);
    }

    int smsAdded = 0;
    int mailAdded = 0;
    String? mailError;

    try {
      await Future.wait([
        if (_hasSmsPermission || _notifAccessEnabled)
          SmsService.instance.consumePendingBackgroundSms(userId).then((n) => smsAdded += n),
        if (_hasSmsPermission)
          SmsService.instance.scanRecentSms(userId).then((n) => smsAdded += n),
        if (EmailService.instance.isGmailEnabled(userId))
          EmailService.instance.scanRecentEmails(userId).then((res) {
            mailAdded = res.addedCount;
            mailError = res.error;
          }),
      ]).timeout(const Duration(seconds: 15));
    } catch (_) {
      // Timeout or scan error should never leave the indicator stuck
    } finally {
      if (mounted && _isScanning) {
        setState(() => _isScanning = false);
      }
    }

    final totalAdded = smsAdded + mailAdded;
    if (mounted && !silent) {
      if (mailError != null && totalAdded == 0) {
        _showQuickToast(mailError!, durationMs: 2800);
      } else {
        _showQuickToast(
          totalAdded > 0
              ? 'Found $totalAdded unique new ${totalAdded == 1 ? "entry" : "entries"} across SMS, Mail & Notifications.'
              : 'No new unique bank alerts found.',
        );
      }
    }
  }

  Future<void> _openSettleSheet(UnsettledSmsModel entry) async {
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14.0)),
      ),
      builder: (_) => SettleSmsSheet(entry: entry),
    );

    if (result != null && result.isNotEmpty && mounted) {
      _showQuickToast(result, durationMs: 2000);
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

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _messenger?.clearSnackBars();
        }
      },
      child: Scaffold(
        backgroundColor: context.bgPage,
        appBar: AppBar(
          title: const Text('Unsettled Alerts'),
          actions: [
            if (_hasSmsPermission || gmailEnabled || _notifAccessEnabled)
              IconButton(
                tooltip: 'Scan SMS & Mail',
                icon: const Icon(Icons.refresh_rounded),
                onPressed: _isScanning ? null : () => _scanAllSources(),
              ),
          ],
        ),
        body: Column(
          children: [
            if (_isScanning)
              LinearProgressIndicator(
                minHeight: 2.0,
                backgroundColor: context.bgSubtle,
                color: context.accentPrimary,
              ),

            // SMS Permission banner (Android only when not granted)
            if (isAndroid && !_isChecking && !_hasSmsPermission)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16.0, 12.0, 16.0, 0.0),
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
                            style: TextStyle(fontSize: 11.5, color: context.warningText),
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

            // Gmail Mail Reader Card with live diagnostic status
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16.0, 12.0, 16.0, 0.0),
              padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 11.0),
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
                      : (status != null ? const Color(0xFF15803D) : context.textMuted);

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
                                ? (hasError ? const Color(0xFFDC2626) : const Color(0xFF15803D))
                                : context.textPrimary,
                          ),
                          const SizedBox(width: 10.0),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  gmailEnabled ? 'Gmail Reader Active' : 'Read Bank Mails (Gmail)',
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
                                  style: TextStyle(fontSize: 11.5, color: context.textMuted),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6.0),
                          if (gmailEnabled) ...[
                            OutlinedButton(
                              onPressed: _isCheckingGmail ? null : _checkGmailNow,
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 32),
                                padding: const EdgeInsets.symmetric(horizontal: 10.0),
                              ),
                              child: _isCheckingGmail
                                  ? const SizedBox(
                                      width: 13,
                                      height: 13,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Text('Check Now', style: TextStyle(fontSize: 12.0)),
                            ),
                            const SizedBox(width: 4.0),
                            TextButton(
                              onPressed: _disconnectGmail,
                              style: TextButton.styleFrom(
                                foregroundColor: context.textSecondary,
                                padding: const EdgeInsets.symmetric(horizontal: 6.0),
                                minimumSize: const Size(0, 32),
                              ),
                              child: const Text('Disconnect', style: TextStyle(fontSize: 12.0)),
                            ),
                          ] else
                            OutlinedButton(
                              onPressed: _isConnectingGmail ? null : _connectGmail,
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 36),
                                padding: const EdgeInsets.symmetric(horizontal: 12.0),
                              ),
                              child: _isConnectingGmail
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(strokeWidth: 2),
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

            // Same-Time Duplicate Guard Card
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 0.0),
              padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 6.0),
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
                          style: TextStyle(fontSize: 11.0, color: context.textMuted),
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
            if (isAndroid && !_isChecking)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 0.0),
                padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 10.0),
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
                            style: TextStyle(fontSize: 11.0, color: context.textMuted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8.0),
                    OutlinedButton(
                      onPressed: () async {
                        await SmsService.instance.openNotificationAccessSettings();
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

            // Always Run in Background Card (Android)
            if (isAndroid && !_isChecking)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 4.0),
                padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 8.0),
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
                          color: _bgEnabled ? const Color(0xFF15803D) : context.textMuted,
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
                                style: TextStyle(fontSize: 11.0, color: context.textMuted),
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
                              style: TextStyle(fontSize: 11.0, color: Colors.grey.shade600),
                            ),
                          ),
                          const SizedBox(width: 8.0),
                          TextButton(
                            onPressed: () async {
                              await SmsService.instance.requestIgnoreBatteryOptimizations();
                              await Future.delayed(const Duration(milliseconds: 500));
                              final ignoring =
                                  await SmsService.instance.isIgnoringBatteryOptimizations();
                              if (mounted) {
                                setState(() => _ignoringBatteryOpt = ignoring);
                              }
                            },
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 8.0),
                            ),
                            child: const Text('Allow'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),

            Expanded(
              child: StreamBuilder<List<UnsettledSmsModel>>(
                stream: SmsService.instance.streamUnsettled(user.id),
                initialData: SmsService.instance.getCachedUnsettled(user.id),
                builder: (context, snapshot) {
                  final items = snapshot.data ?? [];

                  if (items.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32.0),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 68,
                              height: 68,
                              decoration: BoxDecoration(
                                color: context.bgSubtle,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.mark_email_read_outlined,
                                size: 32,
                                color: context.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 16.0),
                            Text(
                              'No unsettled alerts',
                              style: TextStyle(
                                fontSize: 17.0,
                                fontWeight: FontWeight.w700,
                                color: context.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 8.0),
                            Text(
                              'Unique bank debit & credit alerts from SMS, Gmail, and Notifications will show up here for you to add into any Group, Udhaar, or Splitwise—or decline.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 13.0, color: context.textSecondary),
                            ),
                            if (_hasSmsPermission || gmailEnabled || _notifAccessEnabled) ...[
                              const SizedBox(height: 18.0),
                              OutlinedButton.icon(
                                onPressed: _isScanning ? null : () => _scanAllSources(),
                                icon: const Icon(Icons.refresh_rounded, size: 18),
                                label: const Text('Scan SMS & Mail'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.all(16.0),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12.0),
                    itemBuilder: (context, index) {
                      final entry = items[index];
                      return _buildAlertCard(user.id, entry);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAlertCard(String userId, UnsettledSmsModel entry) {
    final isDebit = entry.isDebit;
    final badgeBg = isDebit ? context.negativeBg : context.positiveBg;
    final badgeFg = isDebit ? context.negativeText : context.positiveText;

    return Container(
      decoration: BoxDecoration(
        color: context.bgSurface,
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: context.borderSubtle),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8.0),
        onTap: () => _openSettleSheet(entry),
        child: Padding(
          padding: const EdgeInsets.all(14.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 3.0),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(4.0),
                    ),
                    child: Text(
                      isDebit ? 'DEBIT' : 'CREDIT',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: badgeFg,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6.0),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 3.0),
                    decoration: BoxDecoration(
                      color: context.bgSubtle,
                      borderRadius: BorderRadius.circular(4.0),
                    ),
                    child: Text(
                      entry.sourceLabel,
                      style: TextStyle(
                        fontSize: 10.0,
                        fontWeight: FontWeight.w700,
                        color: context.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8.0),
                  Expanded(
                    child: Text(
                      [
                        if (entry.sender.isNotEmpty) entry.sender,
                        if (entry.accountHint.isNotEmpty) entry.accountHint,
                      ].join(' • '),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.0,
                        fontWeight: FontWeight.w600,
                        color: context.textMuted,
                      ),
                    ),
                  ),
                  Text(
                    entry.formattedDateTime,
                    style: TextStyle(fontSize: 11.5, color: context.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 10.0),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      entry.displayTitle,
                      style: TextStyle(
                        fontSize: 16.0,
                        fontWeight: FontWeight.w700,
                        color: context.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12.0),
                  Text(
                    '${isDebit ? '-' : '+'}${entry.formattedAmount}',
                    style: TextStyle(
                      fontSize: 17.0,
                      fontWeight: FontWeight.w800,
                      color: badgeFg,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6.0),
              Text(
                entry.body,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.0, color: context.textMuted),
              ),
              const SizedBox(height: 12.0),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        await SmsService.instance.declineEntry(
                          userId: userId,
                          entryId: entry.id,
                        );
                        if (mounted) {
                          _showQuickToast('Entry declined', durationMs: 900);
                        }
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: context.textSecondary,
                        minimumSize: const Size(0, 40),
                      ),
                      child: const Text('Decline'),
                    ),
                  ),
                  const SizedBox(width: 10.0),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: () => _openSettleSheet(entry),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(0, 40),
                      ),
                      child: const Text('Add to App'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
