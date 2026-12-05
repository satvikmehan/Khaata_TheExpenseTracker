import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/transaction_summary_model.dart';
import '../../services/suggestion_service.dart';
import '../../services/transaction_summary_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/suggestion_field_wrapper.dart';

/// Opens a bottom sheet to add a manual summary entry, edit an existing one,
/// or finalize a prefilled transfer from a group transaction.
/// Returns `true` if a transaction was saved or deleted.
Future<bool?> showSummaryTransactionEntrySheet({
  required BuildContext context,
  required String userId,
  SummaryTransactionModel? existing,
  String? initialTitle,
  double? initialAmount,
  String? initialCategoryId,
  String? initialType,
  DateTime? initialDate,
  String? initialNote,
  String? sourceGroupId,
  String? sourceGroupName,
  String? sourceTransactionId,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.bgSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16.0)),
    ),
    builder: (ctx) => _SummaryTransactionEntrySheet(
      userId: userId,
      existing: existing,
      initialTitle: initialTitle,
      initialAmount: initialAmount,
      initialCategoryId: initialCategoryId,
      initialType: initialType,
      initialDate: initialDate,
      initialNote: initialNote,
      sourceGroupId: sourceGroupId,
      sourceGroupName: sourceGroupName,
      sourceTransactionId: sourceTransactionId,
    ),
  );
}

class _SummaryTransactionEntrySheet extends StatefulWidget {
  final String userId;
  final SummaryTransactionModel? existing;
  final String? initialTitle;
  final double? initialAmount;
  final String? initialCategoryId;
  final String? initialType;
  final DateTime? initialDate;
  final String? initialNote;
  final String? sourceGroupId;
  final String? sourceGroupName;
  final String? sourceTransactionId;

  const _SummaryTransactionEntrySheet({
    required this.userId,
    this.existing,
    this.initialTitle,
    this.initialAmount,
    this.initialCategoryId,
    this.initialType,
    this.initialDate,
    this.initialNote,
    this.sourceGroupId,
    this.sourceGroupName,
    this.sourceTransactionId,
  });

  @override
  State<_SummaryTransactionEntrySheet> createState() =>
      _SummaryTransactionEntrySheetState();
}

