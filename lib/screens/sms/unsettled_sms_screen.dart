import 'package:flutter/material.dart';
import '../../models/unsettled_sms_model.dart';
import '../../services/auth_service.dart';
import '../../services/email_service.dart';
import '../../services/sms_service.dart';
import '../../theme/app_colors.dart';
import 'alert_settings_screen.dart';
import 'recent_alerts_sheet.dart';
import 'settle_sms_sheet.dart';

class UnsettledSmsScreen extends StatefulWidget {
  const UnsettledSmsScreen({super.key});

  @override
  State<UnsettledSmsScreen> createState() => _UnsettledSmsScreenState();
}

class _UnsettledSmsScreenState extends State<UnsettledSmsScreen>
    with WidgetsBindingObserver {
  bool _hasSmsPermission = false;
  bool _isScanning = false;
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
    showAlertQuickToast(context, _messenger, message, durationMs: durationMs);
  }

  Future<void> _refreshDevicePermissions() async {
    final granted = await SmsService.instance.hasSmsPermission();
    final notifEnabled = await SmsService.instance.isNotificationAccessEnabled();
    final userId = AuthService.instance.currentUser?.id;
    if (userId != null && (granted || notifEnabled)) {
      await SmsService.instance.consumePendingBackgroundSms(userId);
    }
    if (mounted) {
      setState(() {
        _hasSmsPermission = granted;
        _notifAccessEnabled = notifEnabled;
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

  Future<void> _openSettleSheet([UnsettledSmsModel? entry]) async {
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

    final gmailEnabled = EmailService.instance.isGmailEnabled(user.id);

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
            IconButton(
              key: const Key('alerts_recent_btn'),
              tooltip: 'Recent Alerts',
              icon: const Icon(Icons.receipt_long_outlined),
              onPressed: () => showRecentAlertsSheet(
                context: context,
                userId: user.id,
              ),
            ),
            if (_hasSmsPermission || gmailEnabled || _notifAccessEnabled)
              IconButton(
                tooltip: 'Scan SMS & Mail',
                icon: const Icon(Icons.refresh_rounded),
                onPressed: _isScanning ? null : () => _scanAllSources(),
              ),
            IconButton(
              key: const Key('unsettled_settings_btn'),
              tooltip: 'Alert Settings',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const AlertSettingsScreen(),
                  ),
                );
                if (mounted) {
                  _refreshDevicePermissions();
                }
              },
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
                          entry: entry,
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
