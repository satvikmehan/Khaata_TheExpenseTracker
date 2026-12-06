import 'package:flutter/material.dart';
import '../../models/unsettled_sms_model.dart';
import '../../services/sms_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/recent_entries_sheet.dart';

/// Opens a bottom sheet showing up to the last 10 recent SMS/Mail/Notification alerts
/// (including pending, added, and declined entries).
Future<void> showRecentAlertsSheet({
  required BuildContext context,
  required String userId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.bgSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16.0)),
    ),
    builder: (_) => FutureBuilder<List<RecentAlertModel>>(
      future: SmsService.instance.loadRecentAlertsOnce(userId),
      initialData: SmsService.instance.getRecentAlerts(userId),
      builder: (context, snapshot) {
        final recentAlerts = snapshot.data ?? const <RecentAlertModel>[];
        return RecentEntriesSheet<RecentAlertModel>(
          title: 'Recent Alerts',
          subtitle:
              'Last 10 bank alerts detected across SMS, Mail & Notifications',
          emptyMessage: 'No recent alerts yet.',
          isLoading:
              snapshot.connectionState == ConnectionState.waiting &&
              recentAlerts.isEmpty,
          items: recentAlerts,
          itemBuilder: (context, item) {
            final entry = item.alert;
            final isDebit = entry.isDebit;
            final amountColor =
                isDebit ? context.negativeText : context.positiveText;
            final Color statusColor;
            final Color statusBg;
            switch (item.status) {
              case 'added':
                statusColor = const Color(0xFF15803D);
                statusBg = context.positiveBg;
                break;
              case 'declined':
                statusColor = context.negativeText;
                statusBg = context.negativeBg;
                break;
              default:
                statusColor = context.textSecondary;
                statusBg = context.bgSubtle;
                break;
            }

            return ListTile(
              key: Key('recent_alert_${entry.id}'),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 2.0,
                vertical: 4.0,
              ),
              title: Text(
                entry.displayTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: context.textPrimary,
                ),
              ),
              subtitle: Text(
                '${entry.sourceLabel} • ${entry.formattedDateTime}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.0,
                  color: context.textSecondary,
                ),
              ),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${isDebit ? '-' : '+'}${entry.formattedAmount}',
                    style: TextStyle(
                      fontSize: 14.0,
                      fontWeight: FontWeight.w700,
                      color: amountColor,
                    ),
                  ),
                  const SizedBox(height: 2.0),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6.0,
                      vertical: 2.0,
                    ),
                    decoration: BoxDecoration(
                      color: statusBg,
                      borderRadius: BorderRadius.circular(4.0),
                    ),
                    child: Text(
                      item.statusLabel,
                      style: TextStyle(
                        fontSize: 10.0,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    ),
  );
}
