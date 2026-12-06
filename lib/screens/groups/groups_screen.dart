import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/group_model.dart';
import '../../models/unsettled_sms_model.dart';
import '../../models/user_model.dart';
import '../../services/app_sync_service.dart';
import '../../services/auth_service.dart';
import '../../services/email_service.dart';
import '../../services/group_service.dart';
import '../../services/sms_service.dart';
import '../../services/theme_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/empty_state.dart';
import '../expense/expense_home_screen.dart';
import 'archived_groups_screen.dart';
import 'create_group_screen.dart';
import 'join_group_screen.dart';
import 'recent_group_transactions_sheet.dart';
import '../sms/settle_sms_sheet.dart';
import '../sms/unsettled_sms_screen.dart';
import '../udhaar/udhaar_screen.dart';
import '../splitwise/splitwise_home_screen.dart';
import '../summary/transaction_summary_screen.dart';
import '../upi/receive_qr_screen.dart';

import '../../widgets/longer_hold_drag_start_listener.dart';
export '../../widgets/longer_hold_drag_start_listener.dart';

class GroupsScreen extends StatefulWidget {
  const GroupsScreen({super.key});

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> with WidgetsBindingObserver {
  List<GroupModel>? _localGroups;
  String? _lastFingerprint;
  bool _hasPromptedName = false;
  String? _syncedSmsUserId;
  Timer? _bgSyncTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkNewUserName();
      _syncSmsIfLoggedIn();
    });
    _bgSyncTimer = Timer.periodic(const Duration(minutes: 5), (_) {
      final user = AuthService.instance.currentUser;
      if (user != null) {
        SmsService.instance.consumePendingBackgroundSms(user.id);
        SmsService.instance.scanRecentSms(user.id);
        EmailService.instance.syncIfConnected(user.id);
      }
    });
  }

  @override
  void dispose() {
    _bgSyncTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final user = AuthService.instance.currentUser;
      if (user != null) {
        SmsService.instance.consumePendingBackgroundSms(user.id);
        SmsService.instance.scanRecentSms(user.id);
        EmailService.instance.syncIfConnected(user.id);
      }
    }
  }

  void _syncSmsIfLoggedIn() {
    final user = AuthService.instance.currentUser;
    if (user != null && _syncedSmsUserId != user.id) {
      _syncedSmsUserId = user.id;
      AppSyncService.instance.warmUpForUser(user.id);
      SmsService.instance.startListeningAndSync(user.id);
      EmailService.instance.syncIfConnected(user.id);
    }
  }

  bool _isNewUserWithoutName(UserModel user) {
    final cleanName = user.name.trim();
    final cleanPhone = user.phoneNumber.trim();
    if (cleanName.isEmpty) return true;
    if (cleanName == 'User') return true;
    if (cleanPhone.isNotEmpty && cleanName == cleanPhone) return true;
    if (cleanName.startsWith('+')) return true;
    if (RegExp(r'^\+?[0-9\s\-]+$').hasMatch(cleanName)) return true;
    return false;
  }

  void _checkNewUserName() {
    if (!mounted || _hasPromptedName) return;
    final user = AuthService.instance.currentUser;
    if (user != null && _isNewUserWithoutName(user)) {
      _hasPromptedName = true;
      _showWelcomeNameDialog(context, user);
    }
  }

  Future<void> _showWelcomeNameDialog(BuildContext context, UserModel user) async {
    final controller = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final enteredName = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Welcome to Khaata!',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Please enter your name so other room members know who you are:',
                style: TextStyle(fontSize: 13.0, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 16.0),
              TextFormField(
                key: const Key('new_user_name_input'),
                controller: controller,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Your Name',
                  hintText: 'e.g. Alex',
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Please enter your name';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0F172A),
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.of(ctx).pop(controller.text.trim());
              }
            },
            child: const Text('Continue'),
          ),
        ],
      ),
    );

    if (enteredName != null && enteredName.trim().isNotEmpty) {
      await AuthService.instance.updateUserName(enteredName.trim());
    }
  }

  Future<void> _showEditNameDialog(BuildContext context, UserModel currentUser) async {
    final messenger = ScaffoldMessenger.of(context);
    final controller = TextEditingController(text: currentUser.name);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Name'),
        content: SingleChildScrollView(
          child: TextField(
            controller: controller,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Your Name',
              hintText: 'Enter your name',
            ),
            onSubmitted: (val) => Navigator.pop(ctx, val.trim()),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0F172A),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (newName != null && newName.isNotEmpty) {
      await AuthService.instance.updateUserName(newName);
      messenger.clearSnackBars();
      messenger.showSnackBar(
        SnackBar(
          content: Text('Name updated to "$newName"'),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _showRenameGroupDialog(BuildContext context, GroupModel group) async {
    final messenger = ScaffoldMessenger.of(context);
    final controller = TextEditingController(text: group.name);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Group'),
        content: SingleChildScrollView(
          child: TextField(
            controller: controller,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Group Name',
              hintText: 'Enter group name',
            ),
            onSubmitted: (val) => Navigator.pop(ctx, val.trim()),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (newName != null && newName.isNotEmpty) {
      await GroupService.instance.renameGroup(
        groupId: group.id,
        newName: newName,
      );
      messenger.clearSnackBars();
      messenger.showSnackBar(
        SnackBar(
          content: Text('Group renamed to "$newName"'),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _confirmArchiveGroup(
    BuildContext context,
    GroupModel group,
    String userId,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Archive Group?'),
        content: Text(
          'Move "${group.name}" to Archived Groups? You can restore it to the front screen anytime.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Archive'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await GroupService.instance.archiveGroup(
        groupId: group.id,
        userId: userId,
      );
      messenger.clearSnackBars();
      messenger.showSnackBar(
        SnackBar(
          content: Text('"${group.name}" archived'),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _showGroupOptions(BuildContext hostContext) {
    showModalBottomSheet<void>(
      context: hostContext,
      backgroundColor: hostContext.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14.0)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20.0, 18.0, 20.0, 20.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Group',
                style: TextStyle(
                  fontSize: 17.5,
                  fontWeight: FontWeight.w700,
                  color: ctx.textPrimary,
                ),
              ),
              const SizedBox(height: 14.0),
              OutlinedButton.icon(
                key: const Key('group_option_join_btn'),
                icon: const Icon(Icons.group_add_outlined, size: 19),
                label: const Text('Join Group'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: ctx.textPrimary,
                  side: BorderSide(color: ctx.borderStrong),
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.of(hostContext).push(
                    MaterialPageRoute(
                      builder: (_) => const JoinGroupScreen(),
                    ),
                  );
                },
              ),
              const SizedBox(height: 10.0),
              ElevatedButton.icon(
                key: const Key('group_option_create_btn'),
                icon: const Icon(Icons.add, size: 19),
                label: const Text('Create Group'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: ctx.accentPrimary,
                  foregroundColor: ctx.accentOnPrimary,
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.of(hostContext).push(
                    MaterialPageRoute(
                      builder: (_) => const CreateGroupScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openManualAddSheet(BuildContext hostContext) async {
    final messenger = ScaffoldMessenger.of(hostContext);
    final result = await showModalBottomSheet<String>(
      context: hostContext,
      isScrollControlled: true,
      backgroundColor: hostContext.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14.0)),
      ),
      builder: (_) => const SettleSmsSheet(),
    );

    if (result != null && result.isNotEmpty && mounted) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(result),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<UserModel?>(
      stream: AuthService.instance.authStateChanges,
      initialData: AuthService.instance.currentUser,
      builder: (context, userSnapshot) {
        final currentUser = userSnapshot.data ?? AuthService.instance.currentUser;
        if (currentUser == null) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        return Scaffold(
          backgroundColor: context.bgPage,
          floatingActionButton: FloatingActionButton(
            key: const Key('groups_manual_add_fab'),
            tooltip: 'Add Entry',
            backgroundColor: context.accentPrimary,
            foregroundColor: context.accentOnPrimary,
            elevation: 3.0,
            onPressed: () => _openManualAddSheet(this.context),
            child: const Icon(Icons.add_rounded, size: 28),
          ),
          drawer: Drawer(
            backgroundColor: context.bgSurface,
            child: SafeArea(
              child: Column(
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(20.0, 20.0, 10.0, 18.0),
                    color: const Color(0xFF0F172A),
                    child: Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            key: const Key('drawer_profile_btn'),
                            borderRadius: BorderRadius.circular(8.0),
                            onTap: () => _showEditNameDialog(this.context, currentUser),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 22,
                                  backgroundColor: Colors.white.withValues(alpha: 0.16),
                                  child: Text(
                                    currentUser.name.isNotEmpty
                                        ? currentUser.name[0].toUpperCase()
                                        : 'U',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 18.0,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14.0),
                                Expanded(
                                  child: Text(
                                    currentUser.name.isNotEmpty ? currentUser.name : 'User',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 17.5,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6.0),
                                const Icon(
                                  Icons.edit_outlined,
                                  size: 17,
                                  color: Color(0xFFCBD5E1),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 4.0),
                        ValueListenableBuilder<ThemeMode>(
                          valueListenable: ThemeService.instance.themeMode,
                          builder: (context, mode, _) {
                            final isDark = mode == ThemeMode.dark;
                            return IconButton(
                              key: const Key('drawer_theme_toggle_btn'),
                              tooltip: isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
                              icon: Icon(
                                isDark ? Icons.light_mode_rounded : Icons.dark_mode_outlined,
                                color: Colors.white,
                                size: 21,
                              ),
                              onPressed: () => ThemeService.instance.toggleTheme(),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.symmetric(vertical: 8.0),
                      children: [
                        StreamBuilder<List<UnsettledSmsModel>>(
                          stream: SmsService.instance.streamUnsettled(currentUser.id),
                          initialData: SmsService.instance.getCachedUnsettled(currentUser.id),
                          builder: (context, smsSnap) {
                            final count = smsSnap.data?.length ?? 0;
                            return ListTile(
                              key: const Key('drawer_unsettled_btn'),
                              leading: Icon(
                                Icons.mark_email_unread_outlined,
                                color: context.textPrimary,
                              ),
                              title: const Text(
                                'Unsettled Messages',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                              trailing: count > 0
                                  ? Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8.0,
                                        vertical: 2.0,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFDC2626),
                                        borderRadius: BorderRadius.circular(12.0),
                                      ),
                                      child: Text(
                                        '$count',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    )
                                  : null,
                              onTap: () {
                                Navigator.pop(context);
                                Navigator.of(this.context).push(
                                  MaterialPageRoute(
                                    builder: (_) => const UnsettledSmsScreen(),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                        ListTile(
                          key: const Key('groups_receive_qr_btn'),
                          leading: Icon(
                            Icons.qr_code_2_rounded,
                            color: context.textPrimary,
                          ),
                          title: const Text(
                            'Receive QR',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: const Text(
                            'Generate & share UPI payment QR',
                            style: TextStyle(fontSize: 11.5),
                          ),
                          onTap: () {
                            Navigator.pop(context);
                            Navigator.of(this.context).push(
                              MaterialPageRoute(
                                builder: (_) => const ReceiveQrScreen(),
                              ),
                            );
                          },
                        ),
                        ListTile(
                          key: const Key('drawer_splitwise_btn'),
                          leading: Icon(
                            Icons.call_split_rounded,
                            color: context.textPrimary,
                          ),
                          title: const Text(
                            'Splitwise',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          onTap: () {
                            Navigator.pop(context);
                            Navigator.of(this.context).push(
                              MaterialPageRoute(
                                builder: (_) => const SplitwiseHomeScreen(),
                              ),
                            );
                          },
                        ),
                        ListTile(
                          key: const Key('drawer_udhaar_btn'),
                          leading: Icon(
                            Icons.menu_book_rounded,
                            color: context.textPrimary,
                          ),
                          title: const Text(
                            'Udhaar',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          onTap: () {
                            Navigator.pop(context);
                            Navigator.of(this.context).push(
                              MaterialPageRoute(
                                builder: (_) => const UdhaarScreen(),
                              ),
                            );
                          },
                        ),
                        ListTile(
                          key: const Key('drawer_transaction_summary_btn'),
                          leading: Icon(
                            Icons.pie_chart_outline_rounded,
                            color: context.textPrimary,
                          ),
                          title: const Text(
                            'Transaction Summary',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: const Text(
                            'Weekly, monthly, yearly & lifetime totals',
                            style: TextStyle(fontSize: 11.5),
                          ),
                          onTap: () {
                            Navigator.pop(context);
                            Navigator.of(this.context).push(
                              MaterialPageRoute(
                                builder: (_) => const TransactionSummaryScreen(),
                              ),
                            );
                          },
                        ),
                        ListTile(
                          key: const Key('drawer_group_btn'),
                          leading: Icon(
                            Icons.group_outlined,
                            color: context.textPrimary,
                          ),
                          title: const Text(
                            'Group',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          onTap: () {
                            Navigator.pop(context);
                            _showGroupOptions(this.context);
                          },
                        ),
                        StreamBuilder<List<GroupModel>>(
                          stream: GroupService.instance.streamUserGroups(currentUser.id),
                          initialData: GroupService.instance.getCachedUserGroups(currentUser.id),
                          builder: (context, groupSnap) {
                            final archivedCount = (groupSnap.data ?? [])
                                .where((g) => g.isArchivedFor(currentUser.id))
                                .length;
                            return ListTile(
                              key: const Key('drawer_archived_groups_btn'),
                              leading: Icon(
                                Icons.archive_outlined,
                                color: context.textPrimary,
                              ),
                              title: const Text(
                                'Archived Groups',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                              trailing: archivedCount > 0
                                  ? Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8.0,
                                        vertical: 2.0,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF475569),
                                        borderRadius: BorderRadius.circular(12.0),
                                      ),
                                      child: Text(
                                        '$archivedCount',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    )
                                  : null,
                              onTap: () {
                                Navigator.pop(context);
                                Navigator.of(this.context).push(
                                  MaterialPageRoute(
                                    builder: (_) => const ArchivedGroupsScreen(),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    key: const Key('drawer_logout_btn'),
                    leading: const Icon(
                      Icons.logout_outlined,
                      color: Color(0xFFDC2626),
                    ),
                    title: const Text(
                      'Log Out',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFDC2626),
                      ),
                    ),
                    onTap: () async {
                      Navigator.pop(context);
                      final confirmed = await showDialog<bool>(
                        context: this.context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Log Out'),
                          content: const Text('Are you sure you want to log out?'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('Cancel'),
                            ),
                            ElevatedButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('Log Out'),
                            ),
                          ],
                        ),
                      );
                      if (confirmed == true) {
                        await AuthService.instance.logOut();
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
          body: SafeArea(
            child: Stack(
              children: [
                Column(
                  children: [
                    const SizedBox(height: 54.0),
                    // Unsettled SMS Banner (shown when caught debit/credit SMS entries await action)
                StreamBuilder<List<UnsettledSmsModel>>(
                  stream: SmsService.instance.streamUnsettled(currentUser.id),
                  initialData: SmsService.instance.getCachedUnsettled(currentUser.id),
                  builder: (context, smsSnap) {
                    final unsettled = smsSnap.data ?? [];
                    if (unsettled.isEmpty) {
                      return const SizedBox.shrink();
                    }
                    final count = unsettled.length;
                    return InkWell(
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const UnsettledSmsScreen(),
                          ),
                        );
                      },
                      child: Container(
                        width: double.infinity,
                        margin: const EdgeInsets.fromLTRB(16.0, 12.0, 16.0, 0.0),
                        padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 12.0),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F172A),
                          borderRadius: BorderRadius.circular(6.0),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.sms_outlined,
                              color: Colors.white,
                              size: 20,
                            ),
                            const SizedBox(width: 12.0),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '$count Unsettled ${count == 1 ? "Message" : "Messages"}',
                                    style: const TextStyle(
                                      fontSize: 14.0,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const Text(
                                    'Tap to add to a Group or Udhaar, or decline',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: Color(0xFFCBD5E1),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: Colors.white,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),

            // Groups List
            Expanded(
              child: StreamBuilder<List<GroupModel>>(
                initialData: GroupService.instance.getCachedUserGroups(currentUser.id),
                stream: GroupService.instance.streamUserGroups(currentUser.id),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final allGroups = snapshot.data ?? [];
                  final streamGroups = allGroups
                      .where((g) => !g.isArchivedFor(currentUser.id))
                      .toList();
                  final archivedCount = allGroups.length - streamGroups.length;

                  if (streamGroups.isEmpty) {
                    _localGroups = null;
                    _lastFingerprint = null;
                    if (archivedCount > 0) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32.0),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.archive_outlined, size: 48, color: context.textMuted),
                              const SizedBox(height: 14.0),
                              Text(
                                'All groups are archived',
                                style: TextStyle(
                                  fontSize: 17.0,
                                  fontWeight: FontWeight.w700,
                                  color: context.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 8.0),
                              Text(
                                'You have $archivedCount archived ${archivedCount == 1 ? "group" : "groups"}.',
                                style: TextStyle(fontSize: 13.0, color: context.textSecondary),
                              ),
                              const SizedBox(height: 16.0),
                              OutlinedButton.icon(
                                onPressed: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => const ArchivedGroupsScreen(),
                                    ),
                                  );
                                },
                                icon: const Icon(Icons.unarchive_outlined, size: 18),
                                label: const Text('View Archived Groups'),
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                    return const EmptyState(
                      icon: Icons.group_outlined,
                      title: 'No shared groups yet',
                      subtitle:
                          'Create a group to track expenses with your partner,\nor enter a 6-character code to join an existing group.',
                    );
                  }

                  final savedOrder = GroupService.instance.getCachedUserGroupOrder(currentUser.id);

                  // Check if the stream groups changed (added, removed, or properties updated)
                  final currentFingerprint = streamGroups
                      .map((g) => '${g.id}:${g.name}:${g.members.length}:${g.maxMembers}:${g.archivedBy.join(",")}')
                      .join('|');

                  if (_localGroups == null || _localGroups!.isEmpty) {
                    _lastFingerprint = currentFingerprint;
                    _localGroups = GroupService.instance.sortGroupsByOrder(streamGroups, savedOrder);
                  } else if (_lastFingerprint != currentFingerprint) {
                    _lastFingerprint = currentFingerprint;
                    final currentLocalOrder = _localGroups!.map((g) => g.id).toList();
                    _localGroups = GroupService.instance.sortGroupsByOrder(streamGroups, currentLocalOrder);
                  }

                  final displayGroups = _localGroups ?? streamGroups;

                  return Theme(
                    data: Theme.of(context).copyWith(
                      canvasColor: Colors.transparent,
                    ),
                    child: ReorderableListView.builder(
                      padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 88.0),
                      itemCount: displayGroups.length,
                      buildDefaultDragHandles: false,
                      proxyDecorator: (Widget child, int index, Animation<double> animation) {
                        return Material(
                          elevation: 6.0,
                          color: Colors.transparent,
                          shadowColor: Colors.black26,
                          borderRadius: BorderRadius.circular(4.0),
                          child: child,
                        );
                      },
                      onReorder: (int oldIndex, int newIndex) {
                        setState(() {
                          if (newIndex > oldIndex) {
                            newIndex -= 1;
                          }
                          final item = _localGroups!.removeAt(oldIndex);
                          _localGroups!.insert(newIndex, item);
                        });
                        final orderedIds = _localGroups!.map((g) => g.id).toList();
                        GroupService.instance.saveUserGroupOrder(currentUser.id, orderedIds);
                      },
                      itemBuilder: (context, index) {
                        final group = displayGroups[index];
                        return LongerHoldDragStartListener(
                          key: ValueKey(group.id),
                          index: index,
                          delay: const Duration(milliseconds: 1000),
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 12.0),
                            child: _buildGroupCard(context, group, currentUser.id),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
        Positioned(
          top: 8.0,
          left: 14.0,
          child: Builder(
            builder: (btnContext) => StreamBuilder<List<UnsettledSmsModel>>(
              stream: SmsService.instance.streamUnsettled(currentUser.id),
              initialData: SmsService.instance.getCachedUnsettled(currentUser.id),
              builder: (context, smsSnap) {
                final count = smsSnap.data?.length ?? 0;
                return Material(
                  color: context.bgSurface,
                  elevation: 2.5,
                  shadowColor: Colors.black.withValues(alpha: 0.14),
                  shape: CircleBorder(
                    side: BorderSide(color: context.borderSubtle, width: 1.0),
                  ),
                  child: IconButton(
                    key: const Key('groups_menu_btn'),
                    tooltip: 'Menu',
                    icon: Badge(
                      isLabelVisible: count > 0,
                      label: Text('$count'),
                      backgroundColor: const Color(0xFFDC2626),
                      child: Icon(
                        Icons.menu_rounded,
                        size: 22,
                        color: context.textPrimary,
                      ),
                    ),
                    onPressed: () => Scaffold.of(btnContext).openDrawer(),
                  ),
                );
              },
            ),
          ),
        ),
        Positioned(
          top: 8.0,
          right: 14.0,
          child: Material(
            color: context.bgSurface,
            elevation: 2.5,
            shadowColor: Colors.black.withValues(alpha: 0.14),
            shape: CircleBorder(
              side: BorderSide(color: context.borderSubtle, width: 1.0),
            ),
            child: IconButton(
              key: const Key('groups_recent_tx_btn'),
              tooltip: 'Recent Group Transactions',
              icon: Icon(
                Icons.receipt_long_outlined,
                size: 21,
                color: context.textPrimary,
              ),
              onPressed: () => showRecentGroupTransactionsSheet(
                context: this.context,
                userId: currentUser.id,
              ),
            ),
          ),
        ),
      ],
    ),
  ),
);
  },
);
}

  Widget _buildGroupCard(BuildContext context, GroupModel group, String userId) {
    return InkWell(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ExpenseHomeScreen(group: group),
          ),
        );
      },
      borderRadius: BorderRadius.circular(4.0),
      child: Container(
        padding: const EdgeInsets.all(16.0),
        decoration: BoxDecoration(
          color: context.bgSurface,
          borderRadius: BorderRadius.circular(4.0),
          border: Border.all(color: context.borderSubtle),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    group.name,
                    style: TextStyle(
                      fontSize: 17.0,
                      fontWeight: FontWeight.w600,
                      color: context.textPrimary,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 3.0),
                  decoration: BoxDecoration(
                    color: group.isFull
                        ? context.bgSubtle
                        : (context.isDarkMode ? const Color(0xFF78350F) : const Color(0xFFFEF3C7)),
                    borderRadius: BorderRadius.circular(4.0),
                  ),
                  child: Text(
                    '${group.members.length}/${group.maxMembers} ${group.maxMembers == 1 ? "member" : "members"}',
                    style: TextStyle(
                      fontSize: 11.0,
                      fontWeight: FontWeight.w600,
                      color: group.isFull
                          ? context.textSecondary
                          : (context.isDarkMode ? const Color(0xFFFDE68A) : const Color(0xFF92400E)),
                    ),
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Group Options',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  icon: Icon(
                    Icons.more_vert_rounded,
                    size: 19,
                    color: context.textMuted,
                  ),
                  onSelected: (value) {
                    if (value == 'rename') {
                      _showRenameGroupDialog(context, group);
                    } else if (value == 'archive') {
                      _confirmArchiveGroup(context, group, userId);
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'rename',
                      child: Row(
                        children: [
                          Icon(Icons.edit_outlined, size: 18),
                          SizedBox(width: 8),
                          Text('Rename Group'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'archive',
                      child: Row(
                        children: [
                          Icon(Icons.archive_outlined, size: 18),
                          SizedBox(width: 8),
                          Text('Archive Group'),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12.0),
            Row(
              children: [
                if (group.supportsInvite) ...[
                  Text(
                    'Invite Code: ',
                    style: TextStyle(
                      fontSize: 12.0,
                      color: context.textMuted,
                    ),
                  ),
                  Text(
                    group.inviteCode,
                    style: TextStyle(
                      fontSize: 13.0,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      color: context.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 8.0),
                  InkWell(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: group.inviteCode));
                      final messenger = ScaffoldMessenger.of(context);
                      messenger.clearSnackBars();
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text('Invite code "${group.inviteCode}" copied!'),
                          duration: const Duration(seconds: 2),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(4.0),
                      child: Icon(
                        Icons.copy_rounded,
                        size: 14.0,
                        color: context.textMuted,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                Text(
                  'Open Tracker →',
                  style: TextStyle(
                    fontSize: 13.0,
                    fontWeight: FontWeight.w600,
                    color: context.textPrimary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
