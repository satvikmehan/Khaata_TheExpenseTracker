import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/splitwise_model.dart';
import '../../services/auth_service.dart';
import '../../services/splitwise_service.dart';
import '../../services/suggestion_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/suggestion_field_wrapper.dart';
import '../upi/receive_qr_screen.dart';
import 'splitwise_transfer_sheet.dart';

class SplitwiseGroupScreen extends StatefulWidget {
  final SplitwiseGroupModel group;

  const SplitwiseGroupScreen({super.key, required this.group});

  @override
  State<SplitwiseGroupScreen> createState() => _SplitwiseGroupScreenState();
}

class _SplitwiseGroupScreenState extends State<SplitwiseGroupScreen> {
  late SplitwiseGroupModel _group;

  @override
  void initState() {
    super.initState();
    _group = widget.group;
    if (_group.members.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showAddPeopleDialog(isInitial: true);
      });
    }
  }

  String _formatAmount(double amount) {
    final absAmt = amount.abs();
    return absAmt.truncateToDouble() == absAmt
        ? absAmt.toInt().toString()
        : absAmt.toStringAsFixed(2);
  }

  void _openReceiveQr({
    double? amount,
    String? payerName,
    String? note,
    bool theyOwe = true,
    bool allowGroupTransfer = false,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ReceiveQrScreen(
          initialAmount: amount,
          initialNote: note ?? '${_group.name} Splitwise',
          payerName: payerName,
          showTransferShortcut: true,
          suggestedTheyOwe: theyOwe,
          allowGroupTransfer: allowGroupTransfer,
        ),
      ),
    );
  }

  Future<void> _openTransferSheet({
    double? amount,
    String? personName,
    bool theyOwe = true,
    bool allowGroupTransfer = false,
    String? note,
  }) async {
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14.0)),
      ),
      builder: (_) => SplitwiseTransferSheet(
        initialAmount: amount,
        initialNote: note ?? '${_group.name} Splitwise',
        suggestedPersonName: personName,
        suggestedTheyOwe: theyOwe,
        allowGroupTransfer: allowGroupTransfer,
      ),
    );

    if (result != null && result.isNotEmpty && mounted) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(result)));
    }
  }

  void _showPersonBreakdownDialog({
    required String person,
    required ({double paid, double share, double net}) summary,
    required List<SplitwiseExpenseModel> expenses,
  }) {
    final involvedExpenses = expenses.where((e) {
      final involved = e.involvedMembers.isEmpty ? _group.members : e.involvedMembers;
      return e.paidBy == person || involved.contains(person);
    }).toList();

    final isPositive = summary.net > 0.01;
    final isNegative = summary.net < -0.01;
    final formulaText = isPositive
        ? 'Paid ₹${_formatAmount(summary.paid)} − Gets back ₹${_formatAmount(summary.net)} = Net spend ₹${_formatAmount(summary.share)}'
        : (isNegative
            ? 'Paid ₹${_formatAmount(summary.paid)} + Owes ₹${_formatAmount(summary.net.abs())} = Net spend ₹${_formatAmount(summary.share)}'
            : 'Total share spent in party = ₹${_formatAmount(summary.share)}');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: context.accentPrimary,
              child: Text(
                person.isNotEmpty ? person[0].toUpperCase() : '?',
                style: TextStyle(color: context.accentOnPrimary, fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 10.0),
            Expanded(
              child: Text(
                person,
                style: TextStyle(fontSize: 18.0, fontWeight: FontWeight.w700, color: ctx.textPrimary),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(14.0),
                  decoration: BoxDecoration(
                    color: ctx.bgPage,
                    borderRadius: BorderRadius.circular(8.0),
                    border: Border.all(color: ctx.borderSubtle),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'NET AMOUNT SPENT IN PARTY',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.9,
                          color: ctx.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 4.0),
                      Text(
                        '₹${_formatAmount(summary.share)}',
                        key: const Key('person_breakdown_net_spend'),
                        style: TextStyle(
                          fontSize: 26.0,
                          fontWeight: FontWeight.w800,
                          color: ctx.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4.0),
                      Text(
                        formulaText,
                        style: TextStyle(fontSize: 11.5, color: ctx.textSecondary),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12.0),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(10.0),
                        decoration: BoxDecoration(
                          color: ctx.bgPage,
                          borderRadius: BorderRadius.circular(6.0),
                          border: Border.all(color: ctx.borderSubtle),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Paid Upfront',
                              style: TextStyle(fontSize: 11.0, color: ctx.textMuted),
                            ),
                            const SizedBox(height: 2.0),
                            Text(
                              '₹${_formatAmount(summary.paid)}',
                              style: TextStyle(
                                fontSize: 15.0,
                                fontWeight: FontWeight.w700,
                                color: ctx.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8.0),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(10.0),
                        decoration: BoxDecoration(
                          color: isPositive
                              ? ctx.positiveBg
                              : (isNegative ? ctx.negativeBg : ctx.bgPage),
                          borderRadius: BorderRadius.circular(6.0),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isPositive ? 'Gets Back' : (isNegative ? 'Owes' : 'Settled'),
                              style: TextStyle(
                                fontSize: 11.0,
                                fontWeight: FontWeight.w600,
                                color: isPositive
                                    ? ctx.positiveText
                                    : (isNegative ? ctx.negativeText : ctx.textSecondary),
                              ),
                            ),
                            const SizedBox(height: 2.0),
                            Text(
                              '₹${_formatAmount(summary.net.abs())}',
                              style: TextStyle(
                                fontSize: 15.0,
                                fontWeight: FontWeight.w700,
                                color: isPositive
                                    ? ctx.positiveText
                                    : (isNegative ? ctx.negativeText : ctx.textPrimary),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                if (involvedExpenses.isNotEmpty) ...[
                  const SizedBox(height: 14.0),
                  Text(
                    'Expense Share Details',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: ctx.textSecondary),
                  ),
                  const SizedBox(height: 6.0),
                  ...involvedExpenses.map((e) {
                    final involved = e.involvedMembers.isEmpty ? _group.members : e.involvedMembers;
                    final shareAmt = involved.contains(person) && involved.isNotEmpty
                        ? e.amount / involved.length
                        : 0.0;
                    final paidHere = e.paidBy == person ? e.amount : 0.0;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4.0),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  e.description,
                                  style: const TextStyle(fontSize: 13.0, fontWeight: FontWeight.w600),
                                ),
                                Text(
                                  paidHere > 0
                                      ? 'Paid ₹${_formatAmount(paidHere)} • Share ₹${_formatAmount(shareAmt)}'
                                      : 'Paid by ${e.paidBy} • Share ₹${_formatAmount(shareAmt)}',
                                  style: TextStyle(fontSize: 11.0, color: Colors.grey.shade600),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '₹${_formatAmount(shareAmt)}',
                            style: const TextStyle(fontSize: 13.0, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  double? _suggestedReceivableAmount(Map<String, double> balances) {
    final userName = AuthService.instance.currentUser?.name.trim().toLowerCase() ?? '';
    if (userName.isEmpty) return null;
    for (final entry in balances.entries) {
      if (entry.key.trim().toLowerCase() == userName && entry.value > 0.01) {
        return entry.value;
      }
    }
    return null;
  }

  Future<void> _showAddPeopleDialog({bool isInitial = false}) async {
    final nameController = TextEditingController();
    final List<String> enteredNames = [];

    await showDialog(
      context: context,
      barrierDismissible: !isInitial,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            return AlertDialog(
              title: Text(isInitial ? 'Add People in ${_group.name}' : 'Add More People'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Enter names of all the people present in this group/party.',
                      style: TextStyle(fontSize: 13.0, color: Colors.grey.shade600),
                    ),
                    const SizedBox(height: 14.0),
                    Row(
                      children: [
                        Expanded(
                          child: SuggestionFieldWrapper(
                            controller: nameController,
                            suggestionsProvider: SuggestionService.instance.getNameSuggestions,
                            child: TextField(
                              controller: nameController,
                              autofocus: true,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                labelText: 'Person Name',
                                hintText: 'e.g. Rahul, Priya',
                                isDense: true,
                              ),
                              onSubmitted: (val) {
                                final trimmed = val.trim();
                                if (trimmed.isNotEmpty && !enteredNames.contains(trimmed)) {
                                  setDialogState(() {
                                    enteredNames.add(trimmed);
                                    nameController.clear();
                                  });
                                }
                              },
                            ),
                          ),
                        ),
                        const SizedBox(width: 8.0),
                        ElevatedButton(
                          onPressed: () {
                            final trimmed = nameController.text.trim();
                            if (trimmed.isNotEmpty && !enteredNames.contains(trimmed)) {
                              setDialogState(() {
                                enteredNames.add(trimmed);
                                nameController.clear();
                              });
                            }
                          },
                          child: const Text('Add'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14.0),
                    if (!isInitial && _group.members.isNotEmpty) ...[
                      const Text(
                        'Current members in party (tap to remove):',
                        style: TextStyle(fontSize: 12.0, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                      ),
                      const SizedBox(height: 6.0),
                      Wrap(
                        spacing: 6.0,
                        runSpacing: 6.0,
                        children: _group.members.map((name) {
                          return Chip(
                            backgroundColor: const Color(0xFFF1F5F9),
                            label: Text(name),
                            deleteIcon: const Icon(Icons.close, size: 16),
                            onDeleted: () async {
                              Navigator.pop(ctx);
                              final expenses = SplitwiseService.instance.getCachedExpenses(_group.id);
                              await _confirmRemovePerson(name, expenses);
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14.0),
                    ],
                    if (enteredNames.isNotEmpty) ...[
                      const Text(
                        'People to add:',
                        style: TextStyle(fontSize: 12.0, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6.0),
                      Wrap(
                        spacing: 6.0,
                        runSpacing: 6.0,
                        children: enteredNames.map((name) {
                          return Chip(
                            label: Text(name),
                            deleteIcon: const Icon(Icons.close, size: 16),
                            onDeleted: () {
                              setDialogState(() {
                                enteredNames.remove(name);
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                if (!isInitial)
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cancel'),
                  ),
                ElevatedButton(
                  onPressed: () async {
                    // Include any text in controller
                    final pending = nameController.text.trim();
                    if (pending.isNotEmpty && !enteredNames.contains(pending)) {
                      enteredNames.add(pending);
                    }
                    if (enteredNames.isEmpty && isInitial) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Please add at least one person')),
                      );
                      return;
                    }
                    Navigator.pop(ctx);
                    final currentUser = AuthService.instance.currentUser;
                    if (currentUser != null && enteredNames.isNotEmpty) {
                      await SplitwiseService.instance.addMembers(
                        userId: currentUser.id,
                        groupId: _group.id,
                        newMembers: enteredNames,
                      );
                    }
                  },
                  child: const Text('Done'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _showExpenseModal({SplitwiseExpenseModel? expense}) async {
    final isEdit = expense != null;
    final amountController = TextEditingController(
      text: isEdit ? _formatAmount(expense.amount) : '',
    );
    final descController = TextEditingController(
      text: isEdit ? expense.description : '',
    );
    DateTime selectedDate = isEdit ? expense.date : DateTime.now();

    final members = _group.members;
    if (members.isEmpty) {
      await _showAddPeopleDialog(isInitial: true);
      return;
    }

    String selectedPayer = (isEdit && members.contains(expense.paidBy))
        ? expense.paidBy
        : members.first;
    final Set<String> selectedInvolved = isEdit
        ? Set.from(expense.involvedMembers.where((m) => members.contains(m)))
        : Set.from(members);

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
            final amountVal = double.tryParse(amountController.text.trim()) ?? 0.0;
            final count = selectedInvolved.isEmpty ? 1 : selectedInvolved.length;
            final perPersonShare = amountVal > 0 ? (amountVal / count) : 0.0;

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
                          isEdit ? 'Edit Expense' : 'Add Expense',
                          style: TextStyle(
                            fontSize: 18.0,
                            fontWeight: FontWeight.w700,
                            color: ctx.textPrimary,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14.0),

                    // Amount Field
                    TextField(
                      controller: amountController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      autofocus: true,
                      decoration: InputDecoration(
                        labelText: 'Amount (₹) *',
                        prefixText: '₹ ',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8.0)),
                      ),
                      onChanged: (_) {
                        setModalState(() {});
                      },
                    ),
                    const SizedBox(height: 14.0),

                    // Description Field
                    SuggestionFieldWrapper(
                      controller: descController,
                      suggestionsProvider: SuggestionService.instance.getDescriptionSuggestions,
                      child: TextField(
                        controller: descController,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          labelText: 'Description *',
                          hintText: 'e.g. Dinner, Drinks, Cab, Hotel',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8.0)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16.0),

                    // Paid By Selector
                    Text(
                      'Paid by:',
                      style: TextStyle(fontSize: 13.0, fontWeight: FontWeight.w700, color: ctx.textPrimary),
                    ),
                    const SizedBox(height: 8.0),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12.0),
                      decoration: BoxDecoration(
                        border: Border.all(color: ctx.borderStrong),
                        borderRadius: BorderRadius.circular(8.0),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: selectedPayer,
                          dropdownColor: ctx.bgSurface,
                          isExpanded: true,
                          items: members.map((m) {
                            return DropdownMenuItem<String>(
                              value: m,
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 12,
                                    backgroundColor: ctx.bgSubtle,
                                    child: Text(
                                      m.isNotEmpty ? m[0].toUpperCase() : '?',
                                      style: TextStyle(fontSize: 11, color: ctx.textPrimary),
                                    ),
                                  ),
                                  const SizedBox(width: 8.0),
                                  Text(m, style: TextStyle(fontWeight: FontWeight.w600, color: ctx.textPrimary)),
                                ],
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setModalState(() {
                                selectedPayer = val;
                              });
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 18.0),

                    // Who all involved (Split Among)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Who all involved:',
                          style: TextStyle(fontSize: 13.0, fontWeight: FontWeight.w700, color: ctx.textPrimary),
                        ),
                        TextButton(
                          onPressed: () {
                            setModalState(() {
                              if (selectedInvolved.length == members.length) {
                                selectedInvolved.clear();
                              } else {
                                selectedInvolved.addAll(members);
                              }
                            });
                          },
                          child: Text(
                            selectedInvolved.length == members.length ? 'Unselect All' : 'Select All',
                            style: const TextStyle(fontSize: 12.0),
                          ),
                        ),
                      ],
                    ),
                    Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: ctx.borderSubtle),
                        borderRadius: BorderRadius.circular(8.0),
                      ),
                      child: Column(
                        children: members.map((member) {
                          final isChecked = selectedInvolved.contains(member);
                          return CheckboxListTile(
                            dense: true,
                            title: Text(member, style: TextStyle(fontSize: 14.0, color: ctx.textPrimary)),
                            value: isChecked,
                            activeColor: ctx.accentPrimary,
                            checkColor: ctx.accentOnPrimary,
                            onChanged: (bool? val) {
                              setModalState(() {
                                if (val == true) {
                                  selectedInvolved.add(member);
                                } else {
                                  selectedInvolved.remove(member);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 12.0),

                    // Split preview banner
                    if (amountVal > 0 && selectedInvolved.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.all(10.0),
                        decoration: BoxDecoration(
                          color: ctx.isDarkMode ? const Color(0xFF1E3A5F) : Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(8.0),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.info_outline, size: 18, color: ctx.isDarkMode ? const Color(0xFF7DD3FC) : Colors.blue.shade700),
                            const SizedBox(width: 8.0),
                            Expanded(
                              child: Text(
                                '₹${_formatAmount(amountVal)} split equally among ${selectedInvolved.length} people = ₹${_formatAmount(perPersonShare)} / person',
                                style: TextStyle(
                                  fontSize: 12.0,
                                  fontWeight: FontWeight.w600,
                                  color: ctx.isDarkMode ? const Color(0xFFE0F2FE) : Colors.blue.shade900,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 14.0),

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
                        padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 12.0),
                        decoration: BoxDecoration(
                          border: Border.all(color: ctx.borderStrong),
                          borderRadius: BorderRadius.circular(8.0),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.calendar_today_outlined, size: 16.0, color: ctx.textPrimary),
                            const SizedBox(width: 10.0),
                            Text(
                              DateFormat('dd MMM yyyy').format(selectedDate),
                              style: TextStyle(fontSize: 14.0, fontWeight: FontWeight.w500, color: ctx.textPrimary),
                            ),
                            const Spacer(),
                            Text(
                              'Change',
                              style: TextStyle(
                                fontSize: 12.0,
                                fontWeight: FontWeight.w600,
                                color: ctx.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20.0),

                    // Save Button
                    SizedBox(
                      width: double.infinity,
                      height: 48.0,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0F172A),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8.0)),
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

                          final desc = descController.text.trim();
                          if (desc.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Please enter an expense description')),
                            );
                            return;
                          }

                          if (selectedInvolved.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Please select at least one person involved')),
                            );
                            return;
                          }

                          final currentUser = AuthService.instance.currentUser;
                          if (currentUser == null) return;

                          Navigator.pop(ctx);

                          if (isEdit) {
                            await SplitwiseService.instance.updateExpense(
                              userId: currentUser.id,
                              groupId: _group.id,
                              expenseId: expense.id,
                              description: desc,
                              amount: amt,
                              paidBy: selectedPayer,
                              involvedMembers: selectedInvolved.toList(),
                              date: selectedDate,
                            );

                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Updated expense "$desc" of ₹$amtText')),
                              );
                            }
                          } else {
                            await SplitwiseService.instance.addExpense(
                              userId: currentUser.id,
                              groupId: _group.id,
                              description: desc,
                              amount: amt,
                              paidBy: selectedPayer,
                              involvedMembers: selectedInvolved.toList(),
                              date: selectedDate,
                            );

                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Added expense "$desc" of ₹$amtText')),
                              );
                            }
                          }
                        },
                        child: Text(isEdit ? 'Update Expense' : 'Save Expense', style: const TextStyle(fontSize: 15.0, fontWeight: FontWeight.w600)),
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

  Future<void> _confirmRemovePerson(String person, List<SplitwiseExpenseModel> expenses) async {
    final paidExpenses = expenses.where((e) => e.paidBy == person).toList();
    if (paidExpenses.isNotEmpty) {
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Cannot Remove $person'),
          content: Text(
            '"$person" is recorded as the payer for ${paidExpenses.length} expense(s) '
            '(e.g. "${paidExpenses.first.description}"). Please edit or delete those expenses first.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    final soloExpenses = expenses.where((e) => e.involvedMembers.length == 1 && e.involvedMembers.contains(person)).toList();
    if (soloExpenses.isNotEmpty) {
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Cannot Remove $person'),
          content: Text(
            '"$person" is the only person involved in "${soloExpenses.first.description}". '
            'Please edit or delete that expense first.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove $person?'),
        content: Text(
          'Are you sure you want to remove "$person" from this party? '
          'They will be excluded from settlements and existing shared expenses.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final currentUser = AuthService.instance.currentUser;
      if (currentUser != null) {
        await SplitwiseService.instance.removeMember(
          userId: currentUser.id,
          groupId: _group.id,
          memberName: person,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Removed "$person" from this party.')),
          );
        }
      }
    }
  }

  Future<void> _confirmMarkPartyDone() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Party Done?'),
        content: const Text('This will mark this party as complete and store it in your History. You can still view settlements anytime.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF16A34A), foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Mark Done'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final currentUser = AuthService.instance.currentUser;
      if (currentUser != null) {
        await SplitwiseService.instance.markGroupDone(userId: currentUser.id, groupId: _group.id);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Party marked as done and stored in History!')),
        );
      }
    }
  }

  Future<void> _confirmReopenParty() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reopen Party?'),
        content: const Text('Move this party back to Active groups so you can add more expenses?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Reopen')),
        ],
      ),
    );

    if (confirmed == true) {
      final currentUser = AuthService.instance.currentUser;
      if (currentUser != null) {
        await SplitwiseService.instance.reopenGroup(userId: currentUser.id, groupId: _group.id);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Party reopened and moved to Active groups.')),
        );
      }
    }
  }

  Future<void> _confirmDeleteExpense(SplitwiseExpenseModel expense) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Expense?'),
        content: Text('Delete "${expense.description}" of ₹${_formatAmount(expense.amount)}?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final currentUser = AuthService.instance.currentUser;
      if (currentUser != null) {
        await SplitwiseService.instance.deleteExpense(
          userId: currentUser.id,
          groupId: _group.id,
          expenseId: expense.id,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = AuthService.instance.currentUser;
    if (currentUser == null) {
      return const Scaffold(body: Center(child: Text('Not logged in')));
    }

    return StreamBuilder<List<SplitwiseGroupModel>>(
      stream: SplitwiseService.instance.streamGroups(currentUser.id),
      initialData: SplitwiseService.instance.getCachedGroups(currentUser.id),
      builder: (context, groupSnapshot) {
        final groups = groupSnapshot.data ?? [];
        final updatedGroup = groups.firstWhere(
          (g) => g.id == _group.id,
          orElse: () => _group,
        );
        _group = updatedGroup;

        return Scaffold(
          backgroundColor: context.bgPage,
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_group.name, style: const TextStyle(fontSize: 17.0, fontWeight: FontWeight.w700)),
                Text(
                  DateFormat('dd MMM yyyy').format(_group.date),
                  style: TextStyle(fontSize: 11.0, color: Colors.grey.shade600),
                ),
              ],
            ),
            actions: [
              IconButton(
                key: const Key('splitwise_appbar_qr_btn'),
                tooltip: 'Share Receive QR',
                icon: const Icon(Icons.qr_code_2_rounded, size: 21),
                onPressed: () {
                  final expenses = SplitwiseService.instance.getCachedExpenses(_group.id);
                  final balances = SplitwiseService.instance.calculateNetBalances(
                    members: _group.members,
                    expenses: expenses,
                  );
                  _openReceiveQr(amount: _suggestedReceivableAmount(balances));
                },
              ),
              if (!_group.isDone)
                IconButton(
                  tooltip: 'Add People',
                  icon: const Icon(Icons.person_add_alt_1_outlined, size: 20),
                  onPressed: () => _showAddPeopleDialog(isInitial: false),
                ),
              if (!_group.isDone)
                TextButton.icon(
                  icon: const Icon(Icons.check_circle_outline, size: 18, color: Color(0xFF16A34A)),
                  label: const Text('Done', style: TextStyle(color: Color(0xFF16A34A), fontWeight: FontWeight.w700)),
                  onPressed: _confirmMarkPartyDone,
                )
              else
                IconButton(
                  tooltip: 'Reopen Party',
                  icon: const Icon(Icons.restore_outlined, size: 20),
                  onPressed: _confirmReopenParty,
                ),
            ],
          ),
          body: StreamBuilder<List<SplitwiseExpenseModel>>(
            stream: SplitwiseService.instance.streamExpenses(currentUser.id, _group.id),
            initialData: SplitwiseService.instance.getCachedExpenses(_group.id),
            builder: (context, expenseSnapshot) {
              final expenses = expenseSnapshot.data ?? [];

              // Calculate paid, share (net spend), and settlement balances for each person
              final memberSummaries = SplitwiseService.instance.calculateMemberSummaries(
                members: _group.members,
                expenses: expenses,
              );

              final totalSpent = expenses.fold(0.0, (sum, e) => sum + e.amount);

              if (expenses.isNotEmpty && (_group.totalExpense - totalSpent).abs() > 0.001) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  SplitwiseService.instance.syncGroupTotal(
                    userId: currentUser.id,
                    groupId: _group.id,
                    total: totalSpent,
                  );
                });
              }

              return ListView(
                padding: const EdgeInsets.only(bottom: 90.0),
                children: [
                  // Top Summary Banner
                  Container(
                    width: double.infinity,
                    color: context.bgSurface,
                    padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'TOTAL PARTY EXPENSE',
                                  style: TextStyle(
                                    fontSize: 11.0,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.0,
                                    color: context.textMuted,
                                  ),
                                ),
                                const SizedBox(height: 4.0),
                                Text(
                                  '₹${_formatAmount(totalSpent)}',
                                  style: TextStyle(
                                    fontSize: 28.0,
                                    fontWeight: FontWeight.w800,
                                    color: context.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 4.0),
                              decoration: BoxDecoration(
                                color: _group.isDone ? context.bgSubtle : const Color(0xFFDCFCE7),
                                borderRadius: BorderRadius.circular(6.0),
                              ),
                              child: Text(
                                _group.isDone ? 'COMPLETED' : 'ACTIVE PARTY',
                                style: TextStyle(
                                  fontSize: 11.0,
                                  fontWeight: FontWeight.w700,
                                  color: _group.isDone ? context.textSecondary : const Color(0xFF16A34A),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12.0),
                        Text(
                          '${_group.members.length} People Present: ${_group.members.join(", ")}',
                          style: TextStyle(fontSize: 12.0, color: context.textMuted),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12.0),

                  // Net Settlements Card
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Net Settlements',
                          style: TextStyle(fontSize: 15.0, fontWeight: FontWeight.w700, color: context.textPrimary),
                        ),
                        Text(
                          'Green = Receive | Red = Give',
                          style: TextStyle(fontSize: 11.0, color: context.textMuted),
                        ),
                      ],
                    ),
                  ),

                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 16.0),
                    decoration: BoxDecoration(
                      color: context.bgSurface,
                      borderRadius: BorderRadius.circular(8.0),
                      border: Border.all(color: context.borderSubtle),
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _group.members.length,
                      separatorBuilder: (_, _) => Divider(height: 1, color: context.borderSubtle),
                      itemBuilder: (context, idx) {
                        final person = _group.members[idx];
                        final summary = memberSummaries[person] ?? (paid: 0.0, share: 0.0, net: 0.0);
                        final net = summary.net;
                        final isPositive = net > 0.01;
                        final isNegative = net < -0.01;
                        final ownerName = currentUser.name.trim().toLowerCase();
                        final isOwner = ownerName.isNotEmpty && person.trim().toLowerCase() == ownerName;

                        Color textColor;
                        String statusText;
                        if (isPositive) {
                          textColor = context.positiveStrong; // Green to receive
                          statusText = 'Gets back ₹${_formatAmount(net)}';
                        } else if (isNegative) {
                          textColor = context.negativeText; // Red to give
                          statusText = 'Owes ₹${_formatAmount(net.abs())}';
                        } else {
                          textColor = context.textPrimary; // Neutral/settled
                          statusText = 'Settled (₹0)';
                        }

                        final canTransferRow = isOwner
                            ? (summary.share > 0.01 || net.abs() > 0.01)
                            : (isNegative || isPositive);
                        final transferAmount = isOwner
                            ? (summary.share > 0.01 ? summary.share : net.abs())
                            : net.abs();

                        return InkWell(
                          onTap: () => _showPersonBreakdownDialog(
                            person: person,
                            summary: summary,
                            expenses: expenses,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 12.0),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 16,
                                  backgroundColor: isPositive
                                      ? context.positiveBg
                                      : (isNegative ? context.negativeBg : context.bgSubtle),
                                  child: Text(
                                    person.isNotEmpty ? person[0].toUpperCase() : '?',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: textColor,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10.0),
                                Expanded(
                                  child: Text(
                                    person,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w600,
                                      color: context.textPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6.0),
                                Text(
                                  statusText,
                                  style: TextStyle(
                                    fontSize: 13.0,
                                    fontWeight: FontWeight.w700,
                                    color: textColor,
                                  ),
                                ),
                                if (isNegative || isPositive) ...[
                                  const SizedBox(width: 6.0),
                                  IconButton(
                                    key: Key('splitwise_qr_$person'),
                                    icon: Icon(
                                      Icons.qr_code_2_rounded,
                                      size: 18,
                                      color: context.textPrimary,
                                    ),
                                    tooltip: 'Share Receive QR for $person',
                                    style: IconButton.styleFrom(
                                      padding: const EdgeInsets.all(4.0),
                                      minimumSize: const Size(28, 28),
                                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    onPressed: () => _openReceiveQr(
                                      amount: net.abs(),
                                      payerName: isNegative ? person : null,
                                      note: isNegative
                                          ? '${_group.name} - $person'
                                          : '${_group.name} Splitwise',
                                      theyOwe: isNegative,
                                      allowGroupTransfer: isOwner,
                                    ),
                                  ),
                                ],
                                if (canTransferRow) ...[
                                  const SizedBox(width: 2.0),
                                  IconButton(
                                    key: Key('splitwise_transfer_$person'),
                                    icon: Icon(
                                      Icons.drive_file_move_outlined,
                                      size: 18,
                                      color: context.textPrimary,
                                    ),
                                    tooltip: isOwner
                                        ? 'Transfer net spend to Group'
                                        : 'Transfer $person amount to Udhaar',
                                    style: IconButton.styleFrom(
                                      padding: const EdgeInsets.all(4.0),
                                      minimumSize: const Size(28, 28),
                                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    onPressed: () => _openTransferSheet(
                                      amount: transferAmount,
                                      personName: person,
                                      theyOwe: isNegative,
                                      allowGroupTransfer: isOwner,
                                      note: isOwner
                                          ? _group.name
                                          : '${_group.name} - $person',
                                    ),
                                  ),
                                ],
                                if (!_group.isDone) ...[
                                  const SizedBox(width: 2.0),
                                  IconButton(
                                    icon: const Icon(Icons.close, size: 16, color: Color(0xFF94A3B8)),
                                    tooltip: 'Remove $person',
                                    style: IconButton.styleFrom(
                                      padding: const EdgeInsets.all(4.0),
                                      minimumSize: const Size(26, 26),
                                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    onPressed: () => _confirmRemovePerson(person, expenses),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),

                  const SizedBox(height: 18.0),

                  // Recent Expenses Header
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Expenses Breakdown',
                          style: TextStyle(fontSize: 15.0, fontWeight: FontWeight.w700, color: context.textPrimary),
                        ),
                        Text(
                          '${expenses.length} entries',
                          style: TextStyle(fontSize: 12.0, color: context.textMuted),
                        ),
                      ],
                    ),
                  ),

                  // Expenses List
                  if (expenses.isEmpty)
                    Container(
                      margin: const EdgeInsets.all(16.0),
                      padding: const EdgeInsets.all(28.0),
                      decoration: BoxDecoration(
                        color: context.bgSurface,
                        borderRadius: BorderRadius.circular(8.0),
                        border: Border.all(color: context.borderSubtle),
                      ),
                      child: Column(
                        children: [
                          Icon(Icons.receipt_long_outlined, size: 40, color: context.textMuted),
                          const SizedBox(height: 10.0),
                          const Text(
                            'No expenses added yet',
                            style: TextStyle(fontSize: 15.0, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 4.0),
                          Text(
                            _group.isDone
                                ? 'No expenses recorded for this party.'
                                : 'Click "+ Add Expense" at the bottom right to record who paid and who was involved.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12.0, color: context.textMuted),
                          ),
                        ],
                      ),
                    )
                  else
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 16.0),
                      itemCount: expenses.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8.0),
                      itemBuilder: (context, index) {
                        final expense = expenses[index];
                        return Container(
                          decoration: BoxDecoration(
                            color: context.bgSurface,
                            borderRadius: BorderRadius.circular(8.0),
                            border: Border.all(color: context.borderSubtle),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8.0),
                            onTap: _group.isDone ? null : () => _showExpenseModal(expense: expense),
                            child: Padding(
                              padding: const EdgeInsets.all(14.0),
                              child: Row(
                                children: [
                                  Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color: context.isDarkMode ? const Color(0xFF1E3A5F) : Colors.blue.shade50,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(Icons.receipt_outlined, size: 18, color: Colors.blue.shade400),
                                  ),
                                  const SizedBox(width: 12.0),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          expense.description,
                                          style: TextStyle(
                                            fontSize: 14.0,
                                            fontWeight: FontWeight.w700,
                                            color: context.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 3.0),
                                        Text(
                                          'Paid by ${expense.paidBy} • For ${expense.involvedMembers.join(", ")}',
                                          style: TextStyle(fontSize: 11.0, color: context.textMuted),
                                        ),
                                        const SizedBox(height: 2.0),
                                        Text(
                                          DateFormat('dd MMM yyyy').format(expense.date),
                                          style: TextStyle(fontSize: 11.0, color: context.textMuted),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    '₹${_formatAmount(expense.amount)}',
                                    style: TextStyle(
                                      fontSize: 15.0,
                                      fontWeight: FontWeight.w800,
                                      color: context.textPrimary,
                                    ),
                                  ),
                                  if (!_group.isDone) ...[
                                    const SizedBox(width: 4.0),
                                    IconButton(
                                      icon: Icon(Icons.delete_outline, size: 18, color: Colors.grey.shade400),
                                      onPressed: () => _confirmDeleteExpense(expense),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                ],
              );
            },
          ),
          floatingActionButton: _group.isDone
              ? null
              : FloatingActionButton.extended(
                  icon: const Icon(Icons.add, size: 20),
                  label: const Text('Add Expense', style: TextStyle(fontWeight: FontWeight.w600)),
                  backgroundColor: const Color(0xFF0F172A),
                  foregroundColor: Colors.white,
                  onPressed: () => _showExpenseModal(),
                ),
        );
      },
    );
  }
}
