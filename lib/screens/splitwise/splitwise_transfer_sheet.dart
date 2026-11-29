import 'package:flutter/material.dart';
import '../../models/group_model.dart';
import '../../models/transaction_model.dart';
import '../../models/udhaar_model.dart';
import '../../services/auth_service.dart';
import '../../services/expense_service.dart';
import '../../services/group_service.dart';
import '../../services/suggestion_service.dart';
import '../../services/udhaar_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/suggestion_field_wrapper.dart';

class SplitwiseTransferSheet extends StatefulWidget {
  final double? initialAmount;
  final String initialNote;
  final String? suggestedPersonName;
  final bool suggestedTheyOwe;
  final bool allowGroupTransfer;

  const SplitwiseTransferSheet({
    super.key,
    this.initialAmount,
    required this.initialNote,
    this.suggestedPersonName,
    this.suggestedTheyOwe = true,
    this.allowGroupTransfer = false,
  });

  @override
  State<SplitwiseTransferSheet> createState() => _SplitwiseTransferSheetState();
}

class _SplitwiseTransferSheetState extends State<SplitwiseTransferSheet> {
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;

  // Udhaar state
  String? _selectedPersonId;
  String _udhaarType = '+';

  // Owner -> Group state
  List<GroupModel> _loadedGroups = [];
  bool _loadingGroups = false;
  String? _selectedGroupId;
  bool _groupAttachAsReceived = false;
  String _groupTxType = 'expense';
  List<TransactionModel> _groupTransactions = [];
  String? _groupActiveMonthId;
  String? _selectedTargetTxId;
  bool _loadingGroupTxs = false;

  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final amt = widget.initialAmount;
    final amtStr = amt != null && amt > 0
        ? (amt.truncateToDouble() == amt ? amt.toInt().toString() : amt.toStringAsFixed(2))
        : '';
    _amountController = TextEditingController(text: amtStr);
    _noteController = TextEditingController(text: widget.initialNote);
    _udhaarType = widget.suggestedTheyOwe ? '+' : '-';

    final userId = AuthService.instance.currentUser?.id ?? '';

