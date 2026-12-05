import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/transaction_model.dart';
import '../../models/transaction_summary_model.dart';
import '../../services/auth_service.dart';
import '../../services/expense_service.dart';
import '../../services/suggestion_service.dart';
import '../../services/transaction_summary_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/suggestion_field_wrapper.dart';
import 'move_entry_group_sheet.dart';

class AddTransactionScreen extends StatefulWidget {
  final String groupId;
  final String monthId;
  final String? groupName;
  final TransactionModel? transaction; // If provided, screen operates in Edit mode
  final bool allowSummaryTransfer;

  const AddTransactionScreen({
    super.key,
    required this.groupId,
    required this.monthId,
    this.groupName,
    this.transaction,
    this.allowSummaryTransfer = true,
  });

  @override
  State<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddReceivedRow {
  final String id;
  final TextEditingController nameController;
  final TextEditingController amountController;
  final DateTime date;

  _AddReceivedRow({
    required this.id,
    String initialName = '',
    String initialAmount = '',
    required this.date,
  })  : nameController = TextEditingController(text: initialName),
        amountController = TextEditingController(text: initialAmount);

  void dispose() {
    nameController.dispose();
    amountController.dispose();
  }
}

class _AddTransactionScreenState extends State<AddTransactionScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _amountController;
  final List<_AddReceivedRow> _receivedRows = [];

  late String _type;
  late DateTime _selectedDate;
  bool _isLoading = false;
  String? _errorMessage;
  bool _transferToSummary = false;
  String _summaryCategoryId = TransactionCategory.miscellaneous.id;

  bool get _isEditing => widget.transaction != null;

  bool get _alreadyTransferredToSummary {
    final tx = widget.transaction;
    if (tx == null) return false;
    final uid = AuthService.instance.currentUser?.id;
    if (uid == null || uid.isEmpty) return false;
    return TransactionSummaryService.instance
        .getTransferredSourceTransactionIds(uid)
        .contains(tx.id);
  }

  String _formatNum(double val) {
    if (val <= 0) return '';
    return val.truncateToDouble() == val ? val.toInt().toString() : val.toString();
  }