class _SummaryTransactionEntrySheetState
    extends State<_SummaryTransactionEntrySheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;

  late String _categoryId;
  late String _type;
  late DateTime _selectedDate;
  bool _isSaving = false;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final rawTitle = e?.title ?? widget.initialTitle ?? '';
    final rawAmt = e?.amount ?? widget.initialAmount;
    final amtText = rawAmt != null && rawAmt > 0
        ? (rawAmt.truncateToDouble() == rawAmt
            ? rawAmt.toInt().toString()
            : rawAmt.toStringAsFixed(2))
        : '';

    _titleController = TextEditingController(text: rawTitle);
    _amountController = TextEditingController(text: amtText);
    _noteController = TextEditingController(
      text: e?.note ?? widget.initialNote ?? '',
    );

    if (e != null) {
      _categoryId = e.categoryId;
    } else if (widget.initialCategoryId != null &&
        widget.initialCategoryId!.isNotEmpty) {
      _categoryId = widget.initialCategoryId!;
    } else {
      _categoryId = TransactionCategory.inferFromText(
        rawTitle,
        groupName: widget.sourceGroupName,
      ).id;
    }

    _type = e?.type ?? widget.initialType ?? 'expense';
    _selectedDate = e?.date ?? widget.initialDate ?? DateTime.now();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _save() async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) return;
    final parsedAmt = double.tryParse(_amountController.text.trim()) ?? 0.0;
    if (parsedAmt <= 0) return;

    setState(() => _isSaving = true);
    try {
      if (_isEditing) {
        await TransactionSummaryService.instance.updateTransaction(
          userId: widget.userId,
          existing: widget.existing!,
          title: _titleController.text.trim(),
          amount: parsedAmt,
          categoryId: _categoryId,
          date: _selectedDate,
          type: _type,
          note: _noteController.text.trim(),
        );
      } else {
        await TransactionSummaryService.instance.addTransaction(
          userId: widget.userId,
          title: _titleController.text.trim(),
          amount: parsedAmt,
          categoryId: _categoryId,
          date: _selectedDate,
          type: _type,
          note: _noteController.text.trim(),
          sourceGroupId: widget.sourceGroupId,
          sourceGroupName: widget.sourceGroupName,
          sourceTransactionId: widget.sourceTransactionId,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Summary Entry?'),
        content: Text(
          'Remove "${widget.existing!.title}" (${widget.existing!.formattedSignedAmount}) from Transaction Summary?',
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
      setState(() => _isSaving = true);
      await TransactionSummaryService.instance.deleteTransaction(
        userId: widget.userId,
        transactionId: widget.existing!.id,
      );
      if (mounted) Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final fromGroupName =
        widget.existing?.sourceGroupName ?? widget.sourceGroupName;

    return Padding(
      padding: EdgeInsets.only(
        left: 20.0,
        right: 20.0,
        top: 20.0,
        bottom: bottomInset + 20.0,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isEditing
                                ? 'Edit Summary Entry'
                                : (fromGroupName != null
                                    ? 'Transfer to Summary'
                                    : 'Add Transaction Summary'),
                            style: TextStyle(
                              fontSize: 18.0,
                              fontWeight: FontWeight.w800,
                              color: context.textPrimary,
                            ),
                          ),
                          if (fromGroupName != null && fromGroupName.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 3.0),
                              child: Text(
                                'From group: $fromGroupName',
                                style: TextStyle(
                                  fontSize: 12.0,
                                  fontWeight: FontWeight.w600,
                                  color: context.textSecondary,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (_isEditing)
                      IconButton(
                        key: const Key('summary_entry_delete_btn'),
                        tooltip: 'Delete Entry',
                        icon: const Icon(
                          Icons.delete_outline,
                          color: Color(0xFFDC2626),
                        ),
                        onPressed: _isSaving ? null : _delete,
                      ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 12.0),

                // Type Toggle: Expense vs Refund
                Row(
                  children: [
                    Expanded(
                      child: ChoiceChip(
                        key: const Key('summary_type_expense'),
                        label: const Center(child: Text('Expense (+)')),
                        selected: _type == 'expense',
                        selectedColor: context.accentPrimary,
                        backgroundColor: context.bgSubtle,
                        labelStyle: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: _type == 'expense'
                              ? context.accentOnPrimary
                              : context.textPrimary,
                        ),
                        onSelected: (_) => setState(() => _type = 'expense'),
                      ),
                    ),
                    const SizedBox(width: 8.0),
                    Expanded(
                      child: ChoiceChip(
                        key: const Key('summary_type_refund'),
                        label: const Center(child: Text('Refund / Credit (-)')),
                        selected: _type == 'refund',
                        selectedColor: const Color(0xFF15803D),
                        backgroundColor: context.bgSubtle,
                        labelStyle: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: _type == 'refund'
                              ? Colors.white
                              : context.textPrimary,
                        ),
                        onSelected: (_) => setState(() => _type = 'refund'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12.0),

                // Title
                SuggestionFieldWrapper(
                  controller: _titleController,
                  suggestionsProvider:
                      SuggestionService.instance.getDescriptionSuggestions,
                  child: TextFormField(
                    key: const Key('summary_entry_title_input'),
                    controller: _titleController,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Title / Description',
                      hintText: 'e.g. Lunch, Jeans, Movie tickets',
                    ),
                    validator: (val) =>
                        val == null || val.trim().isEmpty ? 'Enter title' : null,
                  ),
                ),
                const SizedBox(height: 12.0),

                // Amount & Date Row
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextFormField(
                        key: const Key('summary_entry_amount_input'),
                        controller: _amountController,
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Amount (₹)',
                          prefixText: '₹ ',
                        ),
                        validator: (val) {
                          final v = double.tryParse(val?.trim() ?? '');
                          if (v == null || v <= 0) return 'Valid amount';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10.0),
                    Expanded(
                      flex: 2,
                      child: InkWell(
                        key: const Key('summary_entry_date_btn'),
                        onTap: _pickDate,
                        borderRadius: BorderRadius.circular(4.0),
                        child: Container(
                          height: 48.0,
                          padding: const EdgeInsets.symmetric(horizontal: 10.0),
                          decoration: BoxDecoration(
                            color: context.bgPage,
                            border: Border.all(color: context.borderStrong),
                            borderRadius: BorderRadius.circular(4.0),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.calendar_today_outlined,
                                size: 16,
                                color: context.textPrimary,
                              ),
                              const SizedBox(width: 6.0),
                              Flexible(
                                child: Text(
                                  DateFormat('d MMM yy').format(_selectedDate),
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13.0,
                                    fontWeight: FontWeight.w600,
                                    color: context.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14.0),

                // Category Selector (with icons)
                Text(
                  'Category',
                  style: TextStyle(
                    fontSize: 13.0,
                    fontWeight: FontWeight.w700,
                    color: context.textSecondary,
                  ),
                ),
                const SizedBox(height: 8.0),
                Wrap(
                  spacing: 8.0,
                  runSpacing: 8.0,
                  children: TransactionCategory.all.map((cat) {
                    final selected = _categoryId == cat.id;
                    return InkWell(
                      key: Key('summary_cat_option_${cat.id}'),
                      borderRadius: BorderRadius.circular(8.0),
                      onTap: () => setState(() => _categoryId = cat.id),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10.0,
                          vertical: 7.0,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? cat.color.withValues(alpha: 0.16)
                              : context.bgPage,
                          borderRadius: BorderRadius.circular(8.0),
                          border: Border.all(
                            color: selected ? cat.color : context.borderStrong,
                            width: selected ? 1.5 : 1.0,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(cat.icon, size: 16, color: cat.color),
                            const SizedBox(width: 6.0),
                            Text(
                              cat.label,
                              style: TextStyle(
                                fontSize: 12.0,
                                fontWeight:
                                    selected ? FontWeight.w700 : FontWeight.w500,
                                color: context.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12.0),

                TextFormField(
                  key: const Key('summary_entry_note_input'),
                  controller: _noteController,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Note (Optional)',
                    hintText: 'Any extra detail',
                  ),
                ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14.0),

              SizedBox(
                height: 48.0,
                child: ElevatedButton(
                  key: const Key('summary_entry_save_btn'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.accentPrimary,
                    foregroundColor: context.accentOnPrimary,
                  ),
                  onPressed: _isSaving ? null : _save,
                  child: _isSaving
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: context.accentOnPrimary,
                          ),
                        )
                      : Text(
                          _isEditing
                              ? 'Save Changes'
                              : (fromGroupName != null
                                  ? 'Transfer to Summary'
                                  : 'Add Entry'),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