    if (widget.allowGroupTransfer) {
      _loadOwnerGroups(userId);
    } else {
      final cachedPersons = UdhaarService.instance.getCachedPersons(userId);
      _applyPersonDefaultSelection(cachedPersons);
      if (userId.isNotEmpty) {
        UdhaarService.instance.getPersonsOnce(userId).then((fetched) {
          if (!mounted) return;
          setState(() {
            _applyPersonDefaultSelection(fetched);
          });
        });
      }
    }
  }

  void _applyPersonDefaultSelection(List<UdhaarPersonModel> persons) {
    final suggested = widget.suggestedPersonName?.trim() ?? '';
    if (suggested.isNotEmpty) {
      final matched = persons.cast<UdhaarPersonModel?>().firstWhere(
            (p) => p!.name.trim().toLowerCase() == suggested.toLowerCase(),
            orElse: () => null,
          );
      if (matched != null &&
          (_selectedPersonId == null ||
              !persons.any((p) => p.id == _selectedPersonId))) {
        _selectedPersonId = matched.id;
      }
    }
  }

  Future<void> _loadOwnerGroups(String userId) async {
    final cached = GroupService.instance
        .getCachedUserGroups(userId)
        .where((g) => !g.isArchivedFor(userId))
        .toList();
    if (cached.isNotEmpty) {
      _loadedGroups = cached;
      _selectedGroupId = cached.first.id;
      _loadGroupTransactions(cached.first.id);
      return;
    }

    _loadingGroups = true;
    final fetched = (await GroupService.instance.getUserGroupsOnce(userId))
        .where((g) => !g.isArchivedFor(userId))
        .toList();
    if (!mounted) return;
    setState(() {
      _loadedGroups = fetched;
      _loadingGroups = false;
      if (fetched.isNotEmpty) {
        _selectedGroupId = fetched.first.id;
      }
    });
    if (fetched.isNotEmpty) {
      _loadGroupTransactions(fetched.first.id);
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _loadGroupTransactions(String groupId) async {
    setState(() {
      _loadingGroupTxs = true;
      _selectedTargetTxId = null;
      _groupTransactions = [];
    });
    try {
      final month = await ExpenseService.instance.getOrCreateActiveMonth(groupId);
      final txs = await ExpenseService.instance.getTransactionsOnce(groupId, month.id);
      if (mounted) {
        setState(() {
          _groupActiveMonthId = month.id;
          _groupTransactions = txs;
          if (txs.isNotEmpty) {
            _selectedTargetTxId = txs.first.id;
          }
          _loadingGroupTxs = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loadingGroupTxs = false);
      }
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  String _formatAmount(double amount) {
    final absAmt = amount.abs();
    return absAmt.truncateToDouble() == absAmt
        ? absAmt.toInt().toString()
        : absAmt.toStringAsFixed(2);
  }

  Future<void> _addNewUdhaarPerson(String userId) async {
    final prefill = widget.suggestedPersonName?.trim() ?? '';
    final controller = TextEditingController(text: prefill);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Udhaar Person'),
        content: SuggestionFieldWrapper(
          controller: controller,
          suggestionsProvider: SuggestionService.instance.getNameSuggestions,
          child: TextField(
            controller: controller,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Person Name',
              hintText: 'e.g. Rahul',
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
              final text = controller.text.trim();
              if (text.isNotEmpty) Navigator.pop(ctx, text);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );

    if (name != null && name.isNotEmpty) {
      final existing = UdhaarService.instance
          .getCachedPersons(userId)
          .cast<UdhaarPersonModel?>()
          .firstWhere(
            (p) => p!.name.trim().toLowerCase() == name.trim().toLowerCase(),
            orElse: () => null,
          );
      final target = existing ??
          await UdhaarService.instance.addPerson(
            userId: userId,
            name: name,
          );
      if (mounted) {
        setState(() => _selectedPersonId = target.id);
      }
    }
  }

  Future<void> _handleConfirm(List<UdhaarPersonModel> persons) async {
    final user = AuthService.instance.currentUser;
    if (user == null) return;

    final amount = double.tryParse(_amountController.text.trim().replaceAll(',', ''));
    if (amount == null || amount <= 0) {
      _showError('Please enter a valid positive amount');
      return;
    }

    final note = _noteController.text.trim().isNotEmpty
        ? _noteController.text.trim()
        : widget.initialNote;
    final now = DateTime.now();

    setState(() => _isSaving = true);

    try {
      String summaryMsg = '';

      if (widget.allowGroupTransfer) {
        final groups = _loadedGroups;
        final groupId = _selectedGroupId ?? (groups.isNotEmpty ? groups.first.id : null);
        if (groupId == null) {
          _showError('Create or join a group first');
          setState(() => _isSaving = false);
          return;
        }
        final group = groups.firstWhere((g) => g.id == groupId, orElse: () => groups.first);
        final monthId = _groupActiveMonthId ??
            (await ExpenseService.instance.getOrCreateActiveMonth(groupId)).id;

        if (_groupAttachAsReceived) {
          final targetTx = _groupTransactions.cast<TransactionModel?>().firstWhere(
                (t) => t?.id == _selectedTargetTxId,
                orElse: () => null,
              );
          if (targetTx == null) {
            _showError('Select an existing group entry to attach received money');
            setState(() => _isSaving = false);
            return;
          }
          final fromName = (widget.suggestedPersonName?.trim().isNotEmpty ?? false)
              ? widget.suggestedPersonName!.trim()
              : note;
          final updatedEntries = [
            ...targetTx.receivedEntries,
            ReceivedEntry(
              id: 'rec_${now.microsecondsSinceEpoch}',
              fromName: fromName,
              amount: amount,
              date: now,
            ),
          ];
          await ExpenseService.instance.updateTransactionReceivedEntries(
            groupId: groupId,
            monthId: monthId,
            transaction: targetTx,
            receivedEntries: updatedEntries,
          );
          summaryMsg =
              'Added ₹${_formatAmount(amount)} received from $fromName on "${targetTx.name}"';
        } else {
          await ExpenseService.instance.addTransaction(
            groupId: groupId,
            monthId: monthId,
            name: note,
            amount: amount,
            type: _groupTxType,
            date: now,
            createdBy: user.id,
          );
          summaryMsg = 'Transferred ₹${_formatAmount(amount)} to ${group.name}';
        }
      } else {
        UdhaarPersonModel? targetPerson;
        final suggestedName = widget.suggestedPersonName?.trim() ?? '';
        if (_selectedPersonId != null) {
          targetPerson = persons.cast<UdhaarPersonModel?>().firstWhere(
                (p) => p!.id == _selectedPersonId,
                orElse: () => null,
              );
        }
        if (targetPerson == null && suggestedName.isNotEmpty) {
          targetPerson = persons.cast<UdhaarPersonModel?>().firstWhere(
                (p) => p!.name.trim().toLowerCase() == suggestedName.toLowerCase(),
                orElse: () => null,
              );
        }

        if (targetPerson == null) {
          _showError('Please select an Udhaar contact or tap New');
          setState(() => _isSaving = false);
          return;
        }

        await UdhaarService.instance.addTransaction(
          userId: user.id,
          personId: targetPerson.id,
          type: _udhaarType,
          amount: amount,
          note: note,
          date: now,
        );
        summaryMsg =
            'Transferred ₹${_formatAmount(amount)} to ${targetPerson.name} in Udhaar';
      }

      if (mounted) {
        Navigator.pop(context, summaryMsg);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        _showError('Transfer failed: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final userId = AuthService.instance.currentUser?.id ?? '';

    if (widget.allowGroupTransfer) {
      return _buildSheetContent(
        context,
        userId,
        UdhaarService.instance.getCachedPersons(userId),
      );
    }

    return StreamBuilder<List<UdhaarPersonModel>>(
      stream: UdhaarService.instance.streamPersons(userId),
      initialData: UdhaarService.instance.getCachedPersons(userId),
      builder: (context, snapshot) {
        final persons = snapshot.data ?? UdhaarService.instance.getCachedPersons(userId);
        return _buildSheetContent(context, userId, persons);
      },
    );
  }

  Widget _buildSheetContent(
    BuildContext context,
    String userId,
    List<UdhaarPersonModel> persons,
  ) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    final title = widget.allowGroupTransfer
        ? 'Transfer Net Spend to Group'
        : 'Transfer to Udhaar';
    final confirmLabel = widget.allowGroupTransfer
        ? 'Transfer to Group'
        : 'Transfer to Udhaar';

    return Padding(
      padding: EdgeInsets.only(
        left: 20.0,
        right: 20.0,
        top: 18.0,
        bottom: bottomInset + 20.0,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 17.5,
                    fontWeight: FontWeight.w700,
                    color: context.textPrimary,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 10.0),

            // Editable Amount + Note
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    key: const Key('transfer_amount_input'),
                    controller: _amountController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Amount (₹)',
                      prefixText: '₹ ',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 10.0),
                Expanded(
                  flex: 3,
                  child: SuggestionFieldWrapper(
                    controller: _noteController,
                    suggestionsProvider: SuggestionService.instance.getDescriptionSuggestions,
                    child: TextField(
                      key: const Key('transfer_note_input'),
                      controller: _noteController,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Note / Description',
                        isDense: true,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14.0),

            if (widget.allowGroupTransfer)
              _buildGroupSection(_loadedGroups)
            else
              _buildUdhaarSection(userId, persons),

            const SizedBox(height: 18.0),

            SizedBox(
              height: 46.0,
              child: ElevatedButton(
                key: const Key('confirm_transfer_amount_btn'),
                onPressed: _isSaving ? null : () => _handleConfirm(persons),
                child: Text(_isSaving ? 'Transferring...' : confirmLabel),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUdhaarSection(String userId, List<UdhaarPersonModel> persons) {
    final suggested = widget.suggestedPersonName?.trim() ?? '';
    UdhaarPersonModel? matchedSuggested;
    if (suggested.isNotEmpty) {
      for (final p in persons) {
        if (p.name.trim().toLowerCase() == suggested.toLowerCase()) {
          matchedSuggested = p;
          break;
        }
      }
    }

    final items = persons
        .map(
          (p) => DropdownMenuItem<String>(
            value: p.id,
            child: Text(
              p.name,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        )
        .toList();

    final validValues = persons.map((e) => e.id).toSet();
    final String? dropdownVal = validValues.contains(_selectedPersonId)
        ? _selectedPersonId
        : matchedSuggested?.id;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              key: const Key('transfer_udhaar_person_dropdown'),
              child: DropdownButtonFormField<String>(
                key: ValueKey('udhaar_dd_${dropdownVal ?? 'none'}_${persons.length}'),
                initialValue: dropdownVal,
                isExpanded: true,
                hint: const Text('Select'),
                disabledHint: const Text('Select'),
                decoration: const InputDecoration(labelText: 'Udhaar Contact'),
                items: items,
                onChanged: persons.isEmpty
                    ? null
                    : (val) => setState(() => _selectedPersonId = val),
              ),
            ),
            const SizedBox(width: 8.0),
            TextButton.icon(
              key: const Key('transfer_new_udhaar_person_btn'),
              onPressed: () => _addNewUdhaarPerson(userId),
              icon: const Icon(Icons.person_add_alt_1_outlined, size: 17),
              label: const Text('New'),
            ),
          ],
        ),
        const SizedBox(height: 12.0),
        Row(
          children: [
            Expanded(
              child: _buildToggleBtn(
                key: const Key('transfer_udhaar_plus_btn'),
                label: 'They Owe / Give (+)',
                selected: _udhaarType == '+',
                activeColor: const Color(0xFF15803D),
                onTap: () => setState(() => _udhaarType = '+'),
              ),
            ),
            const SizedBox(width: 8.0),
            Expanded(
              child: _buildToggleBtn(
                key: const Key('transfer_udhaar_minus_btn'),
                label: 'You Owe / Received (-)',
                selected: _udhaarType == '-',
                activeColor: const Color(0xFFDC2626),
                onTap: () => setState(() => _udhaarType = '-'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildGroupSection(List<GroupModel> groups) {
    if (_loadingGroups) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12.0),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2.0)),
      );
    }

    if (groups.isEmpty) {
      return const Text(
        'No active groups found. Create or join a group first.',
        style: TextStyle(fontSize: 13.0, color: Color(0xFFDC2626)),
      );
    }

    final currentGroupId = groups.any((g) => g.id == _selectedGroupId)
        ? _selectedGroupId!
        : groups.first.id;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          key: const Key('transfer_group_dropdown'),
          initialValue: currentGroupId,
          decoration: const InputDecoration(labelText: 'Select Group'),
          items: groups.map((g) => DropdownMenuItem(value: g.id, child: Text(g.name))).toList(),
          onChanged: (val) {
            if (val != null) {
              setState(() => _selectedGroupId = val);
              _loadGroupTransactions(val);
            }
          },
        ),
        const SizedBox(height: 8.0),
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'Attach as Money Received Back on an entry',
            style: TextStyle(fontSize: 13.0, fontWeight: FontWeight.w600),
          ),
          value: _groupAttachAsReceived,
          onChanged: (val) => setState(() => _groupAttachAsReceived = val),
        ),
        if (_groupAttachAsReceived)
          _loadingGroupTxs
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8.0),
                  child: Center(child: CircularProgressIndicator(strokeWidth: 2.0)),
                )
              : (_groupTransactions.isEmpty
                  ? const Text(
                      'No entries in this group yet to attach received money.',
                      style: TextStyle(fontSize: 12.5, color: Color(0xFFDC2626)),
                    )
                  : DropdownButtonFormField<String>(
                      initialValue: _groupTransactions.any((t) => t.id == _selectedTargetTxId)
                          ? _selectedTargetTxId
                          : _groupTransactions.first.id,
                      decoration: const InputDecoration(labelText: 'Target Entry'),
                      items: _groupTransactions
                          .map((t) => DropdownMenuItem(
                                value: t.id,
                                child: Text('${t.name} (₹${_formatAmount(t.amount)})'),
                              ))
                          .toList(),
                      onChanged: (val) => setState(() => _selectedTargetTxId = val),
                    ))
        else ...[
          const SizedBox(height: 6.0),
          Row(
            children: [
              Expanded(
                child: _buildToggleBtn(
                  label: 'Expense (+)',
                  selected: _groupTxType == 'expense',
                  activeColor: const Color(0xFF15803D),
                  onTap: () => setState(() => _groupTxType = 'expense'),
                ),
              ),
              const SizedBox(width: 8.0),
              Expanded(
                child: _buildToggleBtn(
                  label: 'Withdrawal (-)',
                  selected: _groupTxType == 'withdrawal',
                  activeColor: const Color(0xFFDC2626),
                  onTap: () => setState(() => _groupTxType = 'withdrawal'),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildToggleBtn({
    Key? key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
    Color? activeColor,
  }) {
    final effectiveActive = activeColor ?? context.accentPrimary;
    final fgSelected =
        activeColor == null ? context.accentOnPrimary : Colors.white;
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(4.0),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10.0, horizontal: 6.0),
        decoration: BoxDecoration(
          color: selected ? effectiveActive : context.bgSubtle,
          borderRadius: BorderRadius.circular(4.0),
          border: Border.all(
            color: selected ? effectiveActive : context.borderStrong,
          ),
        ),
        child: Center(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.0,
              fontWeight: FontWeight.w700,
              color: selected ? fgSelected : context.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