  @override
  void initState() {
    super.initState();
    final tx = widget.transaction;
    if (tx != null) {
      _nameController = TextEditingController(text: tx.name);
      _amountController = TextEditingController(text: _formatNum(tx.amount));
      if (tx.receivedEntries.isNotEmpty) {
        for (final entry in tx.receivedEntries) {
          _receivedRows.add(
            _AddReceivedRow(
              id: entry.id,
              initialName: entry.fromName,
              initialAmount: _formatNum(entry.amount),
              date: entry.date,
            ),
          );
        }
      } else if (tx.effectiveReceivedAmount > 0) {
        _receivedRows.add(
          _AddReceivedRow(
            id: 'rec_legacy',
            initialName: '',
            initialAmount: _formatNum(tx.effectiveReceivedAmount),
            date: tx.date,
          ),
        );
      }
      _type = tx.type;
      _selectedDate = tx.date;
    } else {
      _nameController = TextEditingController();
      _amountController = TextEditingController();
      _type = 'expense';
      _selectedDate = DateTime.now();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    for (final row in _receivedRows) {
      row.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: context.datePickerColorScheme,
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }

  Future<void> _handleSaveTransaction() async {
    if (!_formKey.currentState!.validate()) return;

    final currentUser = AuthService.instance.currentUser;
    if (currentUser == null) return;

    final parsedAmount = double.tryParse(_amountController.text.trim());
    if (parsedAmount == null || parsedAmount <= 0) {
      setState(() {
        _errorMessage = 'Please enter a valid positive number';
      });
      return;
    }

    final List<ReceivedEntry> parsedEntries = [];
    for (final row in _receivedRows) {
      final fromName = row.nameController.text.trim();
      final rawAmt = row.amountController.text.trim();
      if (fromName.isEmpty && rawAmt.isEmpty) continue;

      final amt = rawAmt.isEmpty ? 0.0 : double.tryParse(rawAmt);
      if (amt == null || amt < 0) {
        setState(() {
          _errorMessage = 'Please enter valid received amounts (0 or more)';
        });
        return;
      }
      if (fromName.isNotEmpty && amt <= 0) {
        setState(() {
          _errorMessage = 'Please enter amount received from $fromName';
        });
        return;
      }
      if (amt > 0) {
        parsedEntries.add(
          ReceivedEntry(
            id: row.id,
            fromName: fromName,
            amount: amt,
            date: row.date,
          ),
        );
      }
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final cleanName = _nameController.text.trim();
      final totalRec = parsedEntries.fold(0.0, (s, e) => s + e.amount);
      final netAmt = (parsedAmount - totalRec).abs();

      TransactionModel? createdTx;
      if (_isEditing) {
        await ExpenseService.instance.updateTransaction(
          groupId: widget.groupId,
          monthId: widget.monthId,
          oldTransaction: widget.transaction!,
          name: cleanName,
          amount: parsedAmount,
          receivedEntries: parsedEntries,
          type: _type,
          date: _selectedDate,
        );
      } else {
        createdTx = await ExpenseService.instance.addTransaction(
          groupId: widget.groupId,
          monthId: widget.monthId,
          name: cleanName,
          amount: parsedAmount,
          receivedEntries: parsedEntries,
          type: _type,
          date: _selectedDate,
          createdBy: currentUser.id,
        );
      }

      if (_transferToSummary && netAmt > 0 && !_alreadyTransferredToSummary) {
        await TransactionSummaryService.instance.addTransaction(
          userId: currentUser.id,
          title: cleanName,
          amount: netAmt,
          categoryId: _summaryCategoryId,
          date: _selectedDate,
          type: _type == 'withdrawal' ? 'refund' : 'expense',
          sourceGroupId: widget.groupId,
          sourceGroupName: widget.groupName,
          sourceTransactionId: createdTx?.id ?? widget.transaction?.id,
        );
      }

      if (mounted) {
        Navigator.of(context).pop(
          !_isEditing && !_transferToSummary
              ? {
                  'title': cleanName,
                  'amount': netAmt > 0 ? netAmt : parsedAmount,
                  'type': _type == 'withdrawal' ? 'refund' : 'expense',
                  'date': _selectedDate,
                }
              : null,
        );
      }
    } catch (e) {
      setState(() {
        _errorMessage = e.toString().replaceAll('Exception:', '').trim();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _handleDelete() async {
    if (widget.transaction == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Entry?'),
        content: Text(
          'Are you sure you want to delete "${widget.transaction!.name}" (${widget.transaction!.formattedSignedAmount})?',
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
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      setState(() => _isLoading = true);
      try {
        await ExpenseService.instance.deleteTransaction(
          groupId: widget.groupId,
          monthId: widget.monthId,
          transaction: widget.transaction!,
        );
        if (mounted) {
          Navigator.of(context).pop();
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _errorMessage = e.toString();
          });
        }
      }
    }
  }

  Future<void> _handleMoveToGroup() async {
    final tx = widget.transaction;
    if (tx == null || _isLoading) return;
    try {
      final moved = await showMoveTransactionToGroupSheet(
        context: context,
        sourceGroupId: widget.groupId,
        sourceMonthId: widget.monthId,
        transaction: tx,
      );
      if (moved && mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.toString());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isExpense = _type == 'expense';

    return Scaffold(
      backgroundColor: context.bgSurface,
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit Entry' : 'Add Transaction'),
        actions: [
          if (_isEditing)
            IconButton(
              tooltip: 'Delete Entry',
              icon: const Icon(Icons.delete_outline, color: Color(0xFFDC2626)),
              onPressed: _isLoading ? null : _handleDelete,
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_errorMessage != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12.0),
                        margin: const EdgeInsets.only(bottom: 20.0),
                        decoration: BoxDecoration(
                          color: context.errorBannerBg,
                          borderRadius: BorderRadius.circular(4.0),
                          border: Border.all(color: context.errorBannerBorder),
                        ),
                        child: Text(
                          _errorMessage!,
                          style: TextStyle(
                            color: context.negativeText,
                            fontSize: 13.0,
                          ),
                        ),
                      ),
                    ],

                    // Type Selector: Expense (+) vs Withdrawal (-)
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () => setState(() => _type = 'expense'),
                            borderRadius: BorderRadius.circular(4.0),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12.0),
                              decoration: BoxDecoration(
                                color: isExpense
                                    ? const Color(0xFF15803D)
                                    : context.bgSubtle,
                                borderRadius: BorderRadius.circular(4.0),
                                border: Border.all(
                                  color: isExpense
                                      ? const Color(0xFF15803D)
                                      : context.borderStrong,
                                ),
                              ),
                              child: Center(
                                child: Text(
                                  'Expense (+)',
                                  style: TextStyle(
                                    fontSize: 14.0,
                                    fontWeight: FontWeight.w700,
                                    color: isExpense ? Colors.white : context.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12.0),
                        Expanded(
                          child: InkWell(
                            onTap: () => setState(() => _type = 'withdrawal'),
                            borderRadius: BorderRadius.circular(4.0),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12.0),
                              decoration: BoxDecoration(
                                color: !isExpense
                                    ? const Color(0xFFDC2626)
                                    : context.bgSubtle,
                                borderRadius: BorderRadius.circular(4.0),
                                border: Border.all(
                                  color: !isExpense
                                      ? const Color(0xFFDC2626)
                                      : context.borderStrong,
                                ),
                              ),
                              child: Center(
                                child: Text(
                                  'Withdrawal (-)',
                                  style: TextStyle(
                                    fontSize: 14.0,
                                    fontWeight: FontWeight.w700,
                                    color: !isExpense ? Colors.white : context.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24.0),

                    // Expense/Transaction Name
                    Text(
                      'Transaction Name',
                      style: TextStyle(
                        fontSize: 13.0,
                        fontWeight: FontWeight.w600,
                        color: context.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6.0),
                    SuggestionFieldWrapper(
                      controller: _nameController,
                      suggestionsProvider: SuggestionService.instance.getDescriptionSuggestions,
                      child: TextFormField(
                        controller: _nameController,
                        autofocus: !_isEditing,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          hintText: 'e.g. Dinner, Groceries, Cab',
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Please enter a transaction name';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(height: 20.0),

                    // Amount
                    Text(
                      'Amount',
                      style: TextStyle(
                        fontSize: 13.0,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade800,
                      ),
                    ),
                    const SizedBox(height: 6.0),
                    TextFormField(
                      controller: _amountController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      textInputAction: TextInputAction.done,
                      style: TextStyle(
                        fontSize: 18.0,
                        fontWeight: FontWeight.w700,
                        color: context.textPrimary,
                      ),
                      decoration: InputDecoration(
                        prefixIcon: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14.0),
                          child: Text(
                            isExpense ? '+ ₹' : '- ₹',
                            style: TextStyle(
                              fontSize: 18.0,
                              fontWeight: FontWeight.w700,
                              color: isExpense
                                  ? context.positiveText
                                  : context.negativeText,
                            ),
                          ),
                        ),
                        prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
                        hintText: '0',
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Please enter an amount';
                        }
                        final numVal = double.tryParse(value.trim());
                        if (numVal == null || numVal <= 0) {
                          return 'Please enter a valid positive number';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 20.0),

                    // Received Back (Multiple Named Entries, Optional)
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Money Received Back (Optional)',
                            style: TextStyle(
                              fontSize: 13.0,
                              fontWeight: FontWeight.w600,
                              color: context.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8.0),
                        TextButton.icon(
                          onPressed: () {
                            setState(() {
                              _receivedRows.add(
                                _AddReceivedRow(
                                  id: 'rec_${DateTime.now().microsecondsSinceEpoch}_${_receivedRows.length}',
                                  date: DateTime.now(),
                                ),
                              );
                            });
                          },
                          icon: const Icon(Icons.add, size: 16),
                          label: const Text('Add Person'),
                        ),
                      ],
                    ),
                    if (_receivedRows.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6.0),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: Text(
                                'Received From',
                                style: TextStyle(fontSize: 11.5, color: context.textMuted),
                              ),
                            ),
                            const SizedBox(width: 8.0),
                            Expanded(
                              flex: 2,
                              child: Text(
                                'Amount (₹)',
                                style: TextStyle(fontSize: 11.5, color: context.textMuted),
                              ),
                            ),
                            const SizedBox(width: 32.0),
                          ],
                        ),
                      ),
                      ...List.generate(_receivedRows.length, (idx) {
                        final row = _receivedRows[idx];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8.0),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: SuggestionFieldWrapper(
                                  controller: row.nameController,
                                  suggestionsProvider: SuggestionService.instance.getNameSuggestions,
                                  child: TextFormField(
                                    controller: row.nameController,
                                    textCapitalization: TextCapitalization.words,
                                    decoration: const InputDecoration(
                                      hintText: 'Name (e.g. Rahul)',
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8.0),
                              Expanded(
                                flex: 2,
                                child: TextFormField(
                                  controller: row.amountController,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  decoration: const InputDecoration(
                                    prefixText: '₹ ',
                                    hintText: '0',
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 32.0,
                                child: IconButton(
                                  padding: EdgeInsets.zero,
                                  icon: Icon(Icons.close, size: 18, color: Colors.grey.shade600),
                                  onPressed: () {
                                    setState(() {
                                      final removed = _receivedRows.removeAt(idx);
                                      removed.dispose();
                                    });
                                  },
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                    const SizedBox(height: 16.0),

                    // Date Picker Field
                    Text(
                      'Date',
                      style: TextStyle(
                        fontSize: 13.0,
                        fontWeight: FontWeight.w600,
                        color: context.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6.0),
                    InkWell(
                      onTap: _pickDate,
                      borderRadius: BorderRadius.circular(4.0),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14.0,
                          vertical: 14.0,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(color: context.borderStrong),
                          borderRadius: BorderRadius.circular(4.0),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.calendar_today_outlined,
                              size: 18.0,
                              color: context.textPrimary,
                            ),
                            const SizedBox(width: 12.0),
                            Text(
                              DateFormat('d MMMM yyyy').format(_selectedDate),
                              style: TextStyle(
                                fontSize: 15.0,
                                fontWeight: FontWeight.w500,
                                color: context.textPrimary,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              'Change',
                              style: TextStyle(
                                fontSize: 13.0,
                                fontWeight: FontWeight.w600,
                                color: context.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18.0),

                    if (widget.allowSummaryTransfer) ...[
                      // Optional direct transfer to Transaction Summary with category icon
                      Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12.0,
                        vertical: 8.0,
                      ),
                      decoration: BoxDecoration(
                        color: context.bgPage,
                        borderRadius: BorderRadius.circular(8.0),
                        border: Border.all(color: context.borderSubtle),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_alreadyTransferredToSummary)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 4.0),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.check_circle_outline_rounded,
                                    size: 18,
                                    color: Color(0xFF15803D),
                                  ),
                                  SizedBox(width: 10.0),
                                  Expanded(
                                    child: Text(
                                      'Already transferred to Summary',
                                      style: TextStyle(
                                        fontSize: 13.0,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF15803D),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else ...[
                            Row(
                              children: [
                                Icon(
                                  Icons.pie_chart_outline_rounded,
                                  size: 18,
                                  color: context.textPrimary,
                                ),
                                const SizedBox(width: 10.0),
                                Expanded(
                                  child: Text(
                                    'Also transfer to Transaction Summary',
                                    style: TextStyle(
                                      fontSize: 13.0,
                                      fontWeight: FontWeight.w600,
                                      color: context.textPrimary,
                                    ),
                                  ),
                                ),
                                Switch(
                                  key: const Key('add_tx_transfer_summary_switch'),
                                  value: _transferToSummary,
                                  activeThumbColor: context.accentPrimary,
                                  onChanged: (val) {
                                    setState(() {
                                      _transferToSummary = val;
                                      if (val) {
                                        _summaryCategoryId =
                                            TransactionCategory.inferFromText(
                                          _nameController.text,
                                          groupName: widget.groupName,
                                        ).id;
                                      }
                                    });
                                  },
                                ),
                              ],
                            ),
                            if (_transferToSummary) ...[
                              const SizedBox(height: 8.0),
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: TransactionCategory.all.map((cat) {
                                    final selected = _summaryCategoryId == cat.id;
                                    return Padding(
                                      padding: const EdgeInsets.only(right: 6.0),
                                      child: ChoiceChip(
                                        key: Key('add_tx_cat_${cat.id}'),
                                        avatar: Icon(
                                          cat.icon,
                                          size: 15,
                                          color: selected
                                              ? context.accentOnPrimary
                                              : cat.color,
                                        ),
                                        label: Text(cat.label),
                                        selected: selected,
                                        selectedColor: context.accentPrimary,
                                        backgroundColor: context.bgSurface,
                                        labelStyle: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: selected
                                              ? context.accentOnPrimary
                                              : context.textPrimary,
                                        ),
                                        onSelected: (_) => setState(
                                          () => _summaryCategoryId = cat.id,
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                              const SizedBox(height: 4.0),
                            ],
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 22.0),
                    ],

                    // Submit Button
                    SizedBox(
                      height: 48.0,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: context.accentPrimary,
                          foregroundColor: context.accentOnPrimary,
                        ),
                        onPressed: _isLoading ? null : _handleSaveTransaction,
                        child: _isLoading
                            ? const SizedBox(
                                width: 20.0,
                                height: 20.0,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.0,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                _isEditing ? 'Save Changes' : 'Add Transaction',
                                style: const TextStyle(
                                  fontSize: 15.0,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                      ),
                    ),

                    if (_isEditing) ...[
                      const SizedBox(height: 12.0),
                      SizedBox(
                        height: 48.0,
                        child: OutlinedButton.icon(
                          key: const Key('edit_tx_move_group_btn'),
                          icon: Icon(
                            Icons.drive_file_move_outlined,
                            color: context.textPrimary,
                            size: 18,
                          ),
                          label: Text(
                            'Move to Another Group',
                            style: TextStyle(
                              color: context.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          onPressed: _isLoading ? null : _handleMoveToGroup,
                        ),
                      ),
                      const SizedBox(height: 12.0),
                      SizedBox(
                        height: 48.0,
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.delete_outline, color: Color(0xFFDC2626), size: 18),
                          label: const Text(
                            'Delete Entry',
                            style: TextStyle(
                              color: Color(0xFFDC2626),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFFFCA5A5)),
                          ),
                          onPressed: _isLoading ? null : _handleDelete,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
