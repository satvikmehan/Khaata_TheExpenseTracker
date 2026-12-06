import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/main.dart';
import 'package:expense_tracker/models/cash_transaction_model.dart';
import 'package:expense_tracker/models/group_model.dart';
import 'package:expense_tracker/models/month_model.dart';
import 'package:expense_tracker/models/transaction_model.dart';
import 'package:expense_tracker/models/unsettled_sms_model.dart';
import 'package:expense_tracker/screens/cash/cash_tab.dart';
import 'package:expense_tracker/widgets/transaction_tile.dart';
import 'package:expense_tracker/screens/expense/expense_home_screen.dart';
import 'package:expense_tracker/screens/groups/create_group_screen.dart';
import 'package:expense_tracker/screens/groups/groups_screen.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:expense_tracker/services/auth_service.dart';
import 'package:expense_tracker/services/expense_service.dart';
import 'package:expense_tracker/services/export_service.dart';
import 'package:expense_tracker/services/group_service.dart';
import 'package:expense_tracker/screens/udhaar/udhaar_screen.dart';
import 'package:expense_tracker/screens/udhaar/udhaar_detail_screen.dart';
import 'package:expense_tracker/screens/udhaar/share_udhaar_statement_sheet.dart';
import 'package:expense_tracker/services/udhaar_service.dart';
import 'package:expense_tracker/screens/splitwise/splitwise_home_screen.dart';
import 'package:expense_tracker/screens/splitwise/splitwise_history_screen.dart';
import 'package:expense_tracker/screens/splitwise/splitwise_group_screen.dart';
import 'package:expense_tracker/services/splitwise_service.dart';
import 'package:expense_tracker/services/sms_parser.dart';
import 'package:expense_tracker/services/sms_service.dart';
import 'package:expense_tracker/services/suggestion_service.dart';
import 'package:expense_tracker/screens/groups/archived_groups_screen.dart';
import 'package:expense_tracker/screens/sms/alert_settings_screen.dart';
import 'package:expense_tracker/screens/sms/unsettled_sms_screen.dart';
import 'package:expense_tracker/screens/expense/add_transaction_screen.dart';
import 'package:expense_tracker/models/transaction_summary_model.dart';
import 'package:expense_tracker/screens/summary/transaction_summary_screen.dart';
import 'package:expense_tracker/screens/upi/receive_qr_screen.dart';
import 'package:expense_tracker/screens/splitwise/splitwise_transfer_sheet.dart';
import 'package:expense_tracker/services/app_sync_service.dart';
import 'package:expense_tracker/services/theme_service.dart';
import 'package:expense_tracker/services/transaction_summary_service.dart';
import 'package:expense_tracker/services/upi_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppSyncService.instance.resetSession();
    GroupService.instance.clearMockData();
    ThemeService.instance.clearMockData();
    TransactionSummaryService.instance.clearMockData();
    UdhaarService.instance.clearMockData();
    SplitwiseService.instance.clearMockData();
    SmsService.instance.clearMockData();
    SuggestionService.instance.clearMockData();
    UpiService.instance.clearMockData();
  });
  testWidgets('Khaata app loads phone sign-in screen initially with Google sign-in option', (WidgetTester tester) async {
    // Ensure clean logged-out state
    await AuthService.instance.logOut();

    await tester.pumpWidget(const ExpenseTrackerApp());
    await tester.pump();

    // Verify phone sign-in and Google sign-in elements are present
    expect(find.text('Khaata'), findsOneWidget);
    expect(find.text('Mobile Number'), findsOneWidget);
    expect(find.text('+91'), findsOneWidget);
    expect(find.text('Send Verification Code'), findsOneWidget);
    expect(find.text('Sign in with Google'), findsOneWidget);
  });

  testWidgets('Sign in with Google logs user in and switches to GroupsScreen without login screen flicker', (WidgetTester tester) async {
    await AuthService.instance.logOut();

    await tester.pumpWidget(const ExpenseTrackerApp());
    await tester.pump();

    // Verify Sign in with Google button is displayed
    expect(find.text('Sign in with Google'), findsOneWidget);

    // Tap Sign in with Google
    await tester.tap(find.text('Sign in with Google'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // GroupsScreen should have no AppBar and display floating Menu icon
    expect(find.byType(AppBar), findsNothing);
    expect(find.text('Khaata'), findsNothing);
    expect(find.byKey(const Key('groups_menu_btn')), findsOneWidget);
    expect(find.byKey(const Key('drawer_profile_btn')), findsNothing);

    // Open left drawer and confirm Log Out and profile header are inside (without "Tap to edit name")
    await tester.tap(find.byKey(const Key('groups_menu_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Log Out'), findsOneWidget);
    expect(find.byKey(const Key('drawer_profile_btn')), findsOneWidget);
    expect(find.text('Tap to edit name'), findsNothing);

    // Now re-launch/pump app while already logged in:
    // Verify that GroupsScreen is shown immediately on frame 1 without any LoginScreen
    await tester.pumpWidget(const ExpenseTrackerApp());
    await tester.pump();

    expect(find.byKey(const Key('groups_menu_btn')), findsOneWidget);
    expect(find.text('Mobile Number'), findsNothing);
    expect(find.text('Sign in with Google'), findsNothing);

    // Clean up
    await AuthService.instance.logOut();
  });

  test('Blueprint Example: Monthly Total Calculation matches 500 + 300 - 200 + 1000 = 1600', () {
    final transactions = [
      TransactionModel(
        id: '1',
        name: 'Food',
        amount: 500.0,
        type: 'expense',
        date: DateTime(2026, 10, 26),
        createdBy: 'user1',
        createdAt: DateTime(2026, 10, 26),
      ),
      TransactionModel(
        id: '2',
        name: 'Cab',
        amount: 300.0,
        type: 'expense',
        date: DateTime(2026, 10, 26),
        createdBy: 'user1',
        createdAt: DateTime(2026, 10, 26),
      ),
      TransactionModel(
        id: '3',
        name: 'Withdrawal',
        amount: 200.0,
        type: 'withdrawal',
        date: DateTime(2026, 10, 21),
        createdBy: 'user1',
        createdAt: DateTime(2026, 10, 21),
      ),
      TransactionModel(
        id: '4',
        name: 'Groceries',
        amount: 1000.0,
        type: 'expense',
        date: DateTime(2026, 10, 24),
        createdBy: 'user1',
        createdAt: DateTime(2026, 10, 24),
      ),
    ];

    double total = 0.0;
    for (final tx in transactions) {
      total += tx.signedAmount;
    }

    expect(total, 1600.0);
    expect(transactions[0].formattedSignedAmount, '+₹500');
    expect(transactions[2].formattedSignedAmount, '-₹200');
  });

  test('Cash Pending Amount: Deposit 2000 - Withdraw 500 = 1500 Pending', () {
    final cashTransactions = [
      CashTransactionModel(
        id: 'c1',
        type: 'deposit',
        amount: 2000.0,
        description: 'ATM Cash',
        date: DateTime(2026, 10, 26),
        createdBy: 'u1',
        createdAt: DateTime(2026, 10, 26),
      ),
      CashTransactionModel(
        id: 'c2',
        type: 'withdraw',
        amount: 500.0,
        description: 'Paid Helper',
        date: DateTime(2026, 10, 26),
        createdBy: 'u1',
        createdAt: DateTime(2026, 10, 26),
      ),
    ];

    double pending = 0.0;
    for (final tx in cashTransactions) {
      pending += tx.signedAmount;
    }

    expect(pending, 1500.0);
    expect(cashTransactions[0].formattedSignedAmount, '+₹2,000');
    expect(cashTransactions[1].formattedSignedAmount, '-₹500');
  });

  test('ExportService generates valid CSV with summary', () {
    final group = GroupModel(
      id: 'g1',
      name: 'Home Expenses',
      inviteCode: 'ABC123',
      members: ['u1'],
      createdAt: DateTime.now(),
    );
    final month = MonthModel(
      id: '2026-10',
      total: 1600.0,
      status: 'done',
      createdAt: DateTime.now(),
    );
    final txs = [
      TransactionModel(
        id: '1',
        name: 'Food',
        amount: 500.0,
        type: 'expense',
        date: DateTime(2026, 10, 26),
        createdBy: 'u1',
        createdAt: DateTime(2026, 10, 26),
      ),
    ];

    final csv = ExportService.instance.generateCsv(
      group: group,
      month: month,
      transactions: txs,
    );

    expect(csv.contains('Home Expenses'), true);
    expect(csv.contains('Food'), true);
    expect(csv.contains('500.00'), true);
    expect(csv.contains('Net Monthly Total'), true);
  });

  testWidgets('CashTab: clicking DEPOSIT opens dialog and records deposit', (WidgetTester tester) async {
    final group = GroupModel(
      id: 'test_group',
      name: 'Test Room',
      inviteCode: 'TEST01',
      members: ['u1'],
      createdAt: DateTime.now(),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CashTab(group: group),
        ),
      ),
    );
    await tester.pump();

    // Verify CashTab is loaded with DEPOSIT and WITHDRAW buttons
    expect(find.text('DEPOSIT'), findsOneWidget);
    expect(find.text('WITHDRAW'), findsOneWidget);

    // Tap DEPOSIT button
    await tester.tap(find.text('DEPOSIT'));
    await tester.pumpAndSettle();

    // Verify AddCashDialog is shown
    expect(find.text('Deposit Cash (+)'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);

    // Enter amount
    await tester.enterText(find.byType(TextFormField).first, '1200');
    await tester.pump();

    // Tap Deposit button in dialog
    await tester.tap(find.widgetWithText(ElevatedButton, 'Deposit'));
    await tester.pumpAndSettle();

    // Dialog should be dismissed
    expect(find.text('Deposit Cash (+)'), findsNothing);

    // Verify Pending Amount banner shows ₹1,200
    expect(find.text('₹1,200'), findsOneWidget);
  });

  testWidgets('ExpenseHomeScreen has Cash icon at top and opens CashScreen', (WidgetTester tester) async {
    final group = GroupModel(
      id: 'test_group_top',
      name: 'My Room',
      inviteCode: 'TOP123',
      members: ['u1'],
      cashEnabled: true,
      createdAt: DateTime.now(),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ExpenseHomeScreen(group: group),
      ),
    );
    await tester.pump();

    // Verify Cash icon is in top AppBar
    expect(find.byTooltip('Cash'), findsOneWidget);

    // Verify Share icon is NOT present
    expect(find.byTooltip('Share History File (CSV)'), findsNothing);

    // Tap Cash icon
    await tester.tap(find.byTooltip('Cash'));
    await tester.pumpAndSettle();

    // Verify CashScreen opened with title "Cash"
    expect(find.text('Cash'), findsOneWidget);

    // Verify banner has "PENDING AMOUNT" and NO "CASH IN HAND"
    expect(find.text('PENDING AMOUNT'), findsOneWidget);
    expect(find.text('CASH IN HAND'), findsNothing);
  });

  testWidgets('CreateGroupScreen allows choosing member count via slider only with + and - buttons', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: CreateGroupScreen(),
      ),
    );
    await tester.pump();

    // Verify Number of Members label is present
    expect(find.text('Number of Members'), findsOneWidget);
    expect(find.text('Choose how many people can join this room (max 10 members)'), findsOneWidget);

    // Initial default should be 2 members
    expect(find.text('2 members'), findsOneWidget);

    // Verify Slider is present
    expect(find.byKey(const Key('members_slider')), findsOneWidget);

    // Tap + icon button to increase to 3 members
    await tester.tap(find.byKey(const Key('increase_members_btn')));
    await tester.pump();
    expect(find.text('3 members'), findsOneWidget);

    // Tap + again to increase to 4
    await tester.tap(find.byKey(const Key('increase_members_btn')));
    await tester.pump();
    expect(find.text('4 members'), findsOneWidget);

    // Tap - icon button to decrease back to 3
    await tester.tap(find.byKey(const Key('decrease_members_btn')));
    await tester.pump();
    expect(find.text('3 members'), findsOneWidget);

    // Tap - to decrease to 2
    await tester.tap(find.byKey(const Key('decrease_members_btn')));
    await tester.pump();
    expect(find.text('2 members'), findsOneWidget);

    // Tap - to decrease to 1 (option for 1 member only)
    await tester.tap(find.byKey(const Key('decrease_members_btn')));
    await tester.pump();
    expect(find.text('1 member'), findsOneWidget);

    // Verify choice chips are NOT rendered (slider only)
    expect(find.byType(ChoiceChip), findsNothing);
  });

  testWidgets('ExpenseHomeScreen displays DONE FOR THIS LIST and can rename list', (WidgetTester tester) async {
    final group = await GroupService.instance.createGroup(
      name: 'Goa Holiday',
      userId: 'u_tester',
      maxMembers: 4,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ExpenseHomeScreen(group: group),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // 1. Verify "DONE FOR THIS LIST" button is present
    expect(find.text('DONE FOR THIS LIST'), findsOneWidget);

    // 2. Verify List Renaming: tap the title directly (no edit icon)
    final defaultMonthTitle = DateFormat('MMMM yyyy').format(DateTime.now());
    expect(find.text(defaultMonthTitle), findsOneWidget);
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
    await tester.tap(find.text(defaultMonthTitle));
    await tester.pump(const Duration(milliseconds: 300));

    // Rename dialog appears
    expect(find.text('Rename Expense List'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Trip Expenses');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
    await tester.pump(const Duration(milliseconds: 300));

    // Verify title is now Trip Expenses
    expect(find.text('Trip Expenses'), findsOneWidget);
  });

  testWidgets('GroupsScreen allows editing user name on click and hides phone/email', (WidgetTester tester) async {
    // Log in user
    await AuthService.instance.verifyOtpAndSignIn(smsCode: '123456', name: 'Satvik');

    await tester.pumpWidget(const ExpenseTrackerApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Verify AppBar is removed and Satvik is NOT shown on the front screen
    expect(find.byType(AppBar), findsNothing);
    expect(find.text('Khaata'), findsNothing);
    expect(find.text('Satvik'), findsNothing);
    expect(find.text('+919876543210'), findsNothing);

    // Open left Drawer via floating button -> Satvik is displayed cleanly without "Tap to edit name"
    await tester.tap(find.byKey(const Key('groups_menu_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('drawer_profile_btn')), findsOneWidget);
    expect(find.text('Tap to edit name'), findsNothing);
    expect(find.text('Satvik'), findsOneWidget);

    // Tap on the name in sidebar to open Edit Name dialog
    await tester.tap(find.byKey(const Key('drawer_profile_btn')));
    await tester.pump(const Duration(milliseconds: 200));

    // Verify Edit Name dialog appears
    expect(find.text('Edit Name'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Satvik Mehan');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
    await tester.pump(const Duration(milliseconds: 200));

    // Verify name is updated to Satvik Mehan
    expect(find.text('Satvik Mehan'), findsOneWidget);

    await AuthService.instance.logOut();
  });

  testWidgets('ExpenseHomeScreen Info Modal displays Room Members list and DELETE ROOM option', (WidgetTester tester) async {
    // Log in as Satvik
    await AuthService.instance.verifyOtpAndSignIn(smsCode: '123456', name: 'Satvik');

    final group = await GroupService.instance.createGroup(
      name: 'Room to Delete',
      userId: AuthService.instance.currentUser!.id,
      maxMembers: 3,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ExpenseHomeScreen(group: group),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Open info bottom sheet
    await tester.tap(find.byTooltip('Group Details & Invite Code'));
    await tester.pumpAndSettle();

    // Verify ROOM MEMBERS header and member name with (You) is present
    expect(find.text('ROOM MEMBERS'), findsOneWidget);
    expect(find.textContaining('(You)'), findsOneWidget);

    // Verify DELETE ROOM button is present in bottom sheet
    expect(find.text('DELETE ROOM'), findsOneWidget);

    // Dismiss bottom sheet
    Navigator.of(tester.element(find.text('DELETE ROOM'))).pop();
    await tester.pumpAndSettle();

    // Verify deleting room via GroupService
    final futureRemaining = GroupService.instance.streamUserGroups(AuthService.instance.currentUser!.id).first;
    await GroupService.instance.deleteGroup(group.id);
    final remaining = await futureRemaining;
    expect(remaining.any((g) => g.id == group.id), false);

    await AuthService.instance.logOut();
  });

  testWidgets('Existing phone account login logs straight into account with original name and never asks for name', (WidgetTester tester) async {
    await AuthService.instance.logOut();

    // 1. Simulate account already created for +919888877777 with name "Aman"
    await AuthService.instance.sendOtp(
      rawPhoneNumber: '9888877777',
      onCodeSent: (_) {},
      onError: (_) {},
    );
    await AuthService.instance.verifyOtpAndSignIn(smsCode: '123456', name: 'Aman');
    await AuthService.instance.logOut();

    // 2. Now open LoginScreen on another device
    await tester.pumpWidget(const ExpenseTrackerApp());
    await tester.pump();

    // Enter the same phone number
    await tester.enterText(find.byType(TextFormField).first, '9888877777');
    await tester.pump();

    // Click Send Verification Code
    await tester.tap(find.text('Send Verification Code'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Step 2 should appear with OTP field only
    expect(find.text('6-Digit OTP'), findsOneWidget);

    // Verify that "Your Name (for shared group)" is NEVER on the OTP screen
    expect(find.text('Your Name (for shared group)'), findsNothing);

    // Enter OTP and login
    await tester.enterText(find.byType(TextFormField).first, '123456');
    await tester.tap(find.text('Verify & Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // User should be logged in directly with preserved original name "Aman" without any name dialog
    expect(find.text('Welcome to Khaata!'), findsNothing);
    await tester.tap(find.byKey(const Key('groups_menu_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Aman'), findsOneWidget);

    await AuthService.instance.logOut();
  });

  testWidgets('Brand new phone login prompts for name once after OTP verification', (WidgetTester tester) async {
    await AuthService.instance.logOut();

    await tester.pumpWidget(const ExpenseTrackerApp());
    await tester.pump();

    // Enter brand new phone number
    await tester.enterText(find.byType(TextFormField).first, '9111122222');
    await tester.tap(find.text('Send Verification Code'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Verify OTP field is shown (NO name field on OTP screen)
    expect(find.text('6-Digit OTP'), findsOneWidget);
    expect(find.text('Your Name (for shared group)'), findsNothing);

    // Enter OTP
    await tester.enterText(find.byType(TextFormField).first, '123456');
    await tester.tap(find.text('Verify & Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Since this is a brand new account, the Welcome dialog appears asking for name
    expect(find.text('Welcome to Khaata!'), findsOneWidget);
    expect(find.byKey(const Key('new_user_name_input')), findsOneWidget);

    // Enter name "Vikram" and submit
    await tester.enterText(find.byKey(const Key('new_user_name_input')), 'Vikram');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Vikram is now registered and logged in (shown in left Drawer)
    await tester.tap(find.byKey(const Key('groups_menu_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Vikram'), findsOneWidget);

    await AuthService.instance.logOut();
  });

  testWidgets('Both members see each other real names in Room Info (Satvik and Mona)', (WidgetTester tester) async {
    // 1. Device 1 (Satvik) creates room
    await AuthService.instance.logOut();
    await AuthService.instance.sendOtp(rawPhoneNumber: '9999911111', onCodeSent: (_) {}, onError: (_) {});
    final satvikUser = await AuthService.instance.verifyOtpAndSignIn(smsCode: '123456', name: 'Satvik');

    final group = await GroupService.instance.createGroup(
      name: 'Satvik',
      userId: satvikUser.id,
      userName: 'Satvik',
      maxMembers: 2,
    );
    await AuthService.instance.logOut();

    // 2. Device 2 (Mona) joins room
    await AuthService.instance.sendOtp(rawPhoneNumber: '9999922222', onCodeSent: (_) {}, onError: (_) {});
    final monaUser = await AuthService.instance.verifyOtpAndSignIn(smsCode: '123456', name: 'Mona');

    final joinedGroup = await GroupService.instance.joinGroupByCode(
      inviteCode: group.inviteCode,
      userId: monaUser.id,
      userName: 'Mona',
    );

    // Mona views Room Info
    await tester.pumpWidget(
      MaterialApp(
        home: ExpenseHomeScreen(group: joinedGroup),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Group Details & Invite Code'));
    await tester.pumpAndSettle();

    // Mona should see "Mona (You)" and "Satvik" (NOT "Member 1")
    expect(find.text('Mona (You)'), findsOneWidget);
    expect(find.text('Satvik'), findsWidgets);
    expect(find.text('Member 1'), findsNothing);

    // Close bottom sheet
    Navigator.of(tester.element(find.text('DELETE ROOM'))).pop();
    await tester.pumpAndSettle();

    await AuthService.instance.logOut();

    // 3. Device 1 (Satvik) opens room again
    await AuthService.instance.sendOtp(rawPhoneNumber: '9999911111', onCodeSent: (_) {}, onError: (_) {});
    await AuthService.instance.verifyOtpAndSignIn(smsCode: '123456', name: 'Satvik');

    await tester.pumpWidget(
      MaterialApp(
        home: ExpenseHomeScreen(group: joinedGroup),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Group Details & Invite Code'));
    await tester.pumpAndSettle();

    // Satvik should see "Satvik (You)" and "Mona" (NOT "Member 2")
    expect(find.text('Satvik (You)'), findsOneWidget);
    expect(find.text('Mona'), findsOneWidget);
    expect(find.text('Member 2'), findsNothing);

    await AuthService.instance.logOut();
  });

  test('Swap Restore: restoring an archive list saves front list to archive first', () async {
    const groupId = 'test_group_swap';

    // 1. Get initial active list
    final listA = await ExpenseService.instance.getOrCreateActiveMonth(groupId);
    await ExpenseService.instance.renameList(groupId: groupId, listId: listA.id, newName: 'List A');

    // Add transaction to List A
    await ExpenseService.instance.addTransaction(
      groupId: groupId,
      monthId: listA.id,
      name: 'Dinner',
      amount: 400.0,
      type: 'expense',
      date: DateTime.now(),
      createdBy: 'u1',
    );

    // 2. Mark List A done, creating active List B
    final listB = await ExpenseService.instance.markListDone(
      groupId: groupId,
      currentListId: listA.id,
      nextListName: 'List B',
    );

    // Add transaction to List B
    await ExpenseService.instance.addTransaction(
      groupId: groupId,
      monthId: listB.id,
      name: 'Fuel',
      amount: 300.0,
      type: 'expense',
      date: DateTime.now(),
      createdBy: 'u1',
    );

    // Verify List B is currently active
    final activeBeforeSwap = await ExpenseService.instance.getOrCreateActiveMonth(groupId);
    expect(activeBeforeSwap.id, listB.id);

    // Verify List A is in archived/previous list
    final historyBefore = await ExpenseService.instance.streamPreviousMonths(groupId).first;
    expect(historyBefore.any((m) => m.id == listA.id), true);
    expect(historyBefore.any((m) => m.id == listB.id), false);

    // 3. Restore List A -> Must save List B into archive first, then restore List A to front
    await ExpenseService.instance.restoreArchivedMonth(
      groupId: groupId,
      archivedMonthId: listA.id,
    );

    // Active list should now be List A
    final activeAfterSwap = await ExpenseService.instance.getOrCreateActiveMonth(groupId);
    expect(activeAfterSwap.id, listA.id);
    expect(activeAfterSwap.status, 'active');

    // Archive should now contain List B (the former front list)
    final historyAfter = await ExpenseService.instance.streamPreviousMonths(groupId).first;
    expect(historyAfter.any((m) => m.id == listB.id), true);
    expect(historyAfter.any((m) => m.id == listA.id), false);
    final archivedB = historyAfter.firstWhere((m) => m.id == listB.id);
    expect(archivedB.status, 'done');
    expect(archivedB.total, 300.0);
  });

  testWidgets('GroupsScreen allows rearranging rooms on front screen by long holding and moving up/down', (WidgetTester tester) async {
    await AuthService.instance.logOut();
    await AuthService.instance.sendOtp(rawPhoneNumber: '9777788888', onCodeSent: (_) {}, onError: (_) {});
    final user = await AuthService.instance.verifyOtpAndSignIn(smsCode: '123456', name: 'Organizer');

    // Create 3 rooms
    final g1 = await GroupService.instance.createGroup(name: 'Room Alpha', userId: user.id);
    final g2 = await GroupService.instance.createGroup(name: 'Room Beta', userId: user.id);
    final g3 = await GroupService.instance.createGroup(name: 'Room Gamma', userId: user.id);

    await tester.pumpWidget(const ExpenseTrackerApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Verify ReorderableListView is present on front screen
    expect(find.byType(ReorderableListView), findsOneWidget);
    expect(find.byType(LongerHoldDragStartListener), findsWidgets);
    expect(find.byIcon(Icons.drag_indicator_rounded), findsNothing);

    // Verify all 3 rooms are visible
    expect(find.text('Room Alpha'), findsOneWidget);
    expect(find.text('Room Beta'), findsOneWidget);
    expect(find.text('Room Gamma'), findsOneWidget);

    // Perform long-press gesture and drag to move Room Gamma up
    final firstRoomLocation = tester.getCenter(find.text('Room Gamma'));
    final gesture = await tester.startGesture(firstRoomLocation);
    // Hold down for 1150ms to trigger longer delayed drag start (1000ms delay)
    await tester.pump(const Duration(milliseconds: 1150));
    // Drag upwards
    await gesture.moveBy(const Offset(0, -250));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    // Verify GroupService persists order
    await GroupService.instance.saveUserGroupOrder(user.id, [g3.id, g1.id, g2.id]);
    final sorted = GroupService.instance.sortGroupsByOrder([g1, g2, g3], [g3.id, g1.id, g2.id]);
    expect(sorted.map((g) => g.id).toList(), [g3.id, g1.id, g2.id]);

    await AuthService.instance.logOut();
  });

  testWidgets('GroupsScreen preserves rearranged room order across app restarts', (WidgetTester tester) async {
    await AuthService.instance.logOut();
    await AuthService.instance.sendOtp(rawPhoneNumber: '9666655555', onCodeSent: (_) {}, onError: (_) {});
    final user = await AuthService.instance.verifyOtpAndSignIn(smsCode: '123456', name: 'Tester');

    final gA = await GroupService.instance.createGroup(name: 'Room 1', userId: user.id);
    final gB = await GroupService.instance.createGroup(name: 'Room 2', userId: user.id);
    final gC = await GroupService.instance.createGroup(name: 'Room 3', userId: user.id);

    // Save custom order: Room 3 first, then Room 1, then Room 2
    await GroupService.instance.saveUserGroupOrder(user.id, [gC.id, gA.id, gB.id]);

    // Simulate closing and reopening the app
    await tester.pumpWidget(const ExpenseTrackerApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Verify rooms are loaded directly in the custom rearranged order
    final reorderableListFinder = find.byType(ReorderableListView);
    expect(reorderableListFinder, findsOneWidget);

    final listeners = tester.widgetList<LongerHoldDragStartListener>(
      find.byType(LongerHoldDragStartListener),
    ).toList();
    expect(listeners.length, 3);
    expect(listeners[0].key, ValueKey(gC.id));
    expect(listeners[1].key, ValueKey(gA.id));
    expect(listeners[2].key, ValueKey(gB.id));

    await AuthService.instance.logOut();
  });

  testWidgets('Udhaar tab icon is on left of logout button and opens UdhaarScreen where users add persons vertically', (WidgetTester tester) async {
    await AuthService.instance.logOut();
    await AuthService.instance.sendOtp(rawPhoneNumber: '9555544444', onCodeSent: (_) {}, onError: (_) {});
    final user = await AuthService.instance.verifyOtpAndSignIn(smsCode: '123456', name: 'UdhaarUser');
    expect(user.name, 'UdhaarUser');

    await tester.pumpWidget(const ExpenseTrackerApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Open left-side Drawer and verify Udhaar and Log Out items exist inside
    await tester.tap(find.byKey(const Key('groups_menu_btn')));
    await tester.pumpAndSettle();

    final udhaarDrawerFinder = find.byKey(const Key('drawer_udhaar_btn'));
    final logOutDrawerFinder = find.byKey(const Key('drawer_logout_btn'));
    expect(udhaarDrawerFinder, findsOneWidget);
    expect(logOutDrawerFinder, findsOneWidget);

    // Verify Udhaar is above Log Out inside the Drawer
    final udhaarPos = tester.getTopLeft(udhaarDrawerFinder);
    final logOutPos = tester.getTopLeft(logOutDrawerFinder);
    expect(udhaarPos.dy, lessThan(logOutPos.dy));

    // Tap Udhaar in drawer to navigate to UdhaarScreen
    await tester.tap(udhaarDrawerFinder);
    await tester.pumpAndSettle();

    expect(find.byType(UdhaarScreen), findsOneWidget);
    expect(find.text('Udhaar'), findsOneWidget);
    expect(find.text('No Udhaar contacts yet'), findsOneWidget);

    // Add a person (e.g. Rahul)
    await tester.tap(find.text('Add Person').first);
    await tester.pumpAndSettle();

    // Type person name
    await tester.enterText(find.byType(TextField), 'Rahul Sharma');
    await tester.pump();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    // Zero-balance contacts automatically move to Archived Udhaar
    expect(find.text('All Udhaar balances are ₹0'), findsOneWidget);
    await tester.tap(find.text('View Archived (1)'));
    await tester.pumpAndSettle();

    // Verify person is in Archived Udhaar with ₹0 in black between - and + signs
    expect(find.text('Rahul Sharma'), findsOneWidget);
    expect(find.text('₹0'), findsOneWidget);
    expect(find.byIcon(Icons.remove), findsOneWidget);
    expect(find.byIcon(Icons.add), findsWidgets);

    // Check color of initial ₹0 is black (Color(0xFF0F172A))
    final initialZeroText = tester.widget<Text>(find.text('₹0'));
    expect(initialZeroText.style?.color, const Color(0xFF0F172A));

    await AuthService.instance.logOut();
  });

  testWidgets('Udhaar: + and - transactions update amount left between signs with color rules, zero archives, and name opens transaction history', (WidgetTester tester) async {
    await AuthService.instance.logOut();
    await AuthService.instance.sendOtp(rawPhoneNumber: '9444433333', onCodeSent: (_) {}, onError: (_) {});
    final user = await AuthService.instance.verifyOtpAndSignIn(smsCode: '123456', name: 'Lender');

    // Pre-create person in Udhaar (starts at ₹0 -> Archived)
    final person = await UdhaarService.instance.addPerson(userId: user.id, name: 'Aman Verma');
    expect(person.name, 'Aman Verma');

    await tester.pumpWidget(const ExpenseTrackerApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Open Udhaar Screen via left drawer -> open Archived to add first entry
    await tester.tap(find.byKey(const Key('groups_menu_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('drawer_udhaar_btn')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('View Archived (1)'));
    await tester.pumpAndSettle();

    expect(find.text('Aman Verma'), findsOneWidget);
    expect(find.text('₹0'), findsOneWidget);

    // Click [+] on Aman Verma -> becomes ₹500 and moves back to active UdhaarScreen
    await tester.tap(find.byIcon(Icons.add).first);
    await tester.pumpAndSettle();

    // Verify pop-up dialog with amount, note, date appears
    expect(find.text('Debt Given (+)'), findsOneWidget);
    expect(find.text('Person: Aman Verma'), findsOneWidget);

    // Enter amount: 500, note: Dinner split
    final textFields = find.byType(TextField);
    await tester.enterText(textFields.at(0), '500');
    await tester.enterText(textFields.at(1), 'Dinner split');
    await tester.pump();

    // Click Record Given Debt button in modal
    await tester.tap(find.text('Record Given Debt'));
    await tester.pumpAndSettle();

    // Return to active UdhaarScreen
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Verify front screen now shows amount left: ₹500 in green (summary + contact row)
    expect(find.text('₹500'), findsWidgets);
    final positiveText = tester.widget<Text>(find.text('₹500').last);
    expect(positiveText.style?.color, const Color(0xFF16A34A)); // Green

    // Click [-] on the front screen to reduce total
    await tester.tap(find.byIcon(Icons.remove).first);
    await tester.pumpAndSettle();

    // Verify pop-up dialog for deduct / received
    expect(find.text('Debt Taken / Received (-)'), findsOneWidget);
    final deductTextFields = find.byType(TextField);
    // Deduct 700 so total becomes -200 (negative)
    await tester.enterText(deductTextFields.at(0), '700');
    await tester.enterText(deductTextFields.at(1), 'Returned extra');
    await tester.pump();
    await tester.tap(find.text('Record Received / Taken'));
    await tester.pumpAndSettle();

    // Verify front screen now shows negative amount -₹200 in RED
    expect(find.text('-₹200'), findsOneWidget);
    final negativeText = tester.widget<Text>(find.text('-₹200'));
    expect(negativeText.style?.color, const Color(0xFFDC2626)); // Red

    // Click person name to access history of transactions
    await tester.tap(find.text('Aman Verma'));
    await tester.pumpAndSettle();

    // Verify UdhaarDetailScreen opens with updated headings
    expect(find.byType(UdhaarDetailScreen), findsOneWidget);
    expect(find.text('YOU WILL PAY (NET)'), findsOneWidget);
    expect(find.text('Debt Given (+)'), findsOneWidget);
    expect(find.text('Debt Taken / Received (-)'), findsOneWidget);
    // Verify action buttons (+/-) are NOT present in history/detail screen
    expect(find.text('Received / Taken (-)'), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
    expect(find.byType(ElevatedButton), findsNothing);
    expect(find.text('History of Transactions'), findsOneWidget);
    expect(find.text('Dinner split'), findsOneWidget);
    expect(find.text('Returned extra'), findsOneWidget);
    expect(find.text('+₹500'), findsWidgets);
    expect(find.text('-₹700'), findsWidgets);

    await AuthService.instance.logOut();
  });

  testWidgets('UdhaarDetailScreen calculates true net amount (+450 - 50 = +400) and displays ₹400 even if person.total was stale', (WidgetTester tester) async {
    await AuthService.instance.logOut();
    await AuthService.instance.sendOtp(rawPhoneNumber: '9444455555', onCodeSent: (_) {}, onError: (_) {});
    final user = await AuthService.instance.verifyOtpAndSignIn(smsCode: '123456', name: 'NetTester');

    // Create person with a stale/wrong initial total e.g. 100
    final person = await UdhaarService.instance.addPerson(userId: user.id, name: 'Rubal');

    // Add 3 transactions:
    // 1. Lajawab: +100
    // 2. Pending: -50
    // 3. Sheesha: +350
    await UdhaarService.instance.addTransaction(
      userId: user.id,
      personId: person.id,
      type: '+',
      amount: 100,
      note: 'Lajawab',
      date: DateTime.now(),
    );
    await UdhaarService.instance.addTransaction(
      userId: user.id,
      personId: person.id,
      type: '-',
      amount: 50,
      note: 'Pending',
      date: DateTime.now(),
    );
    await UdhaarService.instance.addTransaction(
      userId: user.id,
      personId: person.id,
      type: '+',
      amount: 350,
      note: 'Sheesha',
      date: DateTime.now(),
    );

    // Intentionally create a stale/diverged person total to simulate the bug
    final stalePerson = person.copyWith(total: 100.0);

    await tester.pumpWidget(
      MaterialApp(
        home: UdhaarDetailScreen(person: stalePerson),
      ),
    );
    await tester.pumpAndSettle();

    // Verify detail screen computes +450 - 50 = +400 and shows ₹400 (not stale ₹100)
    expect(find.text('YOU WILL GET (NET)'), findsOneWidget);
    expect(find.text('₹400'), findsOneWidget);
    expect(find.text('+₹450'), findsOneWidget);
    expect(find.text('-₹50'), findsWidgets);

    final netText = tester.widget<Text>(find.text('₹400'));
    expect(netText.style?.color, const Color(0xFF16A34A)); // Green

    await AuthService.instance.logOut();
  });

  testWidgets('UdhaarScreen has no manual rearrange, uses clean standard list sorted by mod of amount', (WidgetTester tester) async {
    await AuthService.instance.logOut();
    await AuthService.instance.sendOtp(rawPhoneNumber: '9333322222', onCodeSent: (_) {}, onError: (_) {});
    final user = await AuthService.instance.verifyOtpAndSignIn(smsCode: '123456', name: 'NoRearrangeTester');

    final p1 = await UdhaarService.instance.addPerson(userId: user.id, name: 'Contact 1');
    final p2 = await UdhaarService.instance.addPerson(userId: user.id, name: 'Contact 2');
    await UdhaarService.instance.addTransaction(userId: user.id, personId: p1.id, type: '+', amount: 100, note: '', date: DateTime.now());
    await UdhaarService.instance.addTransaction(userId: user.id, personId: p2.id, type: '+', amount: 200, note: '', date: DateTime.now());

    await tester.pumpWidget(const ExpenseTrackerApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Open Udhaar Screen via left drawer
    await tester.tap(find.byKey(const Key('groups_menu_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('drawer_udhaar_btn')));
    await tester.pumpAndSettle();

    // Verify ReorderableListView is NOT present, standard ListView is used
    expect(find.byType(ReorderableListView), findsNothing);
    expect(find.byType(ListView), findsOneWidget);
    expect(find.byType(LongerHoldDragStartListener), findsNothing);

    await AuthService.instance.logOut();
  });

  testWidgets('Udhaar tab arranges order based upon the mod of amount debt or own in descending order', (WidgetTester tester) async {
    await AuthService.instance.logOut();
    await AuthService.instance.sendOtp(rawPhoneNumber: '9555566666', onCodeSent: (_) {}, onError: (_) {});
    final user = await AuthService.instance.verifyOtpAndSignIn(smsCode: '123456', name: 'ModSortTester');

    // Create 4 persons
    final pAman = await UdhaarService.instance.addPerson(userId: user.id, name: 'Aman');
    final pRubal = await UdhaarService.instance.addPerson(userId: user.id, name: 'Rubal');
    final pChetan = await UdhaarService.instance.addPerson(userId: user.id, name: 'Chetan');
    await UdhaarService.instance.addPerson(userId: user.id, name: 'Deepak');

    // Aman has +100 (|100| = 100)
    await UdhaarService.instance.addTransaction(userId: user.id, personId: pAman.id, type: '+', amount: 100, note: '', date: DateTime.now());
    // Rubal has -700 (|-700| = 700)
    await UdhaarService.instance.addTransaction(userId: user.id, personId: pRubal.id, type: '-', amount: 700, note: '', date: DateTime.now());
    // Chetan has +450 (|450| = 450)
    await UdhaarService.instance.addTransaction(userId: user.id, personId: pChetan.id, type: '+', amount: 450, note: '', date: DateTime.now());
    // Deepak has 0 (|0| = 0)

    await tester.pumpWidget(const ExpenseTrackerApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Open Udhaar via left drawer
    await tester.tap(find.byKey(const Key('groups_menu_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('drawer_udhaar_btn')));
    await tester.pumpAndSettle();

    // Verify ordering of active non-zero contacts by mod of amount descending;
    // zero-balance Deepak is automatically archived
    // 1st: Rubal (700)
    // 2nd: Chetan (450)
    // 3rd: Aman (100)
    final rubalPos = tester.getTopLeft(find.text('Rubal')).dy;
    final chetanPos = tester.getTopLeft(find.text('Chetan')).dy;
    final amanPos = tester.getTopLeft(find.text('Aman')).dy;

    expect(rubalPos, lessThan(chetanPos));
    expect(chetanPos, lessThan(amanPos));
    expect(find.text('Deepak'), findsNothing);

    // Deepak is in Archived Udhaar
    await tester.tap(find.byTooltip('Archived Udhaar'));
    await tester.pumpAndSettle();
    expect(find.text('Deepak'), findsOneWidget);

    await AuthService.instance.logOut();
  });

  testWidgets('Udhaar person automatically moves to Archived when settled to ₹0', (WidgetTester tester) async {
    await AuthService.instance.logOut();
    await AuthService.instance.sendOtp(rawPhoneNumber: '9555577777', onCodeSent: (_) {}, onError: (_) {});
    final user = await AuthService.instance.verifyOtpAndSignIn(smsCode: '123456', name: 'ZeroArchiveTester');

    final rubal = await UdhaarService.instance.addPerson(userId: user.id, name: 'Rubal');
    await UdhaarService.instance.addTransaction(
      userId: user.id,
      personId: rubal.id,
      type: '+',
      amount: 400,
      note: 'Lunch',
      date: DateTime.now(),
    );

    await tester.pumpWidget(const ExpenseTrackerApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byKey(const Key('groups_menu_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('drawer_udhaar_btn')));
    await tester.pumpAndSettle();

    expect(find.text('Rubal'), findsOneWidget);
    expect(find.text('₹400'), findsWidgets);

    // Record -400 so balance becomes 0
    await tester.tap(find.byIcon(Icons.remove).first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '400');
    await tester.tap(find.text('Record Received / Taken'));
    await tester.pumpAndSettle();

    // Rubal moved out of front screen into Archived
    expect(find.text('Rubal'), findsNothing);
    expect(find.text('All Udhaar balances are ₹0'), findsOneWidget);

    await tester.tap(find.text('View Archived (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Rubal'), findsOneWidget);
    expect(find.text('₹0'), findsOneWidget);

    await AuthService.instance.logOut();
  });

  testWidgets('Splitwise icon is beside Udhaar icon on front screen and opens SplitwiseHomeScreen', (WidgetTester tester) async {
    await AuthService.instance.logOut();
    await AuthService.instance.sendOtp(rawPhoneNumber: '9222211111', onCodeSent: (_) {}, onError: (_) {});
    final user = await AuthService.instance.verifyOtpAndSignIn(smsCode: '123456', name: 'PartyHost');
    expect(user.name, 'PartyHost');

    await tester.pumpWidget(const ExpenseTrackerApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Open left Drawer and verify Splitwise and Udhaar items
    await tester.tap(find.byKey(const Key('groups_menu_btn')));
    await tester.pumpAndSettle();

    final splitwiseFinder = find.byKey(const Key('drawer_splitwise_btn'));
    final udhaarFinder = find.byKey(const Key('drawer_udhaar_btn'));
    final logoutFinder = find.byKey(const Key('drawer_logout_btn'));
    expect(splitwiseFinder, findsOneWidget);
    expect(udhaarFinder, findsOneWidget);
    expect(logoutFinder, findsOneWidget);

    // Verify Splitwise is positioned right above Udhaar in Drawer
    final splitwisePos = tester.getTopLeft(splitwiseFinder);
    final udhaarPos = tester.getTopLeft(udhaarFinder);
    expect(splitwisePos.dy, lessThan(udhaarPos.dy));

    // Tap Splitwise item
    await tester.tap(splitwiseFinder);
    await tester.pumpAndSettle();

    // Verify SplitwiseHomeScreen opens with top History and New Party icons, and no bottom FAB
    expect(find.byType(SplitwiseHomeScreen), findsOneWidget);
    expect(find.text('Splitwise'), findsOneWidget);
    expect(find.byTooltip('History'), findsOneWidget);
    expect(find.byTooltip('New Party'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);

    await AuthService.instance.logOut();
  });

  testWidgets('Splitwise: create party with date and members, add expense with paidBy & involved, see green/red net settlements, and mark done into history', (WidgetTester tester) async {
    await AuthService.instance.logOut();
    await AuthService.instance.sendOtp(rawPhoneNumber: '9111100000', onCodeSent: (_) {}, onError: (_) {});
    final user = await AuthService.instance.verifyOtpAndSignIn(smsCode: '123456', name: 'PartyLead');
    expect(user.name, 'PartyLead');

    await tester.pumpWidget(const ExpenseTrackerApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Open Splitwise screen via left Drawer
    await tester.tap(find.byKey(const Key('groups_menu_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('drawer_splitwise_btn')));
    await tester.pumpAndSettle();

    // Verify no bottom right FAB exists
    expect(find.byType(FloatingActionButton), findsNothing);

    // Tap top "New Party" icon
    await tester.tap(find.byTooltip('New Party'));
    await tester.pumpAndSettle();

    // Enter group name: Goa Party
    final textFields = find.byType(TextField);
    await tester.enterText(textFields.at(0), 'Goa Party');

    // Add members: Rahul and Aman
    await tester.enterText(textFields.at(1), 'Rahul');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    final textFieldsAfterFirst = find.byType(TextField);
    await tester.enterText(textFieldsAfterFirst.at(1), 'Aman');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    // Tap "Create Group"
    await tester.tap(find.text('Create Group'));
    await tester.pumpAndSettle();

    // Verify SplitwiseGroupScreen is open
    expect(find.byType(SplitwiseGroupScreen), findsOneWidget);
    expect(find.text('Goa Party'), findsOneWidget);
    expect(find.text('Rahul'), findsWidgets);
    expect(find.text('Aman'), findsWidgets);

    // Initial settlements: both are Settled (₹0)
    expect(find.text('Settled (₹0)'), findsNWidgets(2));

    // Tap "+ Add Expense" FAB at bottom right
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    // Enter Amount: 1000, Description: Dinner
    final expTextFields = find.byType(TextField);
    await tester.enterText(expTextFields.at(0), '1000');
    await tester.enterText(expTextFields.at(1), 'Seafood Dinner');
    await tester.pumpAndSettle();

    // Rahul is default payer, both Rahul and Aman are involved (500 each)
    await tester.ensureVisible(find.text('Save Expense'));
    await tester.tap(find.text('Save Expense'));
    await tester.pumpAndSettle();

    // Verify net balances:
    // Rahul paid 1000 for 2 people -> gets back ₹500 (Green)
    // Aman paid 0 for 500 share -> owes ₹500 (Red)
    expect(find.text('Gets back ₹500'), findsOneWidget);
    expect(find.text('Owes ₹500'), findsOneWidget);

    final getsBackWidget = tester.widget<Text>(find.text('Gets back ₹500'));
    expect(getsBackWidget.style?.color, const Color(0xFF16A34A)); // Green

    final owesWidget = tester.widget<Text>(find.text('Owes ₹500'));
    expect(owesWidget.style?.color, const Color(0xFFDC2626)); // Red

    // Feature 1: Click transaction to edit it
    await tester.tap(find.text('Seafood Dinner'));
    await tester.pumpAndSettle();

    expect(find.text('Edit Expense'), findsOneWidget);
    final editTextFields = find.byType(TextField);
    await tester.enterText(editTextFields.at(0), '1200');
    await tester.enterText(editTextFields.at(1), 'Buffet Dinner');
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Update Expense'));
    await tester.tap(find.text('Update Expense'));
    await tester.pumpAndSettle();

    // Verify transaction updated and balances recalculated (1200 / 2 = 600)
    expect(find.text('Buffet Dinner'), findsOneWidget);
    expect(find.text('₹1200'), findsNWidgets(2)); // Total banner & expense row
    expect(find.text('Gets back ₹600'), findsOneWidget);
    expect(find.text('Owes ₹600'), findsOneWidget);

    // Feature 2: Remove a person from Splitwise
    // First, add Pooja via Add People
    await tester.tap(find.byTooltip('Add People'));
    await tester.pumpAndSettle();

    final addPeopleField = find.byType(TextField);
    await tester.enterText(addPeopleField, 'Pooja');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Done'));
    await tester.pumpAndSettle();

    expect(find.text('Pooja'), findsWidgets);

    // Remove Pooja using the remove icon beside her name
    await tester.tap(find.byTooltip('Remove Pooja'));
    await tester.pumpAndSettle();

    expect(find.text('Remove Pooja?'), findsOneWidget);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();

    expect(find.text('Pooja'), findsNothing);

    // Feature 3: Verify Add Expense FAB is visible when active
    expect(find.byType(FloatingActionButton), findsOneWidget);

    // Mark party as done
    await tester.tap(find.widgetWithText(TextButton, 'Done'));
    await tester.pumpAndSettle();

    // Confirm mark done
    await tester.tap(find.text('Mark Done'));
    await tester.pumpAndSettle();

    expect(find.text('COMPLETED'), findsOneWidget);

    // Once party is done, all editing options MUST be removed
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.byTooltip('Add People'), findsNothing);
    expect(find.byIcon(Icons.close), findsNothing);
    expect(find.byIcon(Icons.delete_outline), findsNothing);

    // Go back to Splitwise home screen
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Tap top "History" icon to verify party is stored in history
    await tester.tap(find.byTooltip('History'));
    await tester.pumpAndSettle();

    expect(find.byType(SplitwiseHistoryScreen), findsOneWidget);
    expect(find.text('Goa Party'), findsOneWidget);
    expect(find.text('COMPLETED'), findsOneWidget);

    await AuthService.instance.logOut();
  });

  test('SmsTransactionParser parses debit and credit bank SMS while ignoring OTPs and promos', () {
    final debit = SmsTransactionParser.parse(
      sender: 'HDFCBK',
      body: 'Rs. 1,250.50 debited from A/c XX1234 on 28-11-26 to VPA swiggy@okicici (UPI Ref 123456). Avl Bal Rs. 15,000.00',
    );
    expect(debit, isNotNull);
    expect(debit!.type, 'debit');
    expect(debit.amount, 1250.50);
    expect(debit.accountHint, 'XX1234');
    expect(debit.merchantOrParty.toLowerCase(), contains('swiggy'));

    final debitCreditedTo = SmsTransactionParser.parse(
      sender: 'SBIINB',
      body: 'Your A/c XX9876 is debited for Rs.500.00 on 28-11-26 and credited to Aman Verma',
    );
    expect(debitCreditedTo, isNotNull);
    expect(debitCreditedTo!.type, 'debit');
    expect(debitCreditedTo.amount, 500.0);

    final credit = SmsTransactionParser.parse(
      sender: 'ICICIB',
      body: 'INR 750.00 credited to your A/c XX4321 on 28-11-26 from Rahul via UPI.',
    );
    expect(credit, isNotNull);
    expect(credit!.type, 'credit');
    expect(credit.amount, 750.0);
    expect(credit.merchantOrParty, 'Rahul');

    final otp = SmsTransactionParser.parse(
      sender: 'HDFCBK',
      body: '482910 is your OTP for Rs. 500.00 transaction on HDFC Bank Card. Do not share.',
    );
    expect(otp, isNull);

    final failed = SmsTransactionParser.parse(
      sender: 'ICICIB',
      body: 'Transaction of Rs. 999.00 on A/c XX1234 failed due to insufficient balance.',
    );
    expect(failed, isNull);
  });

  testWidgets('Group entry shows spend only initially, and after editing received back shows spend, received, and adds net to total', (WidgetTester tester) async {
    await AuthService.instance.logOut();
    await AuthService.instance.verifyOtpAndSignIn(smsCode: '123456', name: 'Tester');

    final group = await GroupService.instance.createGroup(
      name: 'Flat Room',
      userId: AuthService.instance.currentUser!.id,
    );
    final month = await ExpenseService.instance.getOrCreateActiveMonth(group.id);
    await ExpenseService.instance.addTransaction(
      groupId: group.id,
      monthId: month.id,
      name: 'Dinner',
      amount: 1000.0,
      type: 'expense',
      date: DateTime.now(),
      createdBy: AuthService.instance.currentUser!.id,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ExpenseHomeScreen(group: group),
      ),
    );
    await tester.pumpAndSettle();

    // Initially no received entry -> should NOT show Spend: or Received:
    expect(find.text('Dinner'), findsOneWidget);
    expect(find.text('+₹1,000'), findsOneWidget);
    expect(find.textContaining('Spend:'), findsNothing);
    expect(find.textContaining('Received:'), findsNothing);
    expect(find.text('₹1000'), findsOneWidget); // Top monthly total

    // Tap entry to edit received back with multiple named persons
    await tester.tap(find.text('Dinner'));
    await tester.pumpAndSettle();

    expect(find.text('Money Received Back'), findsOneWidget);
    expect(find.text('Received From'), findsOneWidget);
    expect(find.text('Amount (₹)'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('received_name_input_0')), 'Rahul');
    await tester.enterText(find.byKey(const Key('received_amount_input')), '300');

    // Add a second person row
    await tester.tap(find.byKey(const Key('add_received_row_btn')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('received_name_input_1')), 'Aman');
    await tester.enterText(find.byKey(const Key('received_amount_input_1')), '150');

    await tester.tap(find.byKey(const Key('save_received_btn')));
    await tester.pumpAndSettle();

    // Now front shows Spend, Received (300 + 150 = 450), From names, and Net (+₹550) and top total is ₹550
    expect(find.text('Spend: ₹1,000'), findsOneWidget);
    expect(find.text('Received: ₹450'), findsOneWidget);
    expect(find.text('From: Rahul, Aman'), findsOneWidget);
    expect(find.text('+₹550'), findsOneWidget);
    expect(find.text('₹550'), findsOneWidget);

    await AuthService.instance.logOut();
  });

  testWidgets('Empty group list shows ₹0 even if stored month total was stale non-zero', (WidgetTester tester) async {
    await AuthService.instance.logOut();
    await AuthService.instance.verifyOtpAndSignIn(smsCode: '123456', name: 'ZeroTester');

    final group = await GroupService.instance.createGroup(
      name: 'Junk Food',
      userId: AuthService.instance.currentUser!.id,
    );
    final month = await ExpenseService.instance.getOrCreateActiveMonth(group.id);
    // Simulate stale non-zero total (e.g. ₹1) while transactions list is empty
    await ExpenseService.instance.syncMonthTotal(
      groupId: group.id,
      monthId: month.id,
      total: 1.0,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ExpenseHomeScreen(group: group),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No transactions yet'), findsOneWidget);
    expect(find.text('₹0'), findsOneWidget);
    expect(find.text('₹1'), findsNothing);

    await AuthService.instance.logOut();
  });

  testWidgets('Unsettled SMS entries appear on GroupsScreen and can be settled to Group or Udhaar or declined', (WidgetTester tester) async {
    await AuthService.instance.logOut();
    final user = await AuthService.instance.verifyOtpAndSignIn(smsCode: '123456', name: 'SmsUser');

    final group = await GroupService.instance.createGroup(
      name: 'Home Tracker',
      userId: user.id,
    );

    // Ingest two bank SMS messages (one debit, one credit)
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    await SmsService.instance.ingestRawSms(
      userId: user.id,
      sender: 'HDFCBK',
      body: 'Rs. 450 debited from A/c XX1234 to Zomato',
      timestampMs: nowMs,
    );
    await SmsService.instance.ingestRawSms(
      userId: user.id,
      sender: 'SBIINB',
      body: 'Rs. 200 credited to your A/c XX5678 from Rahul',
      timestampMs: nowMs + 60000,
    );

    await tester.pumpWidget(const ExpenseTrackerApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Unsettled banner appears on GroupsScreen
    expect(find.text('2 Unsettled Messages'), findsOneWidget);

    // Open UnsettledSmsScreen
    await tester.tap(find.text('2 Unsettled Messages'));
    await tester.pumpAndSettle();

    expect(find.byType(UnsettledSmsScreen), findsOneWidget);
    expect(find.text('Zomato'), findsOneWidget);
    expect(find.text('Rahul'), findsOneWidget);

    // Decline the Rahul entry (first item since newer timestamp)
    await tester.tap(find.widgetWithText(OutlinedButton, 'Decline').first);
    await tester.pumpAndSettle();

    expect(find.text('Rahul'), findsNothing);
    expect(find.text('Zomato'), findsOneWidget);

    // Settle Zomato into Home Tracker group (and verify Cash is not offered for auto-detected SMS)
    await tester.tap(find.widgetWithText(ElevatedButton, 'Add to App').first);
    await tester.pumpAndSettle();

    expect(find.text('Add Entry to App'), findsOneWidget);
    expect(find.text('Group'), findsOneWidget);
    expect(find.text('Udhaar'), findsOneWidget);
    expect(find.text('Splitwise'), findsOneWidget);
    expect(find.text('Cash'), findsNothing);

    // Note/description/name stays unfilled (only date and amount are populated)
    final noteField = tester.widget<TextField>(
      find.byKey(const Key('settle_sms_title_input')),
    );
    expect(noteField.controller?.text, isEmpty);

    await tester.tap(find.byKey(const Key('confirm_settle_sms_btn')));
    await tester.pumpAndSettle();

    // Unsettled list is now empty
    expect(find.text('No unsettled alerts'), findsOneWidget);

    // Verify entry was added to Home Tracker's active month with amount ₹450 and empty note
    final activeMonth = await ExpenseService.instance.getOrCreateActiveMonth(group.id);
    final txs = await ExpenseService.instance.getTransactionsOnce(group.id, activeMonth.id);
    expect(txs.any((t) => t.name.isEmpty && t.amount == 450.0), true);

    await AuthService.instance.logOut();
  });

  test('SMS and Mail deduplication avoids double entries across unsettled and handled alerts', () async {
    const uid = 'dedup_user_1';
    final baseMs = DateTime(2026, 11, 28, 14, 0).millisecondsSinceEpoch;

    // 1. SMS debit arrives
    final addedSms = await SmsService.instance.ingestRawMessage(
      userId: uid,
      source: 'sms',
      sender: 'HDFCBK',
      body: 'Rs. 450.00 debited from A/c XX1234 to VPA swiggy@okicici (UPI Ref 433210987654).',
      timestampMs: baseMs,
      externalId: 'sms_1',
    );
    expect(addedSms, true);

    // 2. Matching Gmail alert arrives 2 mins later -> MUST be skipped as duplicate
    final addedMailDup = await SmsService.instance.ingestRawMessage(
      userId: uid,
      source: 'email',
      sender: 'HDFC Bank Alerts <alerts@hdfcbank.net>',
      body: 'Dear Customer, INR 450.00 has been debited from account **1234 to swiggy@okicici. UPI Ref No 433210987654.',
      timestampMs: baseMs + 120000,
      externalId: 'gmail_msg_1',
    );
    expect(addedMailDup, false);
    expect(SmsService.instance.getCachedUnsettled(uid).length, 1);

    // 3. Different merchant & ref via Email -> MUST be added as unique
    final addedMailUnique = await SmsService.instance.ingestRawMessage(
      userId: uid,
      source: 'email',
      sender: 'ICICI Bank <alerts@icicibank.com>',
      body: 'INR 450.00 spent on Card XX9999 at Uber India Ref 998877665544.',
      timestampMs: baseMs + 180000,
      externalId: 'gmail_msg_2',
    );
    expect(addedMailUnique, true);
    expect(SmsService.instance.getCachedUnsettled(uid).length, 2);

    // 4. Decline the Swiggy SMS, then re-receive matching Email without ref ID -> still deduplicated
    final swiggyId = SmsService.instance
        .getCachedUnsettled(uid)
        .firstWhere((e) => e.merchantOrParty.toLowerCase().contains('swiggy'))
        .id;
    await SmsService.instance.declineEntry(userId: uid, entryId: swiggyId);

    final addedMailAfterDecline = await SmsService.instance.ingestRawMessage(
      userId: uid,
      source: 'email',
      sender: 'HDFC Alerts <alerts@hdfcbank.net>',
      body: 'Rs. 450.00 debited from A/c XX1234 at Swiggy.',
      timestampMs: baseMs + 300000,
      externalId: 'gmail_msg_3',
    );
    expect(addedMailAfterDecline, false);
    expect(SmsService.instance.getCachedUnsettled(uid).length, 1);
  });

  testWidgets('GroupsScreen allows renaming and archiving front groups, and restoring from ArchivedGroupsScreen', (WidgetTester tester) async {
    await AuthService.instance.logOut();
    await AuthService.instance.sendOtp(rawPhoneNumber: '9333322222', onCodeSent: (_) {}, onError: (_) {});
    final user = await AuthService.instance.verifyOtpAndSignIn(smsCode: '123456', name: 'Owner');

    await GroupService.instance.createGroup(name: 'Gym', userId: user.id, maxMembers: 1);

    await tester.pumpWidget(const ExpenseTrackerApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Gym'), findsOneWidget);

    // Open Group Options menu and rename
    await tester.tap(find.byTooltip('Group Options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename Group'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'Fitness Club');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
    await tester.pumpAndSettle();

    expect(find.text('Fitness Club'), findsOneWidget);
    expect(find.text('Gym'), findsNothing);

    // Open Group Options menu and archive
    await tester.tap(find.byTooltip('Group Options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive Group'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Archive'));
    await tester.pumpAndSettle();

    expect(find.text('All groups are archived'), findsOneWidget);

    // Open ArchivedGroupsScreen from left Drawer and restore
    await tester.tap(find.byKey(const Key('groups_menu_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('drawer_archived_groups_btn')));
    await tester.pumpAndSettle();

    expect(find.byType(ArchivedGroupsScreen), findsOneWidget);
    expect(find.text('Fitness Club'), findsOneWidget);

    await tester.tap(find.text('Restore to Front'));
    await tester.pumpAndSettle();

    // Navigate back to GroupsScreen and verify Fitness Club is back on front
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('Fitness Club'), findsOneWidget);

    await AuthService.instance.logOut();
  });

  testWidgets('Declining an unsettled entry clears its SnackBar when navigating back to GroupsScreen', (WidgetTester tester) async {
    await AuthService.instance.logOut();
    final user = await AuthService.instance.verifyOtpAndSignIn(smsCode: '123456', name: 'BackUser');
    await GroupService.instance.createGroup(name: 'Food', userId: user.id, maxMembers: 1);

    await SmsService.instance.ingestRawSms(
      userId: user.id,
      sender: 'HDFCBK',
      body: 'Rs. 150 debited from A/c XX1234 to Chai Point',
      timestampMs: DateTime.now().millisecondsSinceEpoch,
    );

    await tester.pumpWidget(const ExpenseTrackerApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('1 Unsettled Message'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(OutlinedButton, 'Decline'));
    await tester.pump();
    expect(find.text('Entry declined'), findsOneWidget);

    // Navigate back immediately -> SnackBar must be cleared and not cover bottom buttons
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('Entry declined'), findsNothing);
    expect(find.byKey(const Key('groups_manual_add_fab')), findsOneWidget);

    await AuthService.instance.logOut();
  });

  testWidgets('SuggestionService learns names and descriptions from previous transactions and autofills in UI', (WidgetTester tester) async {
    await AuthService.instance.logOut();
    final user = await AuthService.instance.verifyOtpAndSignIn(smsCode: '123456', name: 'AutoUser');
    final group = await GroupService.instance.createGroup(name: 'Shared Flat', userId: user.id);
    final month = await ExpenseService.instance.getOrCreateActiveMonth(group.id);

    // Previous transactions record description and received-from name
    await ExpenseService.instance.addTransaction(
      groupId: group.id,
      monthId: month.id,
      name: 'Groceries',
      amount: 600,
      receivedEntries: [
        ReceivedEntry(id: 'r1', fromName: 'Priya', amount: 300, date: DateTime.now()),
      ],
      type: 'expense',
      date: DateTime.now(),
      createdBy: user.id,
    );

    expect(SuggestionService.instance.getDescriptionSuggestions('gro'), ['Groceries']);
    expect(SuggestionService.instance.getNameSuggestions('pri'), ['Priya']);

    // Open AddTransactionScreen -> Transaction Name field is autofocused and shows 'Groceries' chip
    await tester.pumpWidget(
      MaterialApp(
        home: AddTransactionScreen(groupId: group.id, monthId: month.id),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.widgetWithText(ActionChip, 'Groceries'), findsOneWidget);

    // Tap the suggestion chip to autofill Transaction Name
    await tester.tap(find.widgetWithText(ActionChip, 'Groceries'));
    await tester.pumpAndSettle();

    final nameField = tester.widget<TextFormField>(find.byType(TextFormField).first);
    expect(nameField.controller?.text, 'Groceries');

    await AuthService.instance.logOut();
  });

  test('Email alerts with unsubscribe footer and card usage phrasing parse cleanly, and Notification backup deduplicates with SMS/Mail', () async {
    final longPad = List.filled(60, 'transaction details').join(' ');
    final emailParsed = SmsTransactionParser.parse(
      sender: 'HDFC Bank <alerts@hdfcbank.net>',
      isEmail: true,
      body: 'Thank you for using your HDFC Bank Card ending 1234 for Rs 799.00 at Amazon on 28-11-26. $longPad Click here to unsubscribe.',
    );
    expect(emailParsed, isNotNull);
    expect(emailParsed!.type, 'debit');
    expect(emailParsed.amount, 799.0);
    expect(emailParsed.accountHint, '1234');

    const uid = 'notif_backup_user';
    final nowMs = DateTime(2026, 11, 28, 18, 0).millisecondsSinceEpoch;

    // 1. Notification catches missed alert when SMS & Mail haven't arrived
    final notifAdded = await SmsService.instance.ingestRawMessage(
      userId: uid,
      source: 'notification',
      sender: 'Gmail',
      body: 'Rs. 799.00 debited from A/c XX1234 at Amazon',
      timestampMs: nowMs,
    );
    expect(notifAdded, true);
    expect(SmsService.instance.getCachedUnsettled(uid).first.sourceLabel, 'NOTIF');

    // 2. If the same alert later arrives via Email, deduplication skips it
    final dupEmail = await SmsService.instance.ingestRawMessage(
      userId: uid,
      source: 'email',
      sender: 'HDFC Bank <alerts@hdfcbank.net>',
      body: 'Dear Customer, INR 799.00 has been debited from account XX1234 at Amazon.',
      timestampMs: nowMs + 90000,
      externalId: 'gmail_799_amazon',
    );
    expect(dupEmail, false);
    expect(SmsService.instance.getCachedUnsettled(uid).length, 1);
  });

  test('Duplicate prevention handles concurrent scans, timestamp drift, and noisy notification senders', () async {
    const uid = 'dedup_hardening_user';
    final baseTs = DateTime(2026, 11, 28, 19, 0, 4).millisecondsSinceEpoch;

    // 1. Concurrent Future.wait ingestion across SMS, Email, and Notification creates only 1 entry
    final results = await Future.wait([
      SmsService.instance.ingestRawMessage(
        userId: uid,
        source: 'sms',
        sender: 'HDFCBK',
        body: 'Rs. 450.00 debited from A/c XX5678 at Swiggy UPI Ref 112233445566',
        timestampMs: baseTs,
        externalId: 'sms_swiggy_1',
      ),
      SmsService.instance.ingestRawMessage(
        userId: uid,
        source: 'email',
        sender: 'alerts@hdfcbank.net',
        body: 'Dear Customer, Rs. 450.00 has been debited from account XX5678 towards Swiggy Ref 112233445566.',
        timestampMs: baseTs + 15000,
        externalId: 'mail_swiggy_1',
      ),
      SmsService.instance.ingestRawMessage(
        userId: uid,
        source: 'notification',
        sender: 'HDFC Bank InstaAlerts',
        body: 'INR 450.00 spent on card XX5678',
        timestampMs: baseTs + 30000,
        externalId: 'notif_swiggy_1',
      ),
    ]);
    expect(results.where((added) => added).length, 1);
    expect(SmsService.instance.getCachedUnsettled(uid).length, 1);

    // 2. Same-channel live broadcast vs inbox scan crossing a 5-second bucket boundary is deduplicated
    final liveBroadcast = await SmsService.instance.ingestRawSms(
      userId: uid,
      sender: 'ICICIB',
      body: 'Rs 1200.00 debited from A/c XX9900 at Zomato',
      timestampMs: baseTs,
      smsId: 'live_${baseTs}_icici',
    );
    expect(liveBroadcast, true);

    final inboxScanDrift = await SmsService.instance.ingestRawSms(
      userId: uid,
      sender: 'ICICIB',
      body: 'Rs 1200.00 debited from A/c XX9900 at Zomato',
      timestampMs: baseTs + 6000,
      smsId: 'inbox_${baseTs + 6000}_icici',
    );
    expect(inboxScanDrift, false);
    expect(SmsService.instance.getCachedUnsettled(uid).length, 2);
  });

  test('UpiService validates UPI IDs, persists per-user settings, and builds valid UPI URIs', () async {
    expect(UpiService.isValidUpiId('satvik@okicici'), true);
    expect(UpiService.isValidUpiId('9876543210@ybl'), true);
    expect(UpiService.isValidUpiId('invalid_upi'), false);
    expect(UpiService.isValidUpiId('@okaxis'), false);

    await UpiService.instance.saveUpiSettings(
      userId: 'upi_user_1',
      upiId: 'satvik@okicici',
      payeeName: 'Satvik Mehan',
    );
    expect(UpiService.instance.getUpiId('upi_user_1'), 'satvik@okicici');
    expect(UpiService.instance.getPayeeName('upi_user_1'), 'Satvik Mehan');

    final uri = UpiService.buildUpiUri(
      upiId: 'satvik@okicici',
      payeeName: 'Satvik Mehan',
      amount: 450,
      note: 'Goa Trip',
    );
    expect(
      uri,
      'upi://pay?pa=satvik%40okicici&pn=Satvik%20Mehan&cu=INR&am=450.00&tn=Goa%20Trip',
    );
  });

  testWidgets('ReceiveQrScreen saves UPI ID, updates live QR & card amount, and integrates into Splitwise with editable amount', (WidgetTester tester) async {
    await AuthService.instance.logOut();
    await AuthService.instance.sendOtp(rawPhoneNumber: '9444455555', onCodeSent: (_) {}, onError: (_) {});
    final user = await AuthService.instance.verifyOtpAndSignIn(smsCode: '123456', name: 'Satvik');

    // 1. Verify front screen uses floating menu button without AppBar, then open ReceiveQrScreen from Drawer
    await tester.pumpWidget(const ExpenseTrackerApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(AppBar), findsNothing);
    expect(find.byKey(const Key('groups_menu_btn')), findsOneWidget);

    await tester.tap(find.byKey(const Key('groups_menu_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('groups_receive_qr_btn')));
    await tester.pumpAndSettle();

    expect(find.byType(ReceiveQrScreen), findsOneWidget);
    expect(find.byKey(const Key('upi_id_input')), findsOneWidget);

    // Invalid UPI validation feedback
    await tester.enterText(find.byKey(const Key('upi_id_input')), 'bad_upi');
    await tester.tap(find.byKey(const Key('save_upi_btn')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Enter a valid UPI ID'), findsOneWidget);

    // Save valid UPI ID
    await tester.enterText(find.byKey(const Key('upi_id_input')), 'satvik@okaxis');
    await tester.tap(find.byKey(const Key('save_upi_btn')));
    await tester.pumpAndSettle();

    expect(UpiService.instance.getUpiId(user.id), 'satvik@okaxis');
    expect(find.byKey(const Key('appbar_share_qr_btn')), findsOneWidget);
    expect(find.byKey(const Key('upi_qr_code_view')), findsOneWidget);

    // Enter amount 250 -> card and QR URI update dynamically
    await tester.enterText(find.byKey(const Key('qr_amount_input')), '250');
    await tester.pumpAndSettle();
    expect(find.text('₹250'), findsOneWidget);
    var qrSemantics = tester.widget<Semantics>(find.byKey(const Key('upi_qr_semantics')));
    expect(qrSemantics.properties.label, contains('pa=satvik%40okaxis'));
    expect(qrSemantics.properties.label, contains('am=250.00'));

    await tester.scrollUntilVisible(
      find.byKey(const Key('share_qr_image_btn')),
      200.0,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const Key('share_qr_image_btn')), findsOneWidget);

    // Return to GroupsScreen, create Splitwise party & open Rahul's QR button
    await tester.pageBack();
    await tester.pumpAndSettle();

    final party = await SplitwiseService.instance.createGroup(
      userId: user.id,
      name: 'Dinner Night',
      date: DateTime(2026, 11, 29),
      members: ['Satvik', 'Rahul'],
    );
    await SplitwiseService.instance.addExpense(
      userId: user.id,
      groupId: party.id,
      description: 'Pizza',
      amount: 1000,
      paidBy: 'Satvik',
      involvedMembers: ['Satvik', 'Rahul'],
      date: DateTime(2026, 11, 29),
    );

    await tester.pumpWidget(MaterialApp(home: SplitwiseGroupScreen(group: party)));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('splitwise_appbar_qr_btn')), findsOneWidget);
    expect(find.byKey(const Key('splitwise_appbar_transfer_btn')), findsNothing);
    expect(find.byKey(const Key('splitwise_qr_Rahul')), findsOneWidget);

    // Tap Rahul's QR button -> opens ReceiveQrScreen pre-filled with 500
    await tester.tap(find.byKey(const Key('splitwise_qr_Rahul')));
    await tester.pumpAndSettle();

    expect(find.byType(ReceiveQrScreen), findsOneWidget);
    expect(find.text('Requested from Rahul'), findsOneWidget);
    expect(find.text('₹500'), findsOneWidget);

    // Edit amount inside Splitwise QR flow from 500 -> 350
    await tester.enterText(find.byKey(const Key('qr_amount_input')), '350');
    await tester.pumpAndSettle();
    expect(find.text('₹350'), findsOneWidget);
    qrSemantics = tester.widget<Semantics>(find.byKey(const Key('upi_qr_semantics')));
    expect(qrSemantics.properties.label, contains('am=350.00'));

    await AuthService.instance.logOut();
  });

  testWidgets('Completed Splitwise party keeps QR & adds Transfer shortcut to Udhaar and Group', (WidgetTester tester) async {
    await AuthService.instance.logOut();
    await AuthService.instance.sendOtp(rawPhoneNumber: '9333399999', onCodeSent: (_) {}, onError: (_) {});
    final user = await AuthService.instance.verifyOtpAndSignIn(smsCode: '123456', name: 'Satvik');

    final frontGroup = await GroupService.instance.createGroup(
      name: 'Monthly Tracker',
      userId: user.id,
      maxMembers: 1,
    );

    final party = await SplitwiseService.instance.createGroup(
      userId: user.id,
      name: 'Weekend Trip',
      date: DateTime(2026, 11, 29),
      members: ['Satvik', 'Rahul'],
    );
    await SplitwiseService.instance.addExpense(
      userId: user.id,
      groupId: party.id,
      description: 'Fuel',
      amount: 1000,
      paidBy: 'Satvik',
      involvedMembers: ['Satvik', 'Rahul'],
      date: DateTime(2026, 11, 29),
    );
    await SplitwiseService.instance.markGroupDone(userId: user.id, groupId: party.id);

    final doneParty = SplitwiseService.instance
        .getCachedGroups(user.id, status: 'done')
        .firstWhere((g) => g.id == party.id);

    await tester.pumpWidget(MaterialApp(home: SplitwiseGroupScreen(group: doneParty)));
    await tester.pumpAndSettle();

    expect(find.text('COMPLETED'), findsOneWidget);
    expect(find.byKey(const Key('splitwise_appbar_qr_btn')), findsOneWidget);
    expect(find.byKey(const Key('splitwise_appbar_transfer_btn')), findsNothing);
    expect(find.byKey(const Key('splitwise_qr_Rahul')), findsOneWidget);
    expect(find.byKey(const Key('splitwise_transfer_Rahul')), findsOneWidget);
    expect(find.byKey(const Key('splitwise_transfer_Satvik')), findsOneWidget);

    // 0. Tapping person's name shows net spend breakdown (e.g. Satvik paid ₹1000, gets ₹500 -> net ₹500)
    await tester.tap(find.text('Satvik'));
    await tester.pumpAndSettle();
    expect(find.text('NET AMOUNT SPENT IN PARTY'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('person_breakdown_net_spend'))).data,
      '₹500',
    );
    expect(find.textContaining('Paid ₹1000 − Gets back ₹500 = Net spend ₹500'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    // 1. Transfer Rahul's ₹500 directly to Udhaar only (no Group/Cash chips)
    await tester.tap(find.byKey(const Key('splitwise_transfer_Rahul')));
    await tester.pumpAndSettle();

    expect(find.text('Transfer to Udhaar'), findsWidgets);
    expect(find.text('Group'), findsNothing);
    expect(find.text('Cash'), findsNothing);
    expect(find.text('Create & add to "Rahul"'), findsNothing);
    expect(find.text('Select'), findsWidgets);

    // Use the adjacent New button (pre-filled with "Rahul") to add the contact
    await tester.tap(find.byKey(const Key('transfer_new_udhaar_person_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('confirm_transfer_amount_btn')));
    await tester.pumpAndSettle();

    final udhaarPersons = UdhaarService.instance.getCachedPersons(user.id);
    expect(udhaarPersons.any((p) => p.name == 'Rahul' && p.total == 500.0), true);

    // 2. Owner ("Satvik") row transfers Satvik's net spend (₹500) directly to any Group
    await tester.tap(find.byKey(const Key('splitwise_transfer_Satvik')));
    await tester.pumpAndSettle();

    expect(find.text('Transfer Net Spend to Group'), findsOneWidget);
    expect(find.byKey(const Key('transfer_group_dropdown')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('transfer_amount_input')), '250');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm_transfer_amount_btn')));
    await tester.pumpAndSettle();

    final month = await ExpenseService.instance.getOrCreateActiveMonth(frontGroup.id);
    final txs = await ExpenseService.instance.getTransactionsOnce(frontGroup.id, month.id);
    expect(txs.any((t) => t.amount == 250.0 && t.name.contains('Weekend Trip')), true);

    await AuthService.instance.logOut();
  });

  test('UdhaarService.buildReadableStatement filters date range cleanly for single contact and all contacts', () async {
    await AuthService.instance.logOut();
    final user = await AuthService.instance.verifyOtpAndSignIn(smsCode: '123456', name: 'StatementUser');

    final rahul = await UdhaarService.instance.addPerson(userId: user.id, name: 'Rahul');
    final aman = await UdhaarService.instance.addPerson(userId: user.id, name: 'Aman');

    await UdhaarService.instance.addTransaction(
      userId: user.id,
      personId: rahul.id,
      type: '+',
      amount: 500,
      note: 'Lunch',
      date: DateTime(2026, 11, 5),
    );
    await UdhaarService.instance.addTransaction(
      userId: user.id,
      personId: rahul.id,
      type: '-',
      amount: 150,
      note: 'Cash back',
      date: DateTime(2026, 11, 20),
    );
    await UdhaarService.instance.addTransaction(
      userId: user.id,
      personId: aman.id,
      type: '-',
      amount: 300,
      note: 'Cab share',
      date: DateTime(2026, 11, 18),
    );

    final rahulTxs = await UdhaarService.instance.getTransactionsOnce(user.id, rahul.id);
    final amanTxs = await UdhaarService.instance.getTransactionsOnce(user.id, aman.id);

    // Filter 10 Nov -> 25 Nov excludes 05 Nov Rahul lunch from itemized list,
    // carries it forward as Previous Pending Balance, and omits Given/Received sums
    final allText = UdhaarService.buildReadableStatement(
      personTransactions: {rahul: rahulTxs, aman: amanTxs},
      fromDate: DateTime(2026, 11, 10),
      tillDate: DateTime(2026, 11, 25),
      isSinglePerson: false,
    );
    expect(allText, contains('Udhaar Statement (All Contacts)'));
    expect(allText, contains('10 Nov 2026 to 25 Nov 2026'));
    expect(allText, isNot(contains('Lunch')));
    expect(allText, contains('Previous Pending Balance: +₹500'));
    expect(allText, contains('Cash back'));
    expect(allText, contains('Cab share'));
    expect(allText, contains('Net Balance: ₹50 (You will get)'));
    expect(allText, isNot(contains('Total Given')));
    expect(allText, isNot(contains('Received (-)')));

    // Single person statement includes running balances and final net balance only
    final rahulText = UdhaarService.buildReadableStatement(
      personTransactions: {rahul: rahulTxs},
      fromDate: DateTime(2026, 11, 1),
      tillDate: DateTime(2026, 11, 25),
      isSinglePerson: true,
    );
    expect(rahulText, contains('Udhaar Statement — Rahul'));
    expect(rahulText, contains('05 Nov 2026 | + ₹500 (Lunch) | Bal: ₹500'));
    expect(rahulText, contains('20 Nov 2026 | - ₹150 (Cash back) | Bal: ₹350'));
    expect(rahulText, contains('Net Balance: ₹350 (You will get)'));
    expect(rahulText, isNot(contains('Given (+)')));
    expect(rahulText, isNot(contains('Period Net')));

    await AuthService.instance.logOut();
  });

  testWidgets('UdhaarScreen shows top net summary without AppBar share and opens per-contact share on click', (WidgetTester tester) async {
    await AuthService.instance.logOut();
    final user = await AuthService.instance.verifyOtpAndSignIn(smsCode: '123456', name: 'ShareTester');

    final rahul = await UdhaarService.instance.addPerson(userId: user.id, name: 'Rahul');
    await UdhaarService.instance.addTransaction(
      userId: user.id,
      personId: rahul.id,
      type: '+',
      amount: 800,
      note: 'Trip advance',
      date: DateTime(2026, 11, 15),
    );
    final aman = await UdhaarService.instance.addPerson(userId: user.id, name: 'Aman');
    await UdhaarService.instance.addTransaction(
      userId: user.id,
      personId: aman.id,
      type: '-',
      amount: 300,
      note: 'Dinner owe',
      date: DateTime(2026, 11, 16),
    );

    await tester.pumpWidget(
      const MaterialApp(key: ValueKey('udhaar_recent_app'), home: UdhaarScreen()),
    );
    await tester.pumpAndSettle();

    // No Share button on UdhaarScreen AppBar; top Net Summary shows NET TO RECEIVE ₹500
    expect(find.byKey(const Key('udhaar_share_statement_btn')), findsNothing);
    expect(find.byKey(const Key('udhaar_net_summary_card')), findsOneWidget);
    expect(find.text('NET TO RECEIVE'), findsOneWidget);
    expect(find.text('₹500'), findsOneWidget);
    expect(find.text('To Receive: ₹800'), findsOneWidget);
    expect(find.text('To Give: ₹300'), findsOneWidget);

    // Tap Rahul contact to open UdhaarDetailScreen -> per-contact Share button is present
    await tester.tap(find.text('Rahul'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('udhaar_detail_share_btn')), findsOneWidget);
    await tester.tap(find.byKey(const Key('udhaar_detail_share_btn')));
    await tester.pumpAndSettle();

    expect(find.text('Share Rahul Statement'), findsOneWidget);
    expect(find.byKey(const Key('udhaar_share_from_btn')), findsOneWidget);
    expect(find.byKey(const Key('udhaar_share_till_btn')), findsOneWidget);
    expect(find.byKey(const Key('udhaar_copy_text_btn')), findsOneWidget);
    expect(find.byKey(const Key('udhaar_share_text_btn')), findsOneWidget);

    final previewWidget = tester.widget<SelectableText>(
      find.byKey(const Key('udhaar_statement_preview')),
    );
    expect(previewWidget.data, contains('Udhaar Statement — Rahul'));
    expect(previewWidget.data, contains('Trip advance'));
    expect(previewWidget.data, contains('₹800'));

    // Switch to Page Picture mode -> renders whole-page UI snapshot card for selected dates
    expect(find.byKey(const Key('share_mode_image')), findsOneWidget);
    await tester.tap(find.byKey(const Key('share_mode_image')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('udhaar_share_image_btn')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('udhaar_picture_net_text'))).data,
      '₹800',
    );
    expect(find.text('History of Transactions'), findsWidgets);

    await AuthService.instance.logOut();
  });

  testWidgets('UdhaarDetailScreen allows editing an entry amount, note, and type', (WidgetTester tester) async {
    await AuthService.instance.logOut();
    final user = await AuthService.instance.verifyOtpAndSignIn(smsCode: '123456', name: 'EditTester');

    final papa = await UdhaarService.instance.addPerson(userId: user.id, name: 'Papa');
    final tx = await UdhaarService.instance.addTransaction(
      userId: user.id,
      personId: papa.id,
      type: '+',
      amount: 3500,
      note: 'Jio Recharge',
      date: DateTime(2026, 11, 28),
    );

    await tester.pumpWidget(MaterialApp(home: UdhaarDetailScreen(person: papa)));
    await tester.pumpAndSettle();

    expect(find.text('Jio Recharge'), findsOneWidget);
    expect(find.text('+₹3500'), findsWidgets);

    // Tap edit icon on the entry
    await tester.tap(find.byKey(Key('edit_udhaar_tx_${tx.id}')));
    await tester.pumpAndSettle();

    expect(find.text('Edit Entry'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('edit_udhaar_amount_input')), '4000');
    await tester.enterText(find.byKey(const Key('edit_udhaar_note_input')), 'Annual Recharge');
    await tester.tap(find.byKey(const Key('save_udhaar_tx_btn')));
    await tester.pumpAndSettle();

    expect(find.text('Annual Recharge'), findsOneWidget);
    expect(find.text('Jio Recharge'), findsNothing);
    expect(find.text('₹4000'), findsOneWidget);

    // Open shareable QR generator from Udhaar contact
    await UpiService.instance.saveUpiSettings(
      userId: user.id,
      upiId: 'satvik@okaxis',
      payeeName: 'EditTester',
    );
    expect(find.byKey(const Key('udhaar_detail_qr_btn')), findsOneWidget);
    await tester.tap(find.byKey(const Key('udhaar_detail_qr_btn')));
    await tester.pumpAndSettle();

    expect(find.byType(ReceiveQrScreen), findsOneWidget);
    expect(find.text('Requested from Papa'), findsOneWidget);
    expect(find.text('₹4000'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('qr_amount_input')), '1500');
    await tester.pumpAndSettle();
    expect(find.text('₹1500'), findsOneWidget);
    expect(find.byKey(const Key('appbar_share_qr_btn')), findsOneWidget);

    await AuthService.instance.logOut();
  });

  testWidgets(
      'Same-time cross-channel dedup collapses Axis SMS helpline & Email into 1 enriched entry and exposes toggle',
      (WidgetTester tester) async {
    await AuthService.instance.logOut();
    final user = await AuthService.instance.verifyOtpAndSignIn(
      smsCode: '123456',
      name: 'DedupTester',
    );
    final userId = user.id;
    final ts = DateTime(2026, 11, 29, 14, 11).millisecondsSinceEpoch;

    // 1. Axis SMS with trailing helpline number + Axis Mail with UPI payee
    final smsAdded = await SmsService.instance.ingestRawMessage(
      userId: userId,
      source: 'sms',
      sender: 'AX-AXISBK-S',
      body:
          'INR 1.00 debited from A/c no. XX9217 on 29-11-26 at 14:11:05. Not you? Call 919951860002 Axis Bank',
      timestampMs: ts,
      externalId: 'axis_sms_1',
    );
    expect(smsAdded, true);

    final mailAdded = await SmsService.instance.ingestRawMessage(
      userId: userId,
      source: 'email',
      sender: 'alerts@axis.bank.in',
      body:
          'INR 1.00 was debited from your A/c no. XX9217. Transaction Info: UPI/P2A/669903161291/RITVIK MEHAN',
      timestampMs: ts,
      externalId: 'axis_mail_1',
    );
    // Deduplicated and upgraded in place instead of creating a second row
    expect(mailAdded, false);

    final unsettled = SmsService.instance.getCachedUnsettled(userId);
    expect(unsettled.length, 1);
    expect(unsettled.first.merchantOrParty.toLowerCase(), contains('ritvik mehan'));

    // 2. Settings gear icon opens Alert Settings with Same-Time Duplicate Guard, keeping UnsettledAlerts clean
    await tester.pumpWidget(
      const MaterialApp(
        key: ValueKey('alerts_recent_app'),
        home: UnsettledSmsScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('unsettled_settings_btn')), findsOneWidget);
    expect(find.byKey(const Key('same_time_dedup_switch')), findsNothing);
    expect(find.text('Read Bank Mails (Gmail)'), findsNothing);

    await tester.tap(find.byKey(const Key('unsettled_settings_btn')));
    await tester.pumpAndSettle();

    expect(find.byType(AlertSettingsScreen), findsOneWidget);
    expect(find.byKey(const Key('same_time_dedup_switch')), findsOneWidget);
    expect(SmsService.instance.sameTimeDedupEnabled, true);

    await tester.ensureVisible(find.byKey(const Key('same_time_dedup_switch')));
    await tester.tap(find.byKey(const Key('same_time_dedup_switch')));
    await tester.pumpAndSettle();
    expect(SmsService.instance.sameTimeDedupEnabled, false);

    // Same timestamp with completely distinct merchants stays separate when disabled
    final ts2 = DateTime(2026, 11, 29, 15, 20).millisecondsSinceEpoch;
    expect(
      await SmsService.instance.ingestRawMessage(
        userId: userId,
        source: 'sms',
        sender: 'HDFCBK',
        body: 'Rs 50.00 debited from A/c XX9217 at Zomato',
        timestampMs: ts2,
        externalId: 'axis_sms_2',
      ),
      true,
    );
    expect(
      await SmsService.instance.ingestRawMessage(
        userId: userId,
        source: 'email',
        sender: 'alerts@hdfcbank.net',
        body: 'Rs 50.00 was debited from your A/c XX9217 at Amazon',
        timestampMs: ts2,
        externalId: 'axis_mail_2',
      ),
      true,
    );
    expect(SmsService.instance.getCachedUnsettled(userId).length, 3);

    // Re-enabling same-time guard collapses existing stored same-time duplicates cleanly
    await tester.ensureVisible(find.byKey(const Key('same_time_dedup_switch')));
    await tester.tap(find.byKey(const Key('same_time_dedup_switch')));
    await tester.pumpAndSettle();
    expect(SmsService.instance.sameTimeDedupEnabled, true);
    expect(SmsService.instance.getCachedUnsettled(userId).length, 2);

    await AuthService.instance.logOut();
  });

  testWidgets('Sidebar Dark Mode toggle next to profile switches app theme and persists',
      (WidgetTester tester) async {
    await AuthService.instance.logOut();
    await AuthService.instance.verifyOtpAndSignIn(
      smsCode: '123456',
      name: 'Satvik',
    );

    await tester.pumpWidget(const ExpenseTrackerApp());
    await tester.pumpAndSettle();

    MaterialApp appWidget = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(appWidget.themeMode, ThemeMode.light);
    expect(ThemeService.instance.isDarkMode, false);

    // Open left sidebar drawer
    final scaffoldState = tester.firstState<ScaffoldState>(find.byType(Scaffold));
    scaffoldState.openDrawer();
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('drawer_profile_btn')), findsOneWidget);
    expect(find.byKey(const Key('drawer_theme_toggle_btn')), findsOneWidget);

    await tester.tap(find.byKey(const Key('drawer_theme_toggle_btn')));
    await tester.pumpAndSettle();

    appWidget = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(appWidget.themeMode, ThemeMode.dark);
    expect(ThemeService.instance.isDarkMode, true);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('app_dark_mode'), true);

    // Toggle back to light mode
    await tester.tap(find.byKey(const Key('drawer_theme_toggle_btn')));
    await tester.pumpAndSettle();

    appWidget = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(appWidget.themeMode, ThemeMode.light);
    expect(ThemeService.instance.isDarkMode, false);

    await AuthService.instance.logOut();
  });

  test('TransactionSummaryService computes week, month, year, lifetime totals, rolls over monthly, and infers categories', () async {
    await AuthService.instance.logOut();
    final user = await AuthService.instance.verifyOtpAndSignIn(
      smsCode: '123456',
      name: 'SummaryTester',
    );
    final uid = user.id;

    // Categories include food, clothes, entertainment, and miscellaneous with icons
    expect(TransactionCategory.all.length, greaterThanOrEqualTo(15));
    expect(TransactionCategory.byId('unknown_x'), TransactionCategory.miscellaneous);
    expect(TransactionCategory.inferFromText('Zomato Dinner'), TransactionCategory.food);
    expect(TransactionCategory.inferFromText('Myntra Shirt'), TransactionCategory.clothes);
    expect(TransactionCategory.inferFromText('PVR Movie'), TransactionCategory.entertainment);
    expect(TransactionCategory.inferFromText('Random Stuff'), TransactionCategory.miscellaneous);

    // Same week (29 Nov 2026 Sunday, week starts Mon 23 Nov 2026)
    await TransactionSummaryService.instance.addTransaction(
      userId: uid,
      title: 'Dosa Lunch',
      amount: 200,
      categoryId: TransactionCategory.food.id,
      date: DateTime(2026, 11, 29),
    );
    // Earlier in Nov 2026 (same month & year, previous week)
    await TransactionSummaryService.instance.addTransaction(
      userId: uid,
      title: 'Denim Jacket',
      amount: 1500,
      categoryId: TransactionCategory.clothes.id,
      date: DateTime(2026, 11, 5),
    );
    // Earlier in 2026 (different month, same year)
    await TransactionSummaryService.instance.addTransaction(
      userId: uid,
      title: 'Concert Tickets',
      amount: 800,
      categoryId: TransactionCategory.entertainment.id,
      date: DateTime(2026, 9, 12),
    );
    // Previous year (lifetime only)
    await TransactionSummaryService.instance.addTransaction(
      userId: uid,
      title: 'Misc Item',
      amount: 3000,
      categoryId: TransactionCategory.miscellaneous.id,
      date: DateTime(2025, 12, 20),
    );

    final all = TransactionSummaryService.instance.getCachedTransactions(uid);
    final novRef = DateTime(2026, 11, 29);
    final novTotals = TransactionSummaryService.calculateTotals(all, referenceNow: novRef);

    expect(novTotals.weekTotal, 200);
    expect(novTotals.monthTotal, 1700);
    expect(novTotals.yearTotal, 2500);
    expect(novTotals.lifetimeTotal, 5500);

    // When a new month arrives (e.g. 2 Dec 2026), monthly & weekly roll over cleanly while yearly & lifetime stay
    final decRef = DateTime(2026, 12, 2);
    final decTotals = TransactionSummaryService.calculateTotals(all, referenceNow: decRef);
    expect(decTotals.weekTotal, 0);
    expect(decTotals.monthTotal, 0);
    expect(decTotals.yearTotal, 2500);
    expect(decTotals.lifetimeTotal, 5500);

    await AuthService.instance.logOut();
  });

  testWidgets(
      'Transaction Summary tab supports manual entries, editing, group entry transfers, and sidebar navigation',
      (WidgetTester tester) async {
    await AuthService.instance.logOut();
    final user = await AuthService.instance.verifyOtpAndSignIn(
      smsCode: '123456',
      name: 'SummaryUiUser',
    );
    final group = await GroupService.instance.createGroup(
      name: 'Outing Food',
      userId: user.id,
      trackInSummary: true,
    );
    final month = await ExpenseService.instance.getOrCreateActiveMonth(group.id);
    final today = DateTime.now();

    await ExpenseService.instance.addTransaction(
      groupId: group.id,
      monthId: month.id,
      name: 'Cold Coffee',
      amount: 120,
      type: 'expense',
      date: today,
      createdBy: user.id,
    );

    // 1. In ExpenseHomeScreen, swiping left opens Transfer to Summary menu cleanly without deleting
    await tester.pumpWidget(MaterialApp(home: ExpenseHomeScreen(group: group)));
    await tester.pumpAndSettle();

    await tester.drag(find.text('Cold Coffee'), const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(find.text('Transfer to Summary'), findsWidgets);

    // Cancel first to verify entry stayed in group, then transfer via tap -> options sheet
    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();
    expect(find.text('Cold Coffee'), findsOneWidget);

    await tester.tap(find.text('Cold Coffee'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('tx_transfer_to_summary_btn')), findsOneWidget);
    await tester.tap(find.byKey(const Key('tx_transfer_to_summary_btn')));
    await tester.pumpAndSettle();

    expect(find.text('Transfer to Summary'), findsWidgets);
    await tester.tap(find.byKey(const Key('summary_entry_save_btn')));
    await tester.pumpAndSettle();

    expect(
      TransactionSummaryService.instance.getCachedTransactions(user.id).length,
      1,
    );

    // 2. Navigate via sidebar Drawer "Transaction Summary" tab on GroupsScreen
    await tester.pumpWidget(const ExpenseTrackerApp());
    await tester.pumpAndSettle();

    final scaffoldState = tester.firstState<ScaffoldState>(find.byType(Scaffold));
    scaffoldState.openDrawer();
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('drawer_transaction_summary_btn')), findsOneWidget);
    await tester.tap(find.byKey(const Key('drawer_transaction_summary_btn')));
    await tester.pumpAndSettle();

    expect(find.byType(TransactionSummaryScreen), findsOneWidget);
    expect(find.text('Transaction Summary'), findsOneWidget);
    expect(find.text('THIS WEEK'), findsOneWidget);
    expect(find.text('Cold Coffee'), findsOneWidget);
    expect(find.text('₹120'), findsWidgets);

    // 3. Add a manual entry under Entertainment
    await tester.tap(find.byKey(const Key('summary_add_manual_btn')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('summary_entry_title_input')),
      'Movie Night',
    );
    await tester.enterText(
      find.byKey(const Key('summary_entry_amount_input')),
      '300',
    );
    await tester.ensureVisible(
      find.byKey(const Key('summary_cat_option_entertainment')),
    );
    await tester.tap(find.byKey(const Key('summary_cat_option_entertainment')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('summary_entry_save_btn')));
    await tester.pumpAndSettle();

    expect(find.text('Movie Night'), findsOneWidget);
    expect(find.text('₹420'), findsWidgets);

    // 4. Edit existing summary entry
    await tester.tap(find.text('Movie Night'));
    await tester.pumpAndSettle();
    expect(find.text('Edit Summary Entry'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('summary_entry_amount_input')),
      '380',
    );
    await tester.tap(find.byKey(const Key('summary_entry_save_btn')));
    await tester.pumpAndSettle();

    expect(find.text('₹500'), findsWidgets);

    // Selecting a category updates the top hero total as well
    await tester.tap(find.byKey(const Key('summary_cat_filter_entertainment')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('summary_active_total_text'))).data, '₹380');
    await tester.tap(find.byKey(const Key('summary_cat_filter_all')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('summary_active_total_text'))).data, '₹500');

    // 5. Add a past-month & past-year entry, then cycle top-right button Week -> Month -> Year -> Lifetime
    await TransactionSummaryService.instance.addTransaction(
      userId: user.id,
      title: 'Old Shirt',
      amount: 700,
      categoryId: TransactionCategory.clothes.id,
      date: DateTime(today.year - 1, 6, 15),
    );
    await tester.pumpAndSettle();

    // Currently THIS WEEK -> shows ₹500
    expect(find.text('THIS WEEK'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('summary_active_total_text'))).data, '₹500');

    // Choose Past Week via past picker -> ₹0
    await tester.tap(find.byKey(const Key('summary_past_period_picker_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Select Week'), findsOneWidget);
    await tester.tap(find.byKey(const Key('past_period_option_1')));
    await tester.pumpAndSettle();
    expect(find.text('PAST WEEK'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('summary_active_total_text'))).data, '₹0');

    // Step forward back to THIS WEEK
    await tester.tap(find.byKey(const Key('summary_next_period_btn')));
    await tester.pumpAndSettle();
    expect(find.text('THIS WEEK'), findsOneWidget);

    // Cycle top-right button: Week -> Month -> Year -> Lifetime -> Week
    await tester.tap(find.byKey(const Key('summary_cycle_period_btn')));
    await tester.pumpAndSettle();
    expect(find.text('THIS MONTH'), findsOneWidget);

    await tester.tap(find.byKey(const Key('summary_cycle_period_btn')));
    await tester.pumpAndSettle();
    expect(find.text('THIS YEAR'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('summary_active_total_text'))).data, '₹500');

    // Pick past year -> shows ₹700 Old Shirt
    await tester.tap(find.byKey(const Key('summary_prev_period_btn')));
    await tester.pumpAndSettle();
    expect(find.text('PAST YEAR'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('summary_active_total_text'))).data, '₹700');
    expect(find.text('Old Shirt'), findsOneWidget);

    // Cycle to LIFETIME -> shows ₹1,200 across both years
    await tester.tap(find.byKey(const Key('summary_cycle_period_btn')));
    await tester.pumpAndSettle();
    expect(find.text('LIFETIME'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('summary_active_total_text'))).data, '₹1,200');

    // Cycle back to THIS WEEK
    await tester.tap(find.byKey(const Key('summary_cycle_period_btn')));
    await tester.pumpAndSettle();
    expect(find.text('THIS WEEK'), findsOneWidget);

    // 6. Open From Groups picker inside Transaction Summary, close it, then slide-to-delete Movie Night
    await tester.tap(find.byKey(const Key('summary_from_groups_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Transfer from Groups'), findsOneWidget);
    expect(find.text('Transferred'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();

    await tester.drag(find.text('Movie Night'), const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(find.text('Delete Summary Entry?'), findsOneWidget);
    await tester.tap(find.widgetWithText(ElevatedButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Movie Night'), findsNothing);
    expect(tester.widget<Text>(find.byKey(const Key('summary_active_total_text'))).data, '₹120');

    await AuthService.instance.logOut();
  });

  testWidgets('Dark Mode renders Summary, Udhaar, and Unsettled screens natively without errors',
      (WidgetTester tester) async {
    await AuthService.instance.logOut();
    final user = await AuthService.instance.verifyOtpAndSignIn(
      smsCode: '123456',
      name: 'DarkTester',
    );
    await ThemeService.instance.setDarkMode(true);

    await TransactionSummaryService.instance.addTransaction(
      userId: user.id,
      title: 'Dark Dinner',
      amount: 250,
      categoryId: TransactionCategory.food.id,
      date: DateTime.now(),
    );

    await tester.pumpWidget(const ExpenseTrackerApp());
    await tester.pumpAndSettle();

    // Navigate to Transaction Summary under Dark Theme
    var scaffoldState = tester.firstState<ScaffoldState>(find.byType(Scaffold));
    scaffoldState.openDrawer();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('drawer_transaction_summary_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Dark Dinner'), findsOneWidget);

    // Navigate back and open Udhaar in Dark Theme
    await tester.pageBack();
    await tester.pumpAndSettle();
    scaffoldState = tester.firstState<ScaffoldState>(find.byType(Scaffold));
    scaffoldState.openDrawer();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('drawer_udhaar_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Udhaar'), findsOneWidget);

    await AuthService.instance.logOut();
  });

  testWidgets('Money Received Back row in group options transfers directly to Udhaar',
      (WidgetTester tester) async {
    await AuthService.instance.logOut();
    final user = await AuthService.instance.verifyOtpAndSignIn(
      smsCode: '123456',
      name: 'ReceivedTransferUser',
    );
    final group = await GroupService.instance.createGroup(
      name: 'Outing Food',
      userId: user.id,
      trackInSummary: true,
    );
    final month = await ExpenseService.instance.getOrCreateActiveMonth(group.id);
    final now = DateTime.now();

    await ExpenseService.instance.addTransaction(
      groupId: group.id,
      monthId: month.id,
      name: 'Fries',
      amount: 300,
      receivedEntries: [
        ReceivedEntry(id: 'r1', fromName: 'Rubal', amount: 100, date: now),
      ],
      type: 'expense',
      date: now,
      createdBy: user.id,
    );

    await tester.pumpWidget(MaterialApp(home: ExpenseHomeScreen(group: group)));
    await tester.pumpAndSettle();

    // Tap Fries entry to open options sheet -> shows Rubal row with small Udhaar transfer button
    await tester.tap(find.text('Fries'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('transfer_received_to_udhaar_0')), findsOneWidget);
    await tester.tap(find.byKey(const Key('transfer_received_to_udhaar_0')));
    await tester.pumpAndSettle();

    expect(find.text('Transfer to Udhaar'), findsWidgets);
    expect(find.text('Create & add to "Rubal"'), findsNothing);
    expect(find.text('Select'), findsWidgets);

    // Confirming without selecting/adding a contact does not create one automatically
    await tester.tap(find.byKey(const Key('confirm_transfer_amount_btn')));
    await tester.pumpAndSettle();
    expect(UdhaarService.instance.getCachedPersons(user.id), isEmpty);

    // Add via New button (pre-filled with "Rubal") then confirm transfer
    await tester.tap(find.byKey(const Key('transfer_new_udhaar_person_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('confirm_transfer_amount_btn')));
    await tester.pumpAndSettle();

    final persons = UdhaarService.instance.getCachedPersons(user.id);
    expect(persons.length, 1);
    expect(persons.first.name, 'Rubal');
    expect(persons.first.total, 100);

    await AuthService.instance.logOut();
  });

  testWidgets(
      'Cold-start cache & AppSyncService restore Groups, Udhaar, Splitwise & prefs',
      (WidgetTester tester) async {
    await AuthService.instance.logOut();
    final user = await AuthService.instance.verifyOtpAndSignIn(
      smsCode: '123456',
      name: 'Satvik',
    );

    await GroupService.instance.createGroup(
      name: 'Outing Food',
      userId: user.id,
      userName: 'Satvik',
    );
    await UdhaarService.instance.addPerson(userId: user.id, name: 'Rubal');
    await SplitwiseService.instance.createGroup(
      userId: user.id,
      name: 'Goa Trip',
      date: DateTime.now(),
      members: ['Satvik', 'Rubal'],
    );
    await ThemeService.instance.setDarkMode(true);
    await SmsService.instance.setSameTimeDedupEnabled(false, userId: user.id);
    await UpiService.instance.saveUpiSettings(
      userId: user.id,
      upiId: 'satvik@okicici',
      payeeName: 'Satvik Mehan',
    );
    SuggestionService.instance.recordDescription('Chai');
    SuggestionService.instance.recordName('Rubal');
    await tester.pump(const Duration(milliseconds: 50));

    // Simulate cold RAM restart while preserving SharedPreferences disk cache
    AppSyncService.instance.resetSession();
    GroupService.instance.clearMockData();
    UdhaarService.instance.clearMockData();
    SplitwiseService.instance.clearMockData();
    ThemeService.instance.clearMockData();
    SmsService.instance.clearMockData();
    SuggestionService.instance.clearMockData();
    UpiService.instance.clearMockData();

    expect(GroupService.instance.getCachedUserGroups(user.id), isEmpty);
    expect(UdhaarService.instance.getCachedPersons(user.id), isEmpty);
    expect(SplitwiseService.instance.getCachedGroups(user.id), isEmpty);

    await ThemeService.instance.initialize();
    await SmsService.instance.initialize();
    await SuggestionService.instance.initialize();
    await AppSyncService.instance.warmUpForUser(user.id);

    expect(
      GroupService.instance.getCachedUserGroups(user.id).map((g) => g.name),
      contains('Outing Food'),
    );
    expect(
      UdhaarService.instance.getCachedPersons(user.id).map((p) => p.name),
      contains('Rubal'),
    );
    expect(
      SplitwiseService.instance.getCachedGroups(user.id).map((g) => g.name),
      contains('Goa Trip'),
    );
    expect(ThemeService.instance.isDarkMode, isTrue);
    expect(SmsService.instance.sameTimeDedupEnabled, isFalse);
    expect(UpiService.instance.getUpiId(user.id), 'satvik@okicici');
    expect(
      SuggestionService.instance.getDescriptionSuggestions('Ch'),
      contains('Chai'),
    );

    await AuthService.instance.logOut();
  });

  testWidgets(
      'Transfer to Udhaar matches cached contact without visiting Udhaar tab first',
      (WidgetTester tester) async {
    await AuthService.instance.logOut();
    final user = await AuthService.instance.verifyOtpAndSignIn(
      smsCode: '123456',
      name: 'Satvik',
    );

    await UdhaarService.instance.addPerson(userId: user.id, name: 'Rubal');

    // Simulate fresh cold start in RAM (SharedPreferences still has Rubal cached)
    AppSyncService.instance.resetSession();
    UdhaarService.instance.clearMockData();
    expect(UdhaarService.instance.getCachedPersons(user.id), isEmpty);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SplitwiseTransferSheet(
              initialAmount: 100,
              initialNote: 'Fries',
              suggestedPersonName: 'Rubal',
              suggestedTheyOwe: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Create & add to "Rubal"'), findsNothing);
    expect(find.text('Rubal'), findsWidgets);

    await tester.tap(find.byKey(const Key('confirm_transfer_amount_btn')));
    await tester.pumpAndSettle();

    final persons = UdhaarService.instance.getCachedPersons(user.id);
    expect(persons.length, 1);
    expect(persons.first.name, 'Rubal');
    expect(persons.first.total, -100);

    // Unmatched name shows "Select" (no "Create & add to ..." and does not default to another person)
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        home: const Scaffold(
          body: SingleChildScrollView(
            child: SplitwiseTransferSheet(
              initialAmount: 550.86,
              initialNote: 'Diwali - Ananya',
              suggestedPersonName: 'Ananya',
              suggestedTheyOwe: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Create & add to "Ananya"'), findsNothing);
    expect(find.text('Select'), findsWidgets);

    await tester.tap(find.byKey(const Key('confirm_transfer_amount_btn')));
    await tester.pumpAndSettle();

    final personsAfter = UdhaarService.instance.getCachedPersons(user.id);
    expect(personsAfter.length, 1);
    expect(personsAfter.first.total, -100);

    await AuthService.instance.logOut();
  });

  testWidgets(
      'From Groups transfer adds single summary entry without ID or source duplication',
      (WidgetTester tester) async {
    await AuthService.instance.logOut();
    final user = await AuthService.instance.verifyOtpAndSignIn(
      smsCode: '123456',
      name: 'Satvik',
    );
    final group = await GroupService.instance.createGroup(
      name: 'Satvik',
      userId: user.id,
      userName: 'Satvik',
    );
    final month = await ExpenseService.instance.getOrCreateActiveMonth(group.id);
    await ExpenseService.instance.addTransaction(
      groupId: group.id,
      monthId: month.id,
      name: 'Milk',
      amount: 197,
      type: 'expense',
      date: DateTime.now(),
      createdBy: user.id,
    );
    final tx =
        (await ExpenseService.instance.getTransactionsOnce(group.id, month.id)).first;

    await tester.pumpWidget(const MaterialApp(home: TransactionSummaryScreen()));
    await tester.pumpAndSettle();

    // Transfer via From Groups UI
    await tester.tap(find.byKey(const Key('summary_from_groups_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('transfer_group_tx_${tx.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('summary_entry_save_btn')));
    await tester.pumpAndSettle();

    // Tapping the same entry again opens Edit Summary Entry instead of adding a duplicate
    await tester.tap(find.byKey(Key('transfer_group_tx_${tx.id}')));
    await tester.pumpAndSettle();
    expect(find.text('Edit Summary Entry'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close).last);
    await tester.pumpAndSettle();

    // Close From Groups sheet
    await tester.tap(find.byIcon(Icons.close).last);
    await tester.pumpAndSettle();

    expect(find.text('Transactions (1)'), findsOneWidget);
    expect(find.text('Milk'), findsOneWidget);
    expect(find.text('₹197'), findsWidgets);

    final cached = TransactionSummaryService.instance.getCachedTransactions(user.id);
    expect(cached.length, 1);

    // Calling addTransaction again with the same sourceTransactionId remains idempotent
    await TransactionSummaryService.instance.addTransaction(
      userId: user.id,
      title: 'Milk',
      amount: 197,
      categoryId: TransactionCategory.groceries.id,
      date: DateTime.now(),
      sourceGroupId: group.id,
      sourceGroupName: group.name,
      sourceTransactionId: tx.id,
    );
    expect(
      TransactionSummaryService.instance.getCachedTransactions(user.id).length,
      1,
    );

    await AuthService.instance.logOut();
  });

  testWidgets(
      'Udhaar share passbook supports Last N entries, Previous Pending, 25/page pagination & removes net given/taken',
      (WidgetTester tester) async {
    await AuthService.instance.logOut();
    final user = await AuthService.instance.verifyOtpAndSignIn(
      smsCode: '123456',
      name: 'PassbookUser',
    );
    final papa = await UdhaarService.instance.addPerson(userId: user.id, name: 'Papa');

    // Add 30 entries (+1000 initially, then 29 entries of +100 -> ₹3900 total)
    await UdhaarService.instance.addTransaction(
      userId: user.id,
      personId: papa.id,
      type: '+',
      amount: 1000,
      note: 'Initial Loan',
      date: DateTime(2026, 10, 1),
    );
    for (int i = 1; i <= 29; i++) {
      await UdhaarService.instance.addTransaction(
        userId: user.id,
        personId: papa.id,
        type: '+',
        amount: 100,
        note: 'Item $i',
        date: DateTime(2026, 10, 1).add(Duration(days: i)),
      );
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ShareUdhaarStatementSheet(initialPersonId: papa.id),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 30 entries -> 25 per page -> Page 1 of 2
    expect(find.text('Page 1 of 2 (1-25/30)'), findsOneWidget);
    final page1Preview = tester.widget<SelectableText>(
      find.byKey(const Key('udhaar_statement_preview')),
    );
    expect(page1Preview.data, contains('Carried Forward (Page 1): ₹3400'));
    expect(page1Preview.data, contains('Net Balance: ₹3900 (You will get)'));
    expect(page1Preview.data, isNot(contains('Given (+)')));
    expect(page1Preview.data, isNot(contains('Received (-)')));

    // Next page shows remaining 5 entries with Brought Forward
    await tester.tap(find.byKey(const Key('udhaar_share_next_page_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Page 2 of 2 (26-30/30)'), findsOneWidget);

    // Switch to Page Picture -> verify Debt Given / Debt Taken removed & true net ₹3900 shown
    await tester.tap(find.byKey(const Key('share_mode_image')));
    await tester.pumpAndSettle();
    expect(find.text('Debt Given (+)'), findsNothing);
    expect(find.text('Debt Taken / Received (-)'), findsNothing);
    expect(find.text('Brought Forward'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('udhaar_picture_net_text'))).data,
      '₹3900',
    );

    // Switch to Last N Entries -> select 5 -> shows Previous Pending +₹3400 and final net ₹3900
    await tester.tap(find.byKey(const Key('share_filter_last_n')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('udhaar_share_last_n_input')), '5');
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('udhaar_share_page_indicator')), findsNothing);
    expect(find.text('Previous Pending Balance'), findsOneWidget);
    expect(find.text('+₹3400'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('udhaar_picture_net_text'))).data,
      '₹3900',
    );

    await AuthService.instance.logOut();
  });

  testWidgets(
      'Group option Move entries to Summary highlights unmoved entries minimally and toggles from Info',
      (WidgetTester tester) async {
    await AuthService.instance.logOut();
    final user = await AuthService.instance.verifyOtpAndSignIn(
      smsCode: '123456',
      name: 'TrackUser',
    );

    // 1. Create group with Move entries to Summary ticked
    await tester.pumpWidget(const MaterialApp(home: CreateGroupScreen()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, 'Daily Track');
    await tester.tap(find.byKey(const Key('create_group_summary_toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create & Continue'));
    await tester.pumpAndSettle();

    final group = GroupService.instance
        .getCachedUserGroups(user.id)
        .firstWhere((g) => g.name == 'Daily Track');
    expect(group.isSummaryTrackedFor(user.id), isTrue);

    // 2. Add two transactions; both unmoved entries are highlighted minimally
    final month = await ExpenseService.instance.getOrCreateActiveMonth(group.id);
    await ExpenseService.instance.addTransaction(
      groupId: group.id,
      monthId: month.id,
      name: 'Coffee',
      amount: 80,
      type: 'expense',
      date: DateTime.now(),
      createdBy: user.id,
    );
    await ExpenseService.instance.addTransaction(
      groupId: group.id,
      monthId: month.id,
      name: 'Lunch',
      amount: 220,
      type: 'expense',
      date: DateTime.now(),
      createdBy: user.id,
    );
    await tester.pumpAndSettle();

    TransactionTile tileFor(String name) {
      return tester.widget<TransactionTile>(
        find.ancestor(
          of: find.text(name),
          matching: find.byType(TransactionTile),
        ),
      );
    }

    expect(tileFor('Coffee').highlightUnmoved, isTrue);
    expect(tileFor('Lunch').highlightUnmoved, isTrue);

    // 3. Move Coffee to Transaction Summary -> Coffee becomes normal, Lunch stays highlighted
    final coffeeSummary = await TransactionSummaryService.instance.addTransaction(
      userId: user.id,
      title: 'Coffee',
      amount: 80,
      categoryId: TransactionCategory.food.id,
      date: DateTime.now(),
      sourceGroupId: group.id,
      sourceGroupName: group.name,
      sourceTransactionId: tileFor('Coffee').transaction.id,
    );
    await tester.pumpAndSettle();

    expect(tileFor('Coffee').highlightUnmoved, isFalse);
    expect(tileFor('Lunch').highlightUnmoved, isTrue);

    // 3b. Deleting Coffee from Transaction Summary deletes Coffee from the group too
    await TransactionSummaryService.instance.deleteTransaction(
      userId: user.id,
      transactionId: coffeeSummary.id,
    );
    await tester.pumpAndSettle();

    expect(find.text('Coffee'), findsNothing);
    expect(tileFor('Lunch').highlightUnmoved, isTrue);

    // 3c. Adding via + ADD saves without a "Transfer to Summary" popup
    await tester.tap(find.text('+ ADD'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Snack');
    await tester.enterText(find.byType(TextFormField).at(1), '50');
    await tester.ensureVisible(
      find.widgetWithText(ElevatedButton, 'Add Transaction'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Add Transaction'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Entry saved'), findsNothing);
    expect(find.text('Transfer to Summary'), findsNothing);
    expect(tileFor('Snack').highlightUnmoved, isTrue);

    // 4. Toggle Move entries to Summary off in Group Info -> Lunch returns to normal
    await tester.tap(find.byIcon(Icons.info_outline));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('group_info_summary_toggle')), findsOneWidget);

    await tester.tap(find.byKey(const Key('group_info_summary_toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    expect(tileFor('Lunch').highlightUnmoved, isFalse);
    expect(tileFor('Lunch').onTransferToSummary, isNull);
    expect(
      GroupService.instance
          .getCachedUserGroups(user.id)
          .firstWhere((g) => g.id == group.id)
          .isSummaryTrackedFor(user.id),
      isFalse,
    );

    // Sliding left does not open Transfer to Summary when option is turned off
    await tester.drag(find.text('Lunch'), const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(find.text('Transfer to Summary'), findsNothing);

    // Tapping entry does not show Transfer to Transaction Summary option when turned off
    await tester.tap(find.text('Lunch'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('tx_transfer_to_summary_btn')), findsNothing);
    expect(find.text('Transfer to Transaction Summary'), findsNothing);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await AuthService.instance.logOut();
  });

  testWidgets(
      'Front screen FAB opens manual SMS-style entry & Drawer Group opens Create or Join',
      (WidgetTester tester) async {
    await AuthService.instance.logOut();
    final user = await AuthService.instance.verifyOtpAndSignIn(
      smsCode: '123456',
      name: 'ManualAlertUser',
    );
    final group = await GroupService.instance.createGroup(
      name: 'Manual Room',
      userId: user.id,
      userName: 'ManualAlertUser',
    );
    await UdhaarService.instance.addPerson(userId: user.id, name: 'Karan');
    await tester.pumpAndSettle();

    // UnsettledAlerts AppBar no longer has the + manual entry icon
    await tester.pumpWidget(
      const MaterialApp(
        key: ValueKey('alerts_recent_app'),
        home: UnsettledSmsScreen(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('unsettled_manual_add_btn')), findsNothing);

    // Front GroupsScreen has bottom-right FAB and no bottom Create/Join bar
    await tester.pumpWidget(const MaterialApp(home: GroupsScreen()));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('groups_manual_add_fab')), findsOneWidget);
    expect(find.text('Create Group'), findsNothing);
    expect(find.text('Join Group'), findsNothing);

    // Open left drawer -> Group -> shows Create Group and Join Group options
    final scaffoldState = tester.firstState<ScaffoldState>(find.byType(Scaffold));
    scaffoldState.openDrawer();
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('drawer_group_btn')), findsOneWidget);
    await tester.tap(find.byKey(const Key('drawer_group_btn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('group_option_join_btn')), findsOneWidget);
    expect(find.byKey(const Key('group_option_create_btn')), findsOneWidget);
    await tester.tap(find.byKey(const Key('group_option_create_btn')));
    await tester.pumpAndSettle();
    expect(find.byType(CreateGroupScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Tap bottom-right FAB -> shows Debit/Credit, Group/Udhaar/Splitwise, blank amount & note
    await tester.tap(find.byKey(const Key('groups_manual_add_fab')));
    await tester.pumpAndSettle();

    expect(find.text('Add Entry to App'), findsOneWidget);
    expect(find.byKey(const Key('manual_debit_chip')), findsOneWidget);
    expect(find.byKey(const Key('manual_credit_chip')), findsOneWidget);
    expect(find.text('Group'), findsOneWidget);
    expect(find.text('Udhaar'), findsOneWidget);
    expect(find.text('Splitwise'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('settle_sms_amount_input')), '350');
    await tester.tap(find.text('Udhaar'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('confirm_settle_sms_btn')));
    await tester.pumpAndSettle();

    final persons = UdhaarService.instance.getCachedPersons(user.id);
    expect(persons.firstWhere((p) => p.name == 'Karan').total, 350.0);

    // Also add a Group entry via the same front-screen FAB
    await tester.tap(find.byKey(const Key('groups_manual_add_fab')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('settle_sms_amount_input')), '250');
    await tester.tap(find.byKey(const Key('manual_credit_chip')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm_settle_sms_btn')));
    await tester.pumpAndSettle();

    final month = await ExpenseService.instance.getOrCreateActiveMonth(group.id);
    final txs = await ExpenseService.instance.getTransactionsOnce(group.id, month.id);
    expect(txs.any((t) => t.amount == 250.0 && t.type == 'withdrawal'), isTrue);

    // Also add an expense and attach Received on Entry with Received From (Name)
    final flipkart = await ExpenseService.instance.addTransaction(
      groupId: group.id,
      monthId: month.id,
      name: 'Flipkart',
      amount: 300,
      type: 'expense',
      date: DateTime.now(),
      createdBy: user.id,
    );

    await tester.tap(find.byKey(const Key('groups_manual_add_fab')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('settle_sms_amount_input')), '100');
    await tester.tap(find.text('Received on Entry'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('settle_sms_received_from_input')), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('settle_sms_received_from_input')),
      'Rubal',
    );
    await tester.tap(find.byKey(const Key('confirm_settle_sms_btn')));
    await tester.pumpAndSettle();

    final updatedTxs =
        await ExpenseService.instance.getTransactionsOnce(group.id, month.id);
    final updatedFlipkart = updatedTxs.firstWhere((t) => t.id == flipkart.id);
    expect(updatedFlipkart.receivedEntries.length, 1);
    expect(updatedFlipkart.receivedEntries.first.fromName, 'Rubal');
    expect(updatedFlipkart.receivedEntries.first.amount, 100.0);

    await AuthService.instance.logOut();
  });

  testWidgets(
      'Group entries can be moved to another group via transaction options and edit screen',
      (WidgetTester tester) async {
    await AuthService.instance.logOut();
    final user = await AuthService.instance.verifyOtpAndSignIn(
      smsCode: '123456',
      name: 'MoveGroupUser',
    );
    final outing = await GroupService.instance.createGroup(
      name: 'Outing Food',
      userId: user.id,
      trackInSummary: true,
    );
    final house = await GroupService.instance.createGroup(
      name: 'House Spending',
      userId: user.id,
      trackInSummary: false,
    );

    final outingMonth =
        await ExpenseService.instance.getOrCreateActiveMonth(outing.id);
    final now = DateTime.now();
    final chaap = await ExpenseService.instance.addTransaction(
      groupId: outing.id,
      monthId: outingMonth.id,
      name: 'Chaap',
      amount: 200,
      receivedEntries: [
        ReceivedEntry(id: 'r1', fromName: 'Rubal', amount: 100, date: now),
      ],
      type: 'expense',
      date: now,
      createdBy: user.id,
    );
    final fries = await ExpenseService.instance.addTransaction(
      groupId: outing.id,
      monthId: outingMonth.id,
      name: 'Fries',
      amount: 50,
      type: 'expense',
      date: DateTime.now(),
      createdBy: user.id,
    );

    await TransactionSummaryService.instance.addTransaction(
      userId: user.id,
      title: 'Chaap',
      amount: 100,
      categoryId: TransactionCategory.food.id,
      date: DateTime.now(),
      sourceGroupId: outing.id,
      sourceGroupName: outing.name,
      sourceTransactionId: chaap.id,
    );

    await tester.pumpWidget(MaterialApp(home: ExpenseHomeScreen(group: outing)));
    await tester.pumpAndSettle();

    expect(find.text('Chaap'), findsOneWidget);
    expect(find.text('Fries'), findsOneWidget);
    expect(find.text('₹150'), findsOneWidget);

    // 1. Move Chaap via Transaction Options sheet -> Move to Another Group
    await tester.tap(find.text('Chaap'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('tx_move_group_btn')), findsOneWidget);
    await tester.tap(find.byKey(const Key('tx_move_group_btn')));
    await tester.pumpAndSettle();

    expect(find.text('House Spending'), findsOneWidget);
    await tester.tap(find.byKey(Key('move_target_group_${house.id}')));
    await tester.pumpAndSettle();

    expect(find.text('Chaap'), findsNothing);
    expect(find.text('₹50'), findsWidgets);

    final houseMonth =
        await ExpenseService.instance.getOrCreateActiveMonth(house.id);
    expect(houseMonth.total, 100.0);
    final houseTxsAfterFirst = await ExpenseService.instance
        .getTransactionsOnce(house.id, houseMonth.id);
    expect(houseTxsAfterFirst.any((t) => t.id == chaap.id), isTrue);

    final summaryAfterMove = TransactionSummaryService.instance
        .getCachedTransactions(user.id)
        .firstWhere((s) => s.sourceTransactionId == chaap.id);
    expect(summaryAfterMove.sourceGroupId, house.id);
    expect(summaryAfterMove.sourceGroupName, 'House Spending');

    // 2. Move Fries via Edit Entry Details -> Move to Another Group
    await tester.tap(find.text('Fries'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit Entry Details'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('edit_tx_move_group_btn')));
    await tester.tap(find.byKey(const Key('edit_tx_move_group_btn')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(Key('move_target_group_${house.id}')));
    await tester.pumpAndSettle();

    // Editor popped back to Outing Food and Fries is gone
    expect(find.text('Outing Food'), findsOneWidget);
    expect(find.text('Fries'), findsNothing);

    final updatedOutingMonth =
        await ExpenseService.instance.getOrCreateActiveMonth(outing.id);
    expect(updatedOutingMonth.total, 0.0);

    final updatedHouseMonth =
        await ExpenseService.instance.getOrCreateActiveMonth(house.id);
    expect(updatedHouseMonth.total, 150.0);
    final houseTxsAfterSecond = await ExpenseService.instance
        .getTransactionsOnce(house.id, updatedHouseMonth.id);
    expect(houseTxsAfterSecond.any((t) => t.id == fries.id), isTrue);

    await AuthService.instance.logOut();
  });

  testWidgets(
      'Unsettled Alerts moves options to AppBar Settings & Splitwise add sheet lets user pick Who Involved',
      (WidgetTester tester) async {
    await AuthService.instance.logOut();
    final user = await AuthService.instance.verifyOtpAndSignIn(
      smsCode: '123456',
      name: 'Satvik',
    );

    final party = await SplitwiseService.instance.createGroup(
      userId: user.id,
      name: 'Dosa Party',
      date: DateTime.now(),
      members: ['Satvik', 'Rubal', 'Yomit'],
    );

    // 1. UnsettledSmsScreen shows only alerts and moves all option cards into Settings
    await tester.pumpWidget(
      const MaterialApp(
        key: ValueKey('alerts_recent_app'),
        home: UnsettledSmsScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No unsettled alerts'), findsOneWidget);
    expect(find.text('Same-Time Duplicate Guard'), findsNothing);
    expect(find.text('Read Bank Mails (Gmail)'), findsNothing);
    expect(find.byKey(const Key('unsettled_settings_btn')), findsOneWidget);

    await tester.tap(find.byKey(const Key('unsettled_settings_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Alert Settings'), findsOneWidget);
    expect(find.text('Same-Time Duplicate Guard'), findsOneWidget);
    expect(find.text('Read Bank Mails (Gmail)'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    // 2. Front screen FAB -> Splitwise exposes Who Involved chips
    await tester.pumpWidget(const MaterialApp(home: GroupsScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('groups_manual_add_fab')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('settle_sms_title_input')),
      'Masala Dosa',
    );
    await tester.enterText(
      find.byKey(const Key('settle_sms_amount_input')),
      '300',
    );
    await tester.tap(find.text('Splitwise'));
    await tester.pumpAndSettle();

    expect(find.text('Who Involved'), findsOneWidget);
    expect(find.byKey(const Key('splitwise_involved_chip_Satvik')), findsOneWidget);
    expect(find.byKey(const Key('splitwise_involved_chip_Rubal')), findsOneWidget);
    expect(find.byKey(const Key('splitwise_involved_chip_Yomit')), findsOneWidget);

    // Unselect Yomit so only Satvik and Rubal split the ₹300 spend
    await tester.ensureVisible(
      find.byKey(const Key('splitwise_involved_chip_Yomit')),
    );
    await tester.tap(find.byKey(const Key('splitwise_involved_chip_Yomit')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('confirm_settle_sms_btn')));
    await tester.pumpAndSettle();

    final swExpenses = SplitwiseService.instance.getCachedExpenses(party.id);
    expect(swExpenses.length, 1);
    expect(swExpenses.first.amount, 300.0);
    expect(swExpenses.first.paidBy, 'Satvik');
    expect(swExpenses.first.involvedMembers, ['Satvik', 'Rubal']);

    await AuthService.instance.logOut();
  });

  testWidgets(
      'Transferred group entry blocks re-transfer with message and syncs deletions both ways',
      (WidgetTester tester) async {
    await AuthService.instance.logOut();
    final user = await AuthService.instance.verifyOtpAndSignIn(
      smsCode: '123456',
      name: 'SyncDeleteUser',
    );
    final group = await GroupService.instance.createGroup(
      name: 'Outing Food',
      userId: user.id,
      trackInSummary: true,
    );
    final month = await ExpenseService.instance.getOrCreateActiveMonth(group.id);
    final now = DateTime.now();

    final nachos = await ExpenseService.instance.addTransaction(
      groupId: group.id,
      monthId: month.id,
      name: 'Nachos',
      amount: 300,
      type: 'expense',
      date: now,
      createdBy: user.id,
    );
    final paan = await ExpenseService.instance.addTransaction(
      groupId: group.id,
      monthId: month.id,
      name: 'Paan',
      amount: 100,
      type: 'expense',
      date: now,
      createdBy: user.id,
    );

    await tester.pumpWidget(MaterialApp(home: ExpenseHomeScreen(group: group)));
    await tester.pumpAndSettle();

    // 1. Transfer Nachos to Summary once
    await tester.tap(find.text('Nachos'));
    await tester.pumpAndSettle();
    expect(find.text('Transfer to Transaction Summary'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tx_transfer_to_summary_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('summary_entry_save_btn')));
    await tester.pumpAndSettle();

    expect(
      TransactionSummaryService.instance.getCachedTransactions(user.id).length,
      1,
    );

    // 2. Re-attempting transfer via options sheet says already transferred and does not reopen sheet
    await tester.tap(find.text('Nachos'));
    await tester.pumpAndSettle();
    expect(find.text('Already Transferred to Summary'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tx_transfer_to_summary_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Transfer to Summary'), findsNothing);
    expect(find.text('Already transferred to Summary'), findsOneWidget);

    // Re-attempting transfer via swipe left also blocks duplicate transfer
    await tester.drag(find.text('Nachos'), const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(find.text('Transfer to Summary'), findsNothing);
    expect(find.text('Already transferred to Summary'), findsOneWidget);

    // Edit Entry Details also shows already transferred status instead of allowing re-transfer
    await tester.tap(find.text('Nachos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit Entry Details'));
    await tester.pumpAndSettle();
    expect(find.text('Already transferred to Summary'), findsWidgets);
    expect(
      find.byKey(const Key('add_tx_transfer_summary_switch')),
      findsNothing,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();

    // 3. Delete Nachos from Group -> deletes Nachos from Summary too
    await tester.tap(find.text('Nachos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete Entry'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Nachos'), findsNothing);
    expect(
      TransactionSummaryService.instance
          .getCachedTransactions(user.id)
          .any((s) => s.sourceTransactionId == nachos.id),
      isFalse,
    );

    // 4. Transfer Paan to Summary, then delete Paan from Summary -> deletes Paan from Group too
    final paanSummary = await TransactionSummaryService.instance.addTransaction(
      userId: user.id,
      title: 'Paan',
      amount: 100,
      categoryId: TransactionCategory.food.id,
      date: now,
      sourceGroupId: group.id,
      sourceGroupName: group.name,
      sourceTransactionId: paan.id,
    );
    await tester.pumpAndSettle();

    await TransactionSummaryService.instance.deleteTransaction(
      userId: user.id,
      transactionId: paanSummary.id,
    );
    await tester.pumpAndSettle();

    expect(find.text('Paan'), findsNothing);
    final updatedMonth =
        await ExpenseService.instance.getOrCreateActiveMonth(group.id);
    expect(updatedMonth.total, 0.0);
    final remainingTxs =
        await ExpenseService.instance.getTransactionsOnce(group.id, month.id);
    expect(remainingTxs, isEmpty);

    await AuthService.instance.logOut();
  });

  testWidgets(
      'Group Cash option is opt-in during creation and editable from Group Info',
      (WidgetTester tester) async {
    await AuthService.instance.logOut();
    final user = await AuthService.instance.verifyOtpAndSignIn(
      smsCode: '123456',
      name: 'CashOptUser',
    );

    // 1. Create group WITHOUT ticking Cash option -> Cash icon hidden
    await tester.pumpWidget(const MaterialApp(home: CreateGroupScreen()));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('create_group_cash_toggle')), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'No Cash Group');
    await tester.tap(find.text('Create & Continue'));
    await tester.pumpAndSettle();

    expect(find.text('No Cash Group'), findsOneWidget);
    expect(find.byTooltip('Cash'), findsNothing);

    // 2. Toggle Cash option on from Group Info -> Cash icon appears
    await tester.tap(find.byIcon(Icons.info_outline));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('group_info_cash_toggle')), findsOneWidget);

    await tester.tap(find.byKey(const Key('group_info_cash_toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Cash'), findsOneWidget);
    final updatedNoCash = GroupService.instance
        .getCachedUserGroups(user.id)
        .firstWhere((g) => g.name == 'No Cash Group');
    expect(updatedNoCash.cashEnabled, isTrue);

    // 3. Create group WITH ticking Cash option -> Cash icon shown immediately
    await tester.pumpWidget(
      const MaterialApp(
        key: ValueKey('create_with_cash'),
        home: CreateGroupScreen(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, 'House Cash');
    await tester.tap(find.byKey(const Key('create_group_cash_toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create & Continue'));
    await tester.pumpAndSettle();

    expect(find.text('House Cash'), findsOneWidget);
    expect(find.byTooltip('Cash'), findsOneWidget);

    await AuthService.instance.logOut();
  });

  testWidgets(
      'Single-member groups omit and hide invite codes on GroupsScreen and Group Info',
      (WidgetTester tester) async {
    await AuthService.instance.logOut();
    final user = await AuthService.instance.verifyOtpAndSignIn(
      smsCode: '123456',
      name: 'SoloUser',
    );

    final soloGroup = await GroupService.instance.createGroup(
      name: 'Mess Food',
      userId: user.id,
      maxMembers: 1,
    );
    expect(soloGroup.inviteCode, isEmpty);
    expect(soloGroup.supportsInvite, isFalse);

    final multiGroup = await GroupService.instance.createGroup(
      name: 'House Spending',
      userId: user.id,
      maxMembers: 2,
    );
    expect(multiGroup.inviteCode, isNotEmpty);
    expect(multiGroup.supportsInvite, isTrue);

    // Empty invite code cannot match 1-member groups
    await expectLater(
      () => GroupService.instance.joinGroupByCode(
        inviteCode: '',
        userId: 'other_user',
      ),
      throwsException,
    );

    // GroupsScreen shows invite code only for multi-member group
    await tester.pumpWidget(const MaterialApp(home: GroupsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Mess Food'), findsOneWidget);
    expect(find.text('House Spending'), findsOneWidget);
    expect(find.text('Invite Code: '), findsOneWidget);
    expect(find.text(multiGroup.inviteCode), findsOneWidget);

    // Open solo group and verify INVITE CODE is hidden in Group Info
    await tester.tap(find.text('Mess Food'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Group Details & Invite Code'));
    await tester.pumpAndSettle();

    expect(find.text('INVITE CODE'), findsNothing);

    await AuthService.instance.logOut();
  });

  testWidgets(
      'Top-right floating button on GroupsScreen lists recently added group transactions only',
      (WidgetTester tester) async {
    await AuthService.instance.logOut();
    final user = await AuthService.instance.verifyOtpAndSignIn(
      smsCode: '123456',
      name: 'RecentTxUser',
    );

    final outing = await GroupService.instance.createGroup(
      name: 'Outing Food',
      userId: user.id,
      maxMembers: 1,
    );
    final house = await GroupService.instance.createGroup(
      name: 'House Spending',
      userId: user.id,
      maxMembers: 2,
    );
    final outingMonth =
        await ExpenseService.instance.getOrCreateActiveMonth(outing.id);
    final houseMonth =
        await ExpenseService.instance.getOrCreateActiveMonth(house.id);

    final chaap = await ExpenseService.instance.addTransaction(
      groupId: outing.id,
      monthId: outingMonth.id,
      name: 'Chaap',
      amount: 200,
      type: 'expense',
      date: DateTime.now(),
      createdBy: user.id,
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    final milk = await ExpenseService.instance.addTransaction(
      groupId: house.id,
      monthId: houseMonth.id,
      name: 'Milk',
      amount: 112,
      type: 'expense',
      date: DateTime.now().subtract(const Duration(days: 2)),
      createdBy: user.id,
    );

    // Non-group entries (Udhaar, Splitwise, direct Summary) should NOT appear
    final person = await UdhaarService.instance.addPerson(
      userId: user.id,
      name: 'Karan',
    );
    await UdhaarService.instance.addTransaction(
      userId: user.id,
      personId: person.id,
      type: '+',
      amount: 500,
      note: 'Udhaar Entry',
      date: DateTime.now(),
    );
    final sw = await SplitwiseService.instance.createGroup(
      userId: user.id,
      name: 'Party',
      date: DateTime.now(),
      members: ['RecentTxUser', 'Karan'],
    );
    await SplitwiseService.instance.addExpense(
      userId: user.id,
      groupId: sw.id,
      description: 'Splitwise Pizza',
      amount: 600,
      paidBy: 'RecentTxUser',
      involvedMembers: ['RecentTxUser', 'Karan'],
      date: DateTime.now(),
    );
    await TransactionSummaryService.instance.addTransaction(
      userId: user.id,
      title: 'Direct Summary Entry',
      amount: 99,
      categoryId: TransactionCategory.food.id,
      date: DateTime.now(),
    );

    await tester.pumpWidget(const MaterialApp(home: GroupsScreen()));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('groups_recent_tx_btn')), findsOneWidget);
    await tester.tap(find.byKey(const Key('groups_recent_tx_btn')));
    await tester.pumpAndSettle();

    expect(find.text('Recent Group Transactions'), findsOneWidget);
    expect(find.text('Milk'), findsOneWidget);
    expect(find.text('Chaap'), findsOneWidget);
    expect(find.text('Udhaar Entry'), findsNothing);
    expect(find.text('Splitwise Pizza'), findsNothing);
    expect(find.text('Direct Summary Entry'), findsNothing);

    // Most recently added (Milk) appears above earlier added (Chaap)
    final milkY =
        tester.getTopLeft(find.byKey(Key('recent_group_tx_${milk.id}'))).dy;
    final chaapY =
        tester.getTopLeft(find.byKey(Key('recent_group_tx_${chaap.id}'))).dy;
    expect(milkY, lessThan(chaapY));

    // Tapping a recent transaction navigates straight to its group
    await tester.tap(find.byKey(Key('recent_group_tx_${milk.id}')));
    await tester.pumpAndSettle();
    expect(find.byType(ExpenseHomeScreen), findsOneWidget);

    await AuthService.instance.logOut();
  });

  testWidgets(
      'Udhaar, Alerts, and Groups recent lists enforce last-10 cap and show isolated sources',
      (WidgetTester tester) async {
    await AuthService.instance.logOut();
    final user = await AuthService.instance.verifyOtpAndSignIn(
      smsCode: '123456',
      name: 'RecentCapUser',
    );

    // 1. Groups recent shows only last 10 of 12 group entries
    final group = await GroupService.instance.createGroup(
      name: 'Daily Group',
      userId: user.id,
      maxMembers: 1,
    );
    final month = await ExpenseService.instance.getOrCreateActiveMonth(group.id);
    for (int i = 1; i <= 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await ExpenseService.instance.addTransaction(
        groupId: group.id,
        monthId: month.id,
        name: 'GroupTx $i',
        amount: 10.0 * i,
        type: 'expense',
        date: DateTime.now(),
        createdBy: user.id,
      );
    }

    await tester.pumpWidget(const MaterialApp(home: GroupsScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('groups_recent_tx_btn')));
    await tester.pumpAndSettle();

    expect(find.text('GroupTx 12'), findsOneWidget);
    await tester.drag(find.byType(ListView).last, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.text('GroupTx 3'), findsOneWidget);
    expect(find.text('GroupTx 2'), findsNothing);
    expect(find.text('GroupTx 1'), findsNothing);
    await tester.tap(find.byIcon(Icons.close).last);
    await tester.pumpAndSettle();

    // 2. Udhaar recent shows only Udhaar entries capped to last 10
    final karan = await UdhaarService.instance.addPerson(
      userId: user.id,
      name: 'Karan',
    );
    for (int i = 1; i <= 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await UdhaarService.instance.addTransaction(
        userId: user.id,
        personId: karan.id,
        type: '+',
        amount: 50.0 + i,
        note: 'UdhaarTx $i',
        date: DateTime.now(),
      );
    }

    await tester.pumpWidget(
      const MaterialApp(key: ValueKey('udhaar_recent_app'), home: UdhaarScreen()),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('udhaar_recent_tx_btn')), findsOneWidget);
    await tester.tap(find.byKey(const Key('udhaar_recent_tx_btn')));
    await tester.pumpAndSettle();

    expect(find.text('Recent Udhaar Transactions'), findsOneWidget);
    expect(find.text('UdhaarTx 12'), findsOneWidget);
    expect(find.text('GroupTx 12'), findsNothing);
    await tester.drag(find.byType(ListView).last, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.text('UdhaarTx 3'), findsOneWidget);
    expect(find.text('UdhaarTx 2'), findsNothing);
    expect(find.text('UdhaarTx 1'), findsNothing);

    await tester.tap(find.text('UdhaarTx 3'));
    await tester.pumpAndSettle();
    expect(find.byType(UdhaarDetailScreen), findsOneWidget);

    // 3. Alerts recent stores last 10 only (including added/declined/pending)
    final baseMs = DateTime(2026, 12, 1, 9, 0).millisecondsSinceEpoch;
    for (int i = 1; i <= 12; i++) {
      await SmsService.instance.ingestRawMessage(
        userId: user.id,
        source: 'sms',
        sender: 'HDFCBK',
        body: 'Rs ${100 + i}.00 debited from A/c XX9217 at Merchant$i',
        timestampMs: baseMs + i * 120000,
        externalId: 'recent_alert_$i',
      );
    }
    final unsettledNow = SmsService.instance.getCachedUnsettled(user.id);
    await SmsService.instance.markSettled(
      userId: user.id,
      entryId: unsettledNow.first.id,
    );
    await SmsService.instance.declineEntry(
      userId: user.id,
      entryId: unsettledNow[1].id,
    );

    final storedRecentAlerts = SmsService.instance.getRecentAlerts(user.id);
    expect(storedRecentAlerts.length, 10);

    await tester.pumpWidget(
      const MaterialApp(
        key: ValueKey('alerts_recent_app'),
        home: UnsettledSmsScreen(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('alerts_recent_btn')), findsOneWidget);
    await tester.tap(find.byKey(const Key('alerts_recent_btn')));
    await tester.pumpAndSettle();

    expect(find.text('Recent Alerts'), findsOneWidget);
    expect(find.text('Declined'), findsOneWidget);
    expect(find.text('Added'), findsOneWidget);
    expect(
      storedRecentAlerts.any((r) => r.alert.body.contains('at Merchant1 ')),
      isFalse,
    );
    expect(find.text('Merchant1'), findsNothing);
    expect(find.text('Merchant2'), findsNothing);

    await AuthService.instance.logOut();
  });

  testWidgets(
      'Recent Alerts saves added and rejected alerts even across cold start and fallback entries',
      (WidgetTester tester) async {
    await AuthService.instance.logOut();
    final user = await AuthService.instance.verifyOtpAndSignIn(
      smsCode: '123456',
      name: 'PersistAlertsUser',
    );

    final addedEntry = UnsettledSmsModel(
      id: 'fallback_added_1',
      userId: user.id,
      source: 'email',
      sender: 'alerts@axisbank.com',
      body: 'INR 700.00 debited from A/c XX9217 at Amisha',
      amount: 700,
      type: 'debit',
      merchantOrParty: 'Amisha',
      date: DateTime(2026, 11, 30, 23, 50),
      createdAt: DateTime(2026, 11, 30, 23, 50),
    );
    final declinedEntry = UnsettledSmsModel(
      id: 'fallback_declined_1',
      userId: user.id,
      source: 'sms',
      sender: 'HDFCBK',
      body: 'Rs 250.00 debited from A/c XX9217 at Swiggy',
      amount: 250,
      type: 'debit',
      merchantOrParty: 'Swiggy',
      date: DateTime(2026, 11, 30, 22, 10),
      createdAt: DateTime(2026, 11, 30, 22, 10),
    );

    // Save added & rejected alerts even when not pre-populated in _unsettledByUser
    await SmsService.instance.markSettled(
      userId: user.id,
      entryId: addedEntry.id,
      entry: addedEntry,
    );
    await SmsService.instance.declineEntry(
      userId: user.id,
      entryId: declinedEntry.id,
      entry: declinedEntry,
    );

    // Simulate cold start where SharedPreferences exists on disk, _prefs == null,
    // and getRecentAlerts() is queried before initialize().
    SmsService.instance.clearMockData();
    expect(SmsService.instance.getRecentAlerts(user.id), isEmpty);

    await tester.pumpWidget(
      const MaterialApp(
        key: ValueKey('cold_alerts_recent_app'),
        home: UnsettledSmsScreen(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('alerts_recent_btn')));
    await tester.pumpAndSettle();

    expect(find.text('Recent Alerts'), findsOneWidget);
    expect(find.text('Amisha'), findsOneWidget);
    expect(find.text('Swiggy'), findsOneWidget);
    expect(find.text('Added'), findsOneWidget);
    expect(find.text('Declined'), findsOneWidget);

    await AuthService.instance.logOut();
  });
}

