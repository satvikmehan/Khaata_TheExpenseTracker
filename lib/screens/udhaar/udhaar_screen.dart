import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/udhaar_model.dart';
import '../../services/auth_service.dart';
import '../../services/suggestion_service.dart';
import '../../services/udhaar_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/suggestion_field_wrapper.dart';
import 'archived_udhaar_screen.dart';
import 'recent_udhaar_transactions_sheet.dart';
import 'udhaar_detail_screen.dart';

class UdhaarScreen extends StatefulWidget {
  const UdhaarScreen({super.key});

  @override
  State<UdhaarScreen> createState() => _UdhaarScreenState();
}

class _UdhaarScreenState extends State<UdhaarScreen> {

  String _formatCurrency(double amount) {
    final absAmt = amount.abs();
    final formatted = absAmt.truncateToDouble() == absAmt
        ? absAmt.toInt().toString()
        : absAmt.toStringAsFixed(2);
    if (amount > 0) return '₹$formatted';
    if (amount < 0) return '-₹$formatted';
    return '₹0';
  }

  Color _getAmountColor(double amount) {
    if (amount > 0) return context.positiveStrong; // Green for positive
    if (amount < 0) return context.negativeText; // Red for negative
    return context.textPrimary; // Primary text for zero
  }

  Future<void> _showAddPersonDialog() async {
    final nameController = TextEditingController();

    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Person'),
        content: SuggestionFieldWrapper(
          controller: nameController,
          suggestionsProvider: SuggestionService.instance.getNameSuggestions,
          child: TextField(
            controller: nameController,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Person Name *',
              hintText: 'e.g. Rahul, Aman, Sharma ji',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final text = nameController.text.trim();
              if (text.isNotEmpty) {
                Navigator.pop(ctx, text);
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );

    if (name != null && name.isNotEmpty) {
      final currentUser = AuthService.instance.currentUser;
      if (currentUser != null) {
        final created = await UdhaarService.instance.addPerson(
          userId: currentUser.id,
          name: name,
        );
        if (mounted) {
          final messenger = ScaffoldMessenger.of(context);
          messenger.clearSnackBars();
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                '${created.name} added to Archived (₹0). Add a + or - entry to make active.',
              ),
              duration: const Duration(seconds: 2),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
  }

  Future<void> _showTransactionDialog({
    required UdhaarPersonModel person,
    required String type, // '+' or '-'
  }) async {
    final amountController = TextEditingController();
    final noteController = TextEditingController();
    DateTime selectedDate = DateTime.now();

    final isPlus = type == '+';
    final actionTitle = isPlus ? 'Debt Given (+)' : 'Debt Taken / Received (-)';
    final saveButtonLabel = isPlus ? 'Record Given Debt' : 'Record Received / Taken';

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16.0)),
      ),
      builder: (bottomSheetContext) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
            return Padding(
              padding: EdgeInsets.only(
                left: 20.0,
                right: 20.0,
                top: 20.0,
                bottom: bottomInset + 20.0,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          actionTitle,
                          style: TextStyle(
                            fontSize: 18.0,
                            fontWeight: FontWeight.w700,
                            color: isPlus
                                ? const Color(0xFF16A34A)
                                : const Color(0xFFDC2626),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8.0),
                    Text(
                      'Person: ${person.name}',
                      style: TextStyle(
                        fontSize: 13.0,
                        color: context.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 16.0),

                    // Amount input
                    TextField(
                      controller: amountController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      autofocus: true,
                      decoration: InputDecoration(
                        labelText: 'Amount (₹) *',
                        prefixText: '₹ ',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8.0),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16.0),

                    // Note input
                    SuggestionFieldWrapper(
                      controller: noteController,
                      suggestionsProvider: SuggestionService.instance.getDescriptionSuggestions,
                      child: TextField(
                        controller: noteController,
                        decoration: InputDecoration(
                          labelText: 'Note (Reason/Description)',
                          hintText: isPlus ? 'e.g. Lunch split, Cash given' : 'e.g. Paid via UPI',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8.0),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16.0),

                    // Date selector
                    InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: selectedDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );
                        if (picked != null) {
                          setModalState(() {
                            selectedDate = picked;
                          });
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 14.0),
                        decoration: BoxDecoration(
                          border: Border.all(color: context.borderStrong),
                          borderRadius: BorderRadius.circular(8.0),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.calendar_today_outlined, size: 18.0, color: context.textPrimary),
                            const SizedBox(width: 10.0),
                            Text(
                              DateFormat('dd MMM yyyy').format(selectedDate),
                              style: TextStyle(
                                fontSize: 14.0,
                                fontWeight: FontWeight.w500,
                                color: context.textPrimary,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              'Change',
                              style: TextStyle(
                                fontSize: 12.0,
                                fontWeight: FontWeight.w600,
                                color: context.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20.0),

                    // Save action button
                    SizedBox(
                      width: double.infinity,
                      height: 48.0,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isPlus
                              ? const Color(0xFF16A34A)
                              : const Color(0xFFDC2626),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8.0),
                          ),
                        ),
                        onPressed: () async {
                          final amtText = amountController.text.trim();
                          final amt = double.tryParse(amtText);
                          if (amt == null || amt <= 0) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Please enter a valid amount greater than 0')),
                            );
                            return;
                          }

                          final currentUser = AuthService.instance.currentUser;
                          if (currentUser == null) return;

                          Navigator.pop(ctx);

                          await UdhaarService.instance.addTransaction(
                            userId: currentUser.id,
                            personId: person.id,
                            type: type,
                            amount: amt,
                            note: noteController.text.trim(),
                            date: selectedDate,
                          );

                          if (mounted) {
                            final delta = type == '+' ? amt : -amt;
                            final newTotal = person.total + delta;
                            final messenger = ScaffoldMessenger.of(context);
                            messenger.clearSnackBars();
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  newTotal.abs() < 0.001
                                      ? '${person.name} settled (₹0) and moved to Archived'
                                      : (isPlus
                                          ? 'Recorded ₹$amtText given to ${person.name}'
                                          : 'Recorded ₹$amtText received/taken from ${person.name}'),
                                ),
                                duration: const Duration(seconds: 2),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        },
                        child: Text(
                          saveButtonLabel,
                          style: const TextStyle(fontSize: 15.0, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildPersonCard(BuildContext context, UdhaarPersonModel person) {
    final amountColor = _getAmountColor(person.total);
    final amountText = _formatCurrency(person.total);

    return Container(
      decoration: BoxDecoration(
        color: context.bgSurface,
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: context.borderSubtle),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 12.0),
        child: Row(
          children: [
            // Left side: Person Name (clickable to open history/details)
            Expanded(
              child: InkWell(
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => UdhaarDetailScreen(person: person),
                    ),
                  );
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      person.name,
                      style: TextStyle(
                        fontSize: 16.0,
                        fontWeight: FontWeight.w700,
                        color: context.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2.0),
                    Text(
                      'Tap to view history',
                      style: TextStyle(
                        fontSize: 11.0,
                        fontWeight: FontWeight.w500,
                        color: context.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Right side: [-] Amount [+] and drag indicator
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Minus button (-)
                Material(
                  color: context.negativeBg,
                  borderRadius: BorderRadius.circular(6.0),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(6.0),
                    onTap: () => _showTransactionDialog(person: person, type: '-'),
                    child: Padding(
                      padding: const EdgeInsets.all(6.0),
                      child: Icon(
                        Icons.remove,
                        size: 18.0,
                        color: context.negativeText,
                      ),
                    ),
                  ),
                ),

                // Amount left display between - and +
                Container(
                  constraints: const BoxConstraints(minWidth: 70),
                  padding: const EdgeInsets.symmetric(horizontal: 8.0),
                  child: Text(
                    amountText,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16.0,
                      fontWeight: FontWeight.w800,
                      color: amountColor,
                    ),
                  ),
                ),

                // Plus button (+)
                Material(
                  color: context.positiveBg,
                  borderRadius: BorderRadius.circular(6.0),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(6.0),
                    onTap: () => _showTransactionDialog(person: person, type: '+'),
                    child: Padding(
                      padding: const EdgeInsets.all(6.0),
                      child: Icon(
                        Icons.add,
                        size: 18.0,
                        color: context.positiveStrong,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = AuthService.instance.currentUser;
    if (currentUser == null) {
      return const Scaffold(
        body: Center(child: Text('Please log in')),
      );
    }

    return Scaffold(
      backgroundColor: context.bgPage,
      appBar: AppBar(
        title: const Text('Udhaar'),
        actions: [
          IconButton(
            key: const Key('udhaar_recent_tx_btn'),
            tooltip: 'Recent Udhaar Transactions',
            icon: const Icon(Icons.receipt_long_outlined, size: 22),
            onPressed: () => showRecentUdhaarTransactionsSheet(
              context: context,
              userId: currentUser.id,
            ),
          ),
          StreamBuilder<List<UdhaarPersonModel>>(
            stream: UdhaarService.instance.streamPersons(currentUser.id),
            initialData: UdhaarService.instance.getCachedPersons(currentUser.id),
            builder: (context, snap) {
              final archivedCount = (snap.data ?? [])
                  .where((p) => p.total.abs() < 0.001)
                  .length;
              return IconButton(
                tooltip: 'Archived Udhaar',
                icon: Badge(
                  isLabelVisible: archivedCount > 0,
                  label: Text('$archivedCount'),
                  backgroundColor: const Color(0xFF475569),
                  child: const Icon(Icons.archive_outlined, size: 22),
                ),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const ArchivedUdhaarScreen(),
                    ),
                  );
                },
              );
            },
          ),
          IconButton(
            tooltip: 'Add Person',
            icon: const Icon(Icons.person_add_alt_1_outlined, size: 22),
            onPressed: _showAddPersonDialog,
          ),
        ],
      ),
      body: StreamBuilder<List<UdhaarPersonModel>>(
        stream: UdhaarService.instance.streamPersons(currentUser.id),
        initialData: UdhaarService.instance.getCachedPersons(currentUser.id),
        builder: (context, snapshot) {
          final streamPersons = snapshot.data ?? [];
          final activePersons =
              streamPersons.where((p) => p.total.abs() >= 0.001).toList();
          final archivedCount = streamPersons.length - activePersons.length;

          if (activePersons.isEmpty) {
            if (archivedCount > 0) {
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
                          Icons.archive_outlined,
                          size: 32,
                          color: context.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 16.0),
                      Text(
                        'All Udhaar balances are ₹0',
                        style: TextStyle(
                          fontSize: 17.0,
                          fontWeight: FontWeight.w700,
                          color: context.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8.0),
                      Text(
                        'Settled contacts ($archivedCount) are automatically moved to Archived.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13.0,
                          color: context.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 20.0),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.archive_outlined, size: 18),
                        label: Text('View Archived ($archivedCount)'),
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const ArchivedUdhaarScreen(),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              );
            }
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
                        Icons.menu_book_outlined,
                        size: 34,
                        color: context.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 16.0),
                    Text(
                      'No Udhaar contacts yet',
                      style: TextStyle(
                        fontSize: 17.0,
                        fontWeight: FontWeight.w700,
                        color: context.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8.0),
                    Text(
                      'Keep track of debt given or received with friends, flatmates, and family.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.0,
                        color: context.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 20.0),
                    ElevatedButton.icon(
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Add Person'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      ),
                      onPressed: _showAddPersonDialog,
                    ),
                  ],
                ),
              ),
            );
          }

          final displayPersons = UdhaarService.instance.sortPersonsByOrder(activePersons);

          double totalToReceive = 0.0;
          double totalToGive = 0.0;
          for (final p in streamPersons) {
            if (p.total > 0.001) {
              totalToReceive += p.total;
            } else if (p.total < -0.001) {
              totalToGive += p.total.abs();
            }
          }
          final netAmount = totalToReceive - totalToGive;
          final isNetReceive = netAmount > 0.001;
          final isNetGive = netAmount < -0.001;
          final netColor = isNetReceive
              ? const Color(0xFF16A34A)
              : (isNetGive ? const Color(0xFFDC2626) : context.textPrimary);
          final netLabel = isNetReceive
              ? 'NET TO RECEIVE'
              : (isNetGive ? 'NET TO GIVE' : 'NET BALANCE');
          final netAmountStr = '₹${netAmount.abs().truncateToDouble() == netAmount.abs() ? netAmount.abs().toInt() : netAmount.abs().toStringAsFixed(2)}';
          final receiveStr = '₹${totalToReceive.truncateToDouble() == totalToReceive ? totalToReceive.toInt() : totalToReceive.toStringAsFixed(2)}';
          final giveStr = '₹${totalToGive.truncateToDouble() == totalToGive ? totalToGive.toInt() : totalToGive.toStringAsFixed(2)}';

          return Column(
            children: [
              Container(
                key: const Key('udhaar_net_summary_card'),
                width: double.infinity,
                color: context.bgSurface,
                padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 14.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          netLabel,
                          style: TextStyle(
                            fontSize: 11.0,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.9,
                            color: netColor,
                          ),
                        ),
                        const SizedBox(height: 2.0),
                        Text(
                          netAmountStr,
                          style: TextStyle(
                            fontSize: 26.0,
                            fontWeight: FontWeight.w800,
                            color: netColor,
                          ),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'To Receive: $receiveStr',
                          style: TextStyle(
                            fontSize: 12.0,
                            fontWeight: FontWeight.w600,
                            color: context.positiveStrong,
                          ),
                        ),
                        const SizedBox(height: 3.0),
                        Text(
                          'To Give: $giveStr',
                          style: TextStyle(
                            fontSize: 12.0,
                            fontWeight: FontWeight.w600,
                            color: context.negativeText,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.all(16.0),
                  itemCount: displayPersons.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10.0),
                  itemBuilder: (context, index) {
                    final person = displayPersons[index];
                    return _buildPersonCard(context, person);
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
