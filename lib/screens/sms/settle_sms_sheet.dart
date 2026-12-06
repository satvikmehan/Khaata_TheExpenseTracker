import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/group_model.dart';
import '../../models/splitwise_model.dart';
import '../../models/transaction_model.dart';
import '../../models/udhaar_model.dart';
import '../../models/unsettled_sms_model.dart';
import '../../services/auth_service.dart';
import '../../services/expense_service.dart';
import '../../services/group_service.dart';
import '../../services/sms_service.dart';
import '../../services/splitwise_service.dart';
import '../../services/suggestion_service.dart';
import '../../services/udhaar_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/suggestion_field_wrapper.dart';

enum _SettleDestination { group, udhaar, splitwise }

class SettleSmsSheet extends StatefulWidget {
  final UnsettledSmsModel? entry;

  const SettleSmsSheet({super.key, this.entry});

  @override
  State<SettleSmsSheet> createState() => _SettleSmsSheetState();
}

class _SettleSmsSheetState extends State<SettleSmsSheet> {
  _SettleDestination _destination = _SettleDestination.group;
  late bool _isDebit;

  late final TextEditingController _titleController;
  late final TextEditingController _amountController;
  late final TextEditingController _receivedFromController = TextEditingController();
  late DateTime _selectedDate;

  // Group state
  String? _selectedGroupId;
  bool _groupAttachAsReceived = false;
  String _groupTxType = 'expense';
  List<TransactionModel> _groupTransactions = [];
  String? _groupActiveMonthId;
  String? _selectedTargetTxId;
  bool _loadingGroupTxs = false;

  // Udhaar state
  String? _selectedPersonId;
  String _udhaarType = '+';

  // Splitwise state
  String? _selectedSplitwiseId;
  String? _splitwisePaidBy;
  final Set<String> _splitwiseInvolved = {};

  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.entry;
    _isDebit = e?.isDebit ?? true;
    // Keep note/description/name unfilled; only amount & date come from the alert.
    _titleController = TextEditingController();
    final amtStr = e == null
        ? ''
        : (e.amount.truncateToDouble() == e.amount
            ? e.amount.toInt().toString()
            : e.amount.toStringAsFixed(2));
    _amountController = TextEditingController(text: amtStr);
    _selectedDate = e?.date ?? DateTime.now();

    // Smart defaults based on Debit vs Credit
    _applyDebitCreditDefaults();

    final userId = AuthService.instance.currentUser?.id ?? '';
    final cachedGroups = GroupService.instance
        .getCachedUserGroups(userId)
        .where((g) => !g.isArchivedFor(userId))
        .toList();
    if (cachedGroups.isNotEmpty) {
      _selectedGroupId = cachedGroups.first.id;
      _loadGroupTransactions(cachedGroups.first.id);
    } else if (userId.isNotEmpty) {
      GroupService.instance.getUserGroupsOnce(userId).then((fetched) {
        if (!mounted) return;
        final active = fetched.where((g) => !g.isArchivedFor(userId)).toList();
        if (active.isNotEmpty) {
          setState(() => _selectedGroupId = active.first.id);
          _loadGroupTransactions(active.first.id);
        }
      });
    }

    final cachedPersons = UdhaarService.instance.getCachedPersons(userId);
    if (cachedPersons.isNotEmpty) {
      _selectedPersonId = cachedPersons.first.id;
    } else if (userId.isNotEmpty) {
      UdhaarService.instance.getPersonsOnce(userId);
    }

