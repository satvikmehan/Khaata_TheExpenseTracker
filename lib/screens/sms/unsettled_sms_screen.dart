import 'package:flutter/material.dart';
import '../../models/unsettled_sms_model.dart';
import '../../services/auth_service.dart';
import '../../services/email_service.dart';
import '../../services/sms_service.dart';
import 'settle_sms_sheet.dart';

class UnsettledSmsScreen extends StatefulWidget {
  const UnsettledSmsScreen({super.key});

  @override
  State<UnsettledSmsScreen> createState() => _UnsettledSmsScreenState();
}

class _UnsettledSmsScreenState extends State<UnsettledSmsScreen> {
  bool _hasSmsPermission = false;
  bool _isChecking = true;
  bool _isScanning = false;
  bool _isConnectingGmail = false;
  bool _bgEnabled = false;
  bool _ignoringBatteryOpt = true;
  ScaffoldMessengerState? _messenger;

  @override
  void initState() {
    super.initState();
    _checkPermissionsAndScan();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.of(context);
  }

  @override
  void dispose() {
    _messenger?.clearSnackBars();
    super.dispose();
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

  Future<void> _checkPermissionsAndScan() async {
    final userId = AuthService.instance.currentUser?.id;
    final granted = await SmsService.instance.hasSmsPermission();
    final bgEnabled = await SmsService.instance.isBackgroundServiceEnabled();
    final ignoringBattery = await SmsService.instance.isIgnoringBatteryOptimizations();
    if (mounted) {
      setState(() {
        _hasSmsPermission = granted;
        _bgEnabled = bgEnabled;
        _ignoringBatteryOpt = ignoringBattery;
        _isChecking = false;
      });
    }
    if (userId != null) {
      // Run initial check silently without showing a spinning AppBar indicator
      await _scanAllSources(silent: true);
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
          _showQuickToast(res.error!, durationMs: 2600);
        } else {
          _showQuickToast(
            res.addedCount > 0
                ? 'Gmail connected! Found ${res.addedCount} unique transaction ${res.addedCount == 1 ? "email" : "emails"}.'
                : 'Gmail connected! No new unique transaction emails found.',
            durationMs: 2200,
          );
        }
      }
    } finally {
      if (mounted) setState(() => _isConnectingGmail = false);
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
        if (_hasSmsPermission)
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
      // Timeout or scan error should never leave the spinner stuck
    } finally {
      if (mounted && _isScanning) {
        setState(() => _isScanning = false);
      }
    }

    final totalAdded = smsAdded + mailAdded;
    if (mounted && !silent) {
      if (mailError != null && totalAdded == 0) {
        _showQuickToast(mailError!, durationMs: 2400);
      } else {
        _showQuickToast(
          totalAdded > 0
              ? 'Found $totalAdded unique new ${totalAdded == 1 ? "entry" : "entries"} across SMS & Mail.'
              : 'No new unique bank alerts found.',
        );
      }
    }
  }

  Future<void> _openSettleSheet(UnsettledSmsModel entry) async {
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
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
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          title: const Text('Unsettled Alerts'),
          actions: [
            if (_hasSmsPermission || gmailEnabled)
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
              const LinearProgressIndicator(
                minHeight: 2.0,
                backgroundColor: Color(0xFFE2E8F0),
                color: Color(0xFF0F172A),
              ),

            // SMS Permission banner (Android only when not granted)
            if (isAndroid && !_isChecking && !_hasSmsPermission)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16.0, 12.0, 16.0, 0.0),
                padding: const EdgeInsets.all(12.0),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(8.0),
                  border: Border.all(color: const Color(0xFFFCD34D)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.sms_outlined, color: Color(0xFF92400E)),
                    const SizedBox(width: 12.0),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Enable SMS Auto-Catch',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF78350F),
                            ),
                          ),
                          SizedBox(height: 2.0),
                          Text(
                            'Allow SMS read permission to catch bank debit & credit messages.',
                            style: TextStyle(fontSize: 11.5, color: Color(0xFF92400E)),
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

            // Gmail Mail Reader Card
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16.0, 12.0, 16.0, 0.0),
              padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 11.0),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8.0),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.mail_outline_rounded,
                    size: 20,
                    color: gmailEnabled ? const Color(0xFF15803D) : const Color(0xFF0F172A),
                  ),
                  const SizedBox(width: 10.0),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          gmailEnabled ? 'Gmail Reader Active' : 'Read Bank Mails (Gmail)',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        Text(
                          gmailEnabled
                              ? (gmailAddress ?? 'Auto-deduplicating with SMS')
                              : 'Catches bank credit/debit emails & skips SMS duplicates',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8.0),
                  if (gmailEnabled)
                    TextButton(
                      onPressed: _disconnectGmail,
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.grey.shade700,
                        padding: const EdgeInsets.symmetric(horizontal: 8.0),
                      ),
                      child: const Text('Disconnect'),
                    )
                  else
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
            ),

            // Always Run in Background Card (Android)
            if (isAndroid && !_isChecking)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 4.0),
                padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 8.0),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8.0),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.bolt_rounded,
                          size: 20,
                          color: _bgEnabled ? const Color(0xFF15803D) : Colors.grey.shade600,
                        ),
                        const SizedBox(width: 10.0),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Always Run in Background',
                                style: TextStyle(
                                  fontSize: 13.0,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              Text(
                                _bgEnabled
                                    ? 'Monitoring SMS & Mail 24/7'
                                    : 'Paused — enable to catch alerts when closed',
                                style: TextStyle(fontSize: 11.0, color: Colors.grey.shade600),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: _bgEnabled,
                          activeTrackColor: const Color(0xFF0F172A),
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
                              decoration: const BoxDecoration(
                                color: Color(0xFFE2E8F0),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.mark_email_read_outlined,
                                size: 32,
                                color: Color(0xFF334155),
                              ),
                            ),
                            const SizedBox(height: 16.0),
                            const Text(
                              'No unsettled alerts',
                              style: TextStyle(
                                fontSize: 17.0,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            const SizedBox(height: 8.0),
                            Text(
                              'Unique bank debit & credit alerts from SMS and Gmail will show up here for you to add into any Group, Udhaar, Cash, or Splitwise—or decline.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 13.0, color: Colors.grey.shade600),
                            ),
                            if (_hasSmsPermission || gmailEnabled) ...[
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
    final badgeBg = isDebit ? const Color(0xFFFEE2E2) : const Color(0xFFDCFCE7);
    final badgeFg = isDebit ? const Color(0xFFDC2626) : const Color(0xFF15803D);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: Colors.grey.shade200),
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
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(4.0),
                    ),
                    child: Text(
                      entry.isEmail ? 'MAIL' : 'SMS',
                      style: const TextStyle(
                        fontSize: 10.0,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF475569),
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
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ),
                  Text(
                    entry.formattedDateTime,
                    style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500),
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
                      style: const TextStyle(
                        fontSize: 16.0,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F172A),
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
                style: TextStyle(fontSize: 12.0, color: Colors.grey.shade600),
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
                        foregroundColor: Colors.grey.shade700,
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
