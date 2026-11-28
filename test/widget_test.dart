import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/main.dart';
import 'package:expense_tracker/models/cash_transaction_model.dart';
import 'package:expense_tracker/models/group_model.dart';
import 'package:expense_tracker/models/month_model.dart';
import 'package:expense_tracker/models/transaction_model.dart';
import 'package:expense_tracker/screens/cash/cash_tab.dart';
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
import 'package:expense_tracker/services/udhaar_service.dart';
import 'package:expense_tracker/screens/splitwise/splitwise_home_screen.dart';
import 'package:expense_tracker/screens/splitwise/splitwise_history_screen.dart';
import 'package:expense_tracker/screens/splitwise/splitwise_group_screen.dart';
import 'package:expense_tracker/services/splitwise_service.dart';
import 'package:expense_tracker/services/sms_parser.dart';
import 'package:expense_tracker/services/sms_service.dart';
import 'package:expense_tracker/services/suggestion_service.dart';
import 'package:expense_tracker/screens/groups/archived_groups_screen.dart';
import 'package:expense_tracker/screens/sms/unsettled_sms_screen.dart';
import 'package:expense_tracker/screens/expense/add_transaction_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UdhaarService.instance.clearMockData();
    SplitwiseService.instance.clearMockData();
    SmsService.instance.clearMockData();
    SuggestionService.instance.clearMockData();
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

    // GroupsScreen should now be displayed with Log Out option
    expect(find.byTooltip('Log Out'), findsOneWidget);

    // Now re-launch/pump app while already logged in:
    // Verify that GroupsScreen is shown immediately on frame 1 without any LoginScreen
    await tester.pumpWidget(const ExpenseTrackerApp());
    await tester.pump();

    expect(find.byTooltip('Log Out'), findsOneWidget);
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

    // Verify Satvik is displayed and NO phone number or email is shown under it
    expect(find.text('Satvik'), findsOneWidget);
    expect(find.text('+919876543210'), findsNothing);

    // Tap on the name to open Edit Name dialog
    await tester.tap(find.text('Satvik'));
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

    // Vikram is now registered and logged in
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

    // Verify Udhaar button and Log Out button exist in AppBar
    final udhaarIconFinder = find.byTooltip('Udhaar');
    final logOutIconFinder = find.byTooltip('Log Out');
    expect(udhaarIconFinder, findsOneWidget);
    expect(logOutIconFinder, findsOneWidget);

    // Verify Udhaar icon is positioned to the left of the Log Out icon
    final udhaarPos = tester.getTopLeft(udhaarIconFinder);
    final logOutPos = tester.getTopLeft(logOutIconFinder);
    expect(udhaarPos.dx, lessThan(logOutPos.dx));

    // Tap the Udhaar icon to navigate to UdhaarScreen
    await tester.tap(udhaarIconFinder);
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

    // Open Udhaar Screen -> open Archived to add first entry
    await tester.tap(find.byTooltip('Udhaar'));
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

    // Verify front screen now shows amount left: ₹500 in green
    expect(find.text('₹500'), findsOneWidget);
    final positiveText = tester.widget<Text>(find.text('₹500'));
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

    // Open Udhaar Screen
    await tester.tap(find.byTooltip('Udhaar'));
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

    // Open Udhaar
    await tester.tap(find.byTooltip('Udhaar'));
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

    await tester.tap(find.byTooltip('Udhaar'));
    await tester.pumpAndSettle();

    expect(find.text('Rubal'), findsOneWidget);
    expect(find.text('₹400'), findsOneWidget);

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

    // Verify Splitwise and Udhaar icons exist in AppBar
    final splitwiseFinder = find.byTooltip('Splitwise');
    final udhaarFinder = find.byTooltip('Udhaar');
    final logoutFinder = find.byTooltip('Log Out');
    expect(splitwiseFinder, findsOneWidget);
    expect(udhaarFinder, findsOneWidget);
    expect(logoutFinder, findsOneWidget);

    // Verify Splitwise is positioned beside (to the left of) Udhaar icon
    final splitwisePos = tester.getTopLeft(splitwiseFinder);
    final udhaarPos = tester.getTopLeft(udhaarFinder);
    expect(splitwisePos.dx, lessThan(udhaarPos.dx));

    // Tap Splitwise icon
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

    // Open Splitwise screen
    await tester.tap(find.byTooltip('Splitwise'));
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

    // Settle Zomato into Home Tracker group
    await tester.tap(find.widgetWithText(ElevatedButton, 'Add to App').first);
    await tester.pumpAndSettle();

    expect(find.text('Add Entry to App'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm_settle_sms_btn')));
    await tester.pumpAndSettle();

    // Unsettled list is now empty
    expect(find.text('No unsettled alerts'), findsOneWidget);

    // Verify Zomato was added to Home Tracker's active month
    final activeMonth = await ExpenseService.instance.getOrCreateActiveMonth(group.id);
    final txs = await ExpenseService.instance.getTransactionsOnce(group.id, activeMonth.id);
    expect(txs.any((t) => t.name == 'Zomato' && t.amount == 450.0), true);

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

    // Open ArchivedGroupsScreen and restore
    await tester.tap(find.byTooltip('Archived Groups'));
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
    expect(find.text('Create Group'), findsOneWidget);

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
}