    final cachedSplitwise =
        SplitwiseService.instance.getCachedGroups(userId, status: 'active');
    if (cachedSplitwise.isEmpty && userId.isNotEmpty) {
      SplitwiseService.instance.getGroupsOnce(userId, status: 'active');
    }
    if (cachedSplitwise.isNotEmpty) {
      _initSplitwiseSelection(cachedSplitwise.first);
    }
  }

  void _applyDebitCreditDefaults() {
    _groupTxType = _isDebit ? 'expense' : 'withdrawal';
    _udhaarType = _isDebit ? '+' : '-';
  }

  void _initSplitwiseSelection(SplitwiseGroupModel group) {
    _selectedSplitwiseId = group.id;
    final userName = AuthService.instance.currentUser?.name.trim() ?? 'You';
    _splitwisePaidBy = group.members.contains(userName)
        ? userName
        : (group.members.isNotEmpty ? group.members.first : userName);
    _splitwiseInvolved
      ..clear()
      ..addAll(group.members);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _receivedFromController.dispose();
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
      if (mounted && _selectedGroupId == groupId) {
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

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _showQuickAddPersonDialog(String userId) async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Udhaar Person'),
        content: SuggestionFieldWrapper(
          controller: controller,
          suggestionsProvider: SuggestionService.instance.getNameSuggestions,
          child: TextField(
            controller: controller,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Person Name',
              hintText: 'e.g. Rahul, Aman',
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
      final created = await UdhaarService.instance.addPerson(
        userId: userId,
        name: name,
      );
      if (mounted) {
        setState(() => _selectedPersonId = created.id);
      }
    }
  }

  Future<void> _handleConfirm(
    List<GroupModel> groups,
    List<UdhaarPersonModel> persons,
    List<SplitwiseGroupModel> splitwiseGroups,
  ) async {
    final user = AuthService.instance.currentUser;
    if (user == null) return;

    final amount = double.tryParse(_amountController.text.trim());
    if (amount == null || amount <= 0) {
      _showError('Please enter a valid positive amount');
      return;
    }

    final title = _titleController.text.trim();

    setState(() => _isSaving = true);

    try {
      String summaryMsg = '';

      switch (_destination) {
        case _SettleDestination.group:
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
              _showError('Select an existing entry to add received money');
              setState(() => _isSaving = false);
              return;
            }
            final receivedFrom = _receivedFromController.text.trim();
            final updatedEntries = [
              ...targetTx.receivedEntries,
              ReceivedEntry(
                id: 'rec_${DateTime.now().microsecondsSinceEpoch}',
                fromName: receivedFrom,
                amount: amount,
                date: _selectedDate,
              ),
            ];
            await ExpenseService.instance.updateTransactionReceivedEntries(
              groupId: groupId,
              monthId: monthId,
              transaction: targetTx,
              receivedEntries: updatedEntries,
            );
            summaryMsg =
                'Added ${TransactionModel.formatCurrencyValue(amount)} received back on "${targetTx.name}" in ${group.name}';
          } else {
            await ExpenseService.instance.addTransaction(
              groupId: groupId,
              monthId: monthId,
              name: title,
              amount: amount,
              type: _groupTxType,
              date: _selectedDate,
              createdBy: user.id,
            );
            summaryMsg = title.isNotEmpty
                ? 'Added "$title" to ${group.name}'
                : 'Added ${TransactionModel.formatCurrencyValue(amount)} to ${group.name}';
          }
          break;

        case _SettleDestination.udhaar:
          final personId = _selectedPersonId ?? (persons.isNotEmpty ? persons.first.id : null);
          if (personId == null) {
            _showError('Please add or select a person in Udhaar');
            setState(() => _isSaving = false);
            return;
          }
          final person = persons.firstWhere((p) => p.id == personId, orElse: () => persons.first);
          await UdhaarService.instance.addTransaction(
            userId: user.id,
            personId: personId,
            type: _udhaarType,
            amount: amount,
            note: title,
            date: _selectedDate,
          );
          summaryMsg = 'Added to Udhaar (${person.name})';
          break;

        case _SettleDestination.splitwise:
          final swId = _selectedSplitwiseId ??
              (splitwiseGroups.isNotEmpty ? splitwiseGroups.first.id : null);
          if (swId == null) {
            _showError('Create an active Splitwise group first');
            setState(() => _isSaving = false);
            return;
          }
          final swGroup = splitwiseGroups.firstWhere(
            (g) => g.id == swId,
            orElse: () => splitwiseGroups.first,
          );
          final paidBy = (_splitwisePaidBy?.trim().isNotEmpty == true)
              ? _splitwisePaidBy!.trim()
              : (user.name.isNotEmpty ? user.name : 'You');
          final validMembers =
              swGroup.members.isNotEmpty ? swGroup.members : [paidBy];
          final involved = validMembers
              .where((m) => _splitwiseInvolved.contains(m))
              .toList();
          if (involved.isEmpty) {
            _showError('Select at least one person involved');
            setState(() => _isSaving = false);
            return;
          }
          await SplitwiseService.instance.addExpense(
            userId: user.id,
            groupId: swId,
            description: title,
            amount: amount,
            paidBy: paidBy,
            involvedMembers: involved,
            date: _selectedDate,
          );
          summaryMsg = 'Added to Splitwise (${swGroup.name})';
          break;
      }

      if (widget.entry != null) {
        await SmsService.instance.markSettled(
          userId: user.id,
          entryId: widget.entry!.id,
          entry: widget.entry,
        );
      }

      if (mounted) {
        Navigator.pop(context, summaryMsg);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        _showError('Failed to save: $e');
      }
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final userId = AuthService.instance.currentUser?.id ?? '';
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return StreamBuilder<List<GroupModel>>(
      stream: GroupService.instance.streamUserGroups(userId),
      initialData: GroupService.instance.getCachedUserGroups(userId),
      builder: (context, groupSnap) {
        final allGroups = groupSnap.data ?? [];
        final activeGroups = allGroups.where((g) => !g.isArchivedFor(userId)).toList();
        final groups = activeGroups.isNotEmpty ? activeGroups : allGroups;
        if (_selectedGroupId == null && groups.isNotEmpty) {
          _selectedGroupId = groups.first.id;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _selectedGroupId != null && _groupActiveMonthId == null) {
              _loadGroupTransactions(_selectedGroupId!);
            }
          });
        }

        return StreamBuilder<List<UdhaarPersonModel>>(
          stream: UdhaarService.instance.streamPersons(userId),
          initialData: UdhaarService.instance.getCachedPersons(userId),
          builder: (context, udhaarSnap) {
            final persons = udhaarSnap.data ?? [];
            if (_selectedPersonId == null && persons.isNotEmpty) {
              _selectedPersonId = persons.first.id;
            }

            return StreamBuilder<List<SplitwiseGroupModel>>(
              stream: SplitwiseService.instance.streamGroups(userId, status: 'active'),
              initialData: SplitwiseService.instance.getCachedGroups(userId, status: 'active'),
              builder: (context, swSnap) {
                final splitwiseGroups = swSnap.data ?? [];
                if (_selectedSplitwiseId == null && splitwiseGroups.isNotEmpty) {
                  _initSplitwiseSelection(splitwiseGroups.first);
                }

                return SafeArea(
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: 20.0,
                      right: 20.0,
                      top: 18.0,
                      bottom: bottomInset + 18.0,
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Header
                          Row(
                            children: [
                              if (widget.entry != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 3.0),
                                  decoration: BoxDecoration(
                                    color: _isDebit
                                        ? context.negativeBg
                                        : context.positiveBg,
                                    borderRadius: BorderRadius.circular(4.0),
                                  ),
                                  child: Text(
                                    _isDebit ? 'DEBIT' : 'CREDIT',
                                    style: TextStyle(
                                      fontSize: 11.0,
                                      fontWeight: FontWeight.w700,
                                      color: _isDebit
                                          ? context.negativeText
                                          : context.positiveText,
                                    ),
                                  ),
                                )
                              else ...[
                                _buildTypeBadgeChip(
                                  key: const Key('manual_debit_chip'),
                                  label: 'DEBIT',
                                  selected: _isDebit,
                                  bg: context.negativeBg,
                                  fg: context.negativeText,
                                  onTap: () => setState(() {
                                    _isDebit = true;
                                    _applyDebitCreditDefaults();
                                  }),
                                ),
                                const SizedBox(width: 6.0),
                                _buildTypeBadgeChip(
                                  key: const Key('manual_credit_chip'),
                                  label: 'CREDIT',
                                  selected: !_isDebit,
                                  bg: context.positiveBg,
                                  fg: context.positiveText,
                                  onTap: () => setState(() {
                                    _isDebit = false;
                                    _applyDebitCreditDefaults();
                                  }),
                                ),
                              ],
                              const SizedBox(width: 8.0),
                              Expanded(
                                child: Text(
                                  'Add Entry to App',
                                  style: TextStyle(
                                    fontSize: 17.0,
                                    fontWeight: FontWeight.w700,
                                    color: context.textPrimary,
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close, size: 20),
                                onPressed: () => Navigator.pop(context),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8.0),

                          // Destination Tabs
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                _buildDestChip(_SettleDestination.group, 'Group', Icons.group_outlined),
                                const SizedBox(width: 8.0),
                                _buildDestChip(_SettleDestination.udhaar, 'Udhaar', Icons.menu_book_outlined),
                                const SizedBox(width: 8.0),
                                _buildDestChip(_SettleDestination.splitwise, 'Splitwise', Icons.call_split_rounded),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16.0),

                          // Amount & Title (unless attaching as received back on an existing group entry)
                          if (!(_destination == _SettleDestination.group && _groupAttachAsReceived)) ...[
                            SuggestionFieldWrapper(
                              controller: _titleController,
                              suggestionsProvider: SuggestionService.instance.getDescriptionSuggestions,
                              child: TextField(
                                key: const Key('settle_sms_title_input'),
                                controller: _titleController,
                                textCapitalization: TextCapitalization.sentences,
                                decoration: const InputDecoration(
                                  labelText: 'Description / Note',
                                  hintText: 'Leave empty or enter a note',
                                ),
                              ),
                            ),
                            const SizedBox(height: 12.0),
                          ],

                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  key: const Key('settle_sms_amount_input'),
                                  controller: _amountController,
                                  autofocus: widget.entry == null,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  decoration: const InputDecoration(
                                    labelText: 'Amount (₹)',
                                    prefixText: '₹ ',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10.0),
                              InkWell(
                                onTap: _pickDate,
                                borderRadius: BorderRadius.circular(4.0),
                                child: Container(
                                  height: 48.0,
                                  padding: const EdgeInsets.symmetric(horizontal: 12.0),
                                  decoration: BoxDecoration(
                                    color: context.bgPage,
                                    border: Border.all(color: context.borderStrong),
                                    borderRadius: BorderRadius.circular(4.0),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.calendar_today_outlined, size: 16),
                                      const SizedBox(width: 6.0),
                                      Text(
                                        DateFormat('d MMM').format(_selectedDate),
                                        style: const TextStyle(
                                          fontSize: 13.0,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16.0),

                          // Destination-specific fields
                          if (_destination == _SettleDestination.group)
                            _buildGroupSection(groups),
                          if (_destination == _SettleDestination.udhaar)
                            _buildUdhaarSection(userId, persons),
                          if (_destination == _SettleDestination.splitwise)
                            _buildSplitwiseSection(splitwiseGroups),

                          const SizedBox(height: 20.0),
                          SizedBox(
                            height: 48.0,
                            child: ElevatedButton(
                              key: const Key('confirm_settle_sms_btn'),
                              onPressed: _isSaving
                                  ? null
                                  : () => _handleConfirm(groups, persons, splitwiseGroups),
                              child: _isSaving
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                    )
                                  : Text(
                                      widget.entry != null
                                          ? 'Add & Mark Settled'
                                          : 'Add to App',
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildTypeBadgeChip({
    required Key key,
    required String label,
    required bool selected,
    required Color bg,
    required Color fg,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(4.0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
        decoration: BoxDecoration(
          color: selected ? bg : context.bgSubtle,
          borderRadius: BorderRadius.circular(4.0),
          border: Border.all(
            color: selected ? fg.withValues(alpha: 0.45) : context.borderSubtle,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.0,
            fontWeight: FontWeight.w700,
            color: selected ? fg : context.textMuted,
          ),
        ),
      ),
    );
  }

  Widget _buildDestChip(_SettleDestination dest, String label, IconData icon) {
    final selected = _destination == dest;
    return ChoiceChip(
      selected: selected,
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 16,
            color: selected ? context.accentOnPrimary : context.textPrimary,
          ),
          const SizedBox(width: 6.0),
          Text(label),
        ],
      ),
      selectedColor: context.accentPrimary,
      backgroundColor: context.bgSubtle,
      labelStyle: TextStyle(
        fontSize: 13.0,
        fontWeight: FontWeight.w600,
        color: selected ? context.accentOnPrimary : context.textPrimary,
      ),
      onSelected: (_) => setState(() => _destination = dest),
    );
  }

  Widget _buildGroupSection(List<GroupModel> groups) {
    if (groups.isEmpty) {
      return const Text(
        'No groups found. Create or join a group on the main screen first.',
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
          initialValue: currentGroupId,
          decoration: const InputDecoration(labelText: 'Select Group'),
          items: groups
              .map((g) => DropdownMenuItem(value: g.id, child: Text(g.name)))
              .toList(),
          onChanged: (val) {
            if (val != null) {
              setState(() => _selectedGroupId = val);
              _loadGroupTransactions(val);
            }
          },
        ),
        const SizedBox(height: 12.0),
        Row(
          children: [
            Expanded(
              child: _buildToggleBtn(
                label: 'New Entry',
                selected: !_groupAttachAsReceived,
                onTap: () => setState(() => _groupAttachAsReceived = false),
              ),
            ),
            const SizedBox(width: 8.0),
            Expanded(
              child: _buildToggleBtn(
                label: 'Received on Entry',
                selected: _groupAttachAsReceived,
                onTap: () => setState(() => _groupAttachAsReceived = true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12.0),
        if (!_groupAttachAsReceived)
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
          )
        else if (_loadingGroupTxs)
          const Padding(
            padding: EdgeInsets.all(12.0),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          )
        else if (_groupTransactions.isEmpty)
          Text(
            'No entries in this group\'s active list yet.',
            style: TextStyle(fontSize: 13.0, color: Colors.grey.shade600),
          )
        else ...[
          DropdownButtonFormField<String>(
            initialValue: _groupTransactions.any((t) => t.id == _selectedTargetTxId)
                ? _selectedTargetTxId
                : _groupTransactions.first.id,
            decoration: const InputDecoration(labelText: 'Select Entry to Credit Back'),
            items: _groupTransactions
                .map(
                  (t) => DropdownMenuItem(
                    value: t.id,
                    child: Text(
                      '${t.name} (${t.formattedSpendAmount})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
            onChanged: (val) => setState(() => _selectedTargetTxId = val),
          ),
          const SizedBox(height: 12.0),
          SuggestionFieldWrapper(
            controller: _receivedFromController,
            suggestionsProvider: SuggestionService.instance.getNameSuggestions,
            child: TextField(
              key: const Key('settle_sms_received_from_input'),
              controller: _receivedFromController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Received From (Name)',
                hintText: 'e.g. Rahul, Rubal',
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildUdhaarSection(String userId, List<UdhaarPersonModel> persons) {
    final currentPersonId = persons.any((p) => p.id == _selectedPersonId)
        ? _selectedPersonId
        : (persons.isNotEmpty ? persons.first.id : null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                key: ValueKey('sms_udhaar_dd_${currentPersonId ?? 'none'}_${persons.length}'),
                initialValue: currentPersonId,
                isExpanded: true,
                hint: const Text('Select'),
                disabledHint: const Text('Select'),
                decoration: const InputDecoration(labelText: 'Select Person'),
                items: persons
                    .map(
                      (p) => DropdownMenuItem(
                        value: p.id,
                        child: Text(p.name, overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
                onChanged: persons.isEmpty
                    ? null
                    : (val) => setState(() => _selectedPersonId = val),
              ),
            ),
            const SizedBox(width: 8.0),
            OutlinedButton.icon(
              onPressed: () => _showQuickAddPersonDialog(userId),
              icon: const Icon(Icons.person_add_alt_1_outlined, size: 16),
              label: const Text('New'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
            ),
          ],
        ),
        const SizedBox(height: 12.0),
        Row(
          children: [
            Expanded(
              child: _buildToggleBtn(
                label: 'Given (+)',
                selected: _udhaarType == '+',
                activeColor: const Color(0xFF16A34A),
                onTap: () => setState(() => _udhaarType = '+'),
              ),
            ),
            const SizedBox(width: 8.0),
            Expanded(
              child: _buildToggleBtn(
                label: 'Received / Taken (-)',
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

  Widget _buildSplitwiseSection(List<SplitwiseGroupModel> splitwiseGroups) {
    if (splitwiseGroups.isEmpty) {
      return const Text(
        'No active Splitwise parties found. Create one in Splitwise first.',
        style: TextStyle(fontSize: 13.0, color: Color(0xFFDC2626)),
      );
    }

    final currentGroup = splitwiseGroups.firstWhere(
      (g) => g.id == _selectedSplitwiseId,
      orElse: () => splitwiseGroups.first,
    );

    final members = currentGroup.members.isNotEmpty
        ? currentGroup.members
        : [AuthService.instance.currentUser?.name ?? 'You'];

    final paidBy = members.contains(_splitwisePaidBy)
        ? _splitwisePaidBy!
        : members.first;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          initialValue: currentGroup.id,
          decoration: const InputDecoration(labelText: 'Select Splitwise Party'),
          items: splitwiseGroups
              .map((g) => DropdownMenuItem(value: g.id, child: Text(g.name)))
              .toList(),
          onChanged: (val) {
            if (val != null) {
              final picked = splitwiseGroups.firstWhere((g) => g.id == val);
              setState(() => _initSplitwiseSelection(picked));
            }
          },
        ),
        const SizedBox(height: 12.0),
        DropdownButtonFormField<String>(
          initialValue: paidBy,
          decoration: const InputDecoration(labelText: 'Paid By'),
          items: members
              .map((m) => DropdownMenuItem(value: m, child: Text(m)))
              .toList(),
          onChanged: (val) => setState(() => _splitwisePaidBy = val),
        ),
        const SizedBox(height: 12.0),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Who Involved',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: context.textSecondary,
              ),
            ),
            TextButton(
              key: const Key('splitwise_involved_toggle_all'),
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 28),
                padding: const EdgeInsets.symmetric(horizontal: 6.0),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () {
                setState(() {
                  final allSelected =
                      members.every((m) => _splitwiseInvolved.contains(m));
                  if (allSelected) {
                    _splitwiseInvolved.clear();
                  } else {
                    _splitwiseInvolved
                      ..clear()
                      ..addAll(members);
                  }
                });
              },
              child: Text(
                members.every((m) => _splitwiseInvolved.contains(m))
                    ? 'Unselect All'
                    : 'Select All',
                style: const TextStyle(fontSize: 12.0),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4.0),
        Wrap(
          spacing: 8.0,
          runSpacing: 6.0,
          children: members.map((member) {
            final isSelected = _splitwiseInvolved.contains(member);
            return FilterChip(
              key: Key('splitwise_involved_chip_$member'),
              label: Text(member),
              selected: isSelected,
              selectedColor: context.accentPrimary,
              backgroundColor: context.bgSubtle,
              checkmarkColor: context.accentOnPrimary,
              labelStyle: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: isSelected
                    ? context.accentOnPrimary
                    : context.textPrimary,
              ),
              side: BorderSide(
                color: isSelected
                    ? context.accentPrimary
                    : context.borderStrong,
              ),
              onSelected: (selected) {
                setState(() {
                  if (selected) {
                    _splitwiseInvolved.add(member);
                  } else {
                    _splitwiseInvolved.remove(member);
                  }
                });
              },
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildToggleBtn({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    Color? activeColor,
  }) {
    final effectiveActive = activeColor ?? context.accentPrimary;
    final fgSelected =
        activeColor == null ? context.accentOnPrimary : Colors.white;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4.0),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11.0, horizontal: 8.0),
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
            style: TextStyle(
              fontSize: 13.0,
              fontWeight: FontWeight.w700,
              color: selected ? fgSelected : context.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

