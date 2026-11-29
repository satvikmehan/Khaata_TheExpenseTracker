import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/udhaar_model.dart';
import '../../services/auth_service.dart';
import '../../services/suggestion_service.dart';
import '../../services/udhaar_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/suggestion_field_wrapper.dart';
import 'udhaar_detail_screen.dart';

class ArchivedUdhaarScreen extends StatefulWidget {
  const ArchivedUdhaarScreen({super.key});

  @override
  State<ArchivedUdhaarScreen> createState() => _ArchivedUdhaarScreenState();
}

class _ArchivedUdhaarScreenState extends State<ArchivedUdhaarScreen> {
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
                        color: Colors.grey.shade600,
                      ),
                    ),
                    const SizedBox(height: 16.0),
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
                    InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: selectedDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );
                        if (picked != null) {
                          setModalState(() => selectedDate = picked);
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
                            final messenger = ScaffoldMessenger.of(context);
                            messenger.clearSnackBars();
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text('${person.name} moved back to active Udhaar'),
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
                      'Settled • Tap to view history',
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
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Material(
                  color: context.negativeBg,
                  borderRadius: BorderRadius.circular(6.0),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(6.0),
                    onTap: () => _showTransactionDialog(person: person, type: '-'),
                    child: Padding(
                      padding: const EdgeInsets.all(6.0),
                      child: Icon(Icons.remove, size: 18.0, color: context.negativeText),
                    ),
                  ),
                ),
                Container(
                  constraints: const BoxConstraints(minWidth: 70),
                  padding: const EdgeInsets.symmetric(horizontal: 8.0),
                  child: Text(
                    '₹0',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16.0,
                      fontWeight: FontWeight.w800,
                      color: context.textPrimary,
                    ),
                  ),
                ),
                Material(
                  color: context.positiveBg,
                  borderRadius: BorderRadius.circular(6.0),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(6.0),
                    onTap: () => _showTransactionDialog(person: person, type: '+'),
                    child: Padding(
                      padding: const EdgeInsets.all(6.0),
                      child: Icon(Icons.add, size: 18.0, color: context.positiveStrong),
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
      return const Scaffold(body: Center(child: Text('Please log in')));
    }

    return Scaffold(
      backgroundColor: context.bgPage,
      appBar: AppBar(
        title: const Text('Archived Udhaar (₹0)'),
      ),
      body: StreamBuilder<List<UdhaarPersonModel>>(
        stream: UdhaarService.instance.streamPersons(currentUser.id),
        initialData: UdhaarService.instance.getCachedPersons(currentUser.id),
        builder: (context, snapshot) {
          final allPersons = snapshot.data ?? [];
          final archived = allPersons.where((p) => p.total.abs() < 0.001).toList()
            ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

          if (archived.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.archive_outlined, size: 48, color: context.textMuted),
                    const SizedBox(height: 12.0),
                    Text(
                      'No archived Udhaar contacts',
                      style: TextStyle(
                        fontSize: 16.0,
                        fontWeight: FontWeight.w700,
                        color: context.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6.0),
                    Text(
                      'Contacts whose balance reaches ₹0 automatically appear here.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13.0, color: context.textSecondary),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16.0),
            itemCount: archived.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10.0),
            itemBuilder: (context, index) => _buildPersonCard(context, archived[index]),
          );
        },
      ),
    );
  }
}

