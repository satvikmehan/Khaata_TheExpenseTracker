import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/transaction_summary_model.dart';
import '../../services/auth_service.dart';
import '../../services/transaction_summary_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/empty_state.dart';
import 'transaction_summary_entry_sheet.dart';
import 'transfer_from_groups_sheet.dart';

class TransactionSummaryScreen extends StatefulWidget {
  final DateTime? referenceNow; // Optional override for deterministic testing

  const TransactionSummaryScreen({super.key, this.referenceNow});

  @override
  State<TransactionSummaryScreen> createState() =>
      _TransactionSummaryScreenState();
}

class _TransactionSummaryScreenState extends State<TransactionSummaryScreen> {
  SummaryPeriod _selectedPeriod = SummaryPeriod.week;
  DateTime? _selectedWeekStart;
  DateTime? _selectedMonthStart;
  int? _selectedYear;
  String? _selectedCategoryId; // null => All categories

  DateTime get _now => widget.referenceNow ?? DateTime.now();

  DateTime get _activeWeekStart =>
      _selectedWeekStart ?? TransactionSummaryService.startOfWeek(_now);

  DateTime get _activeMonthStart =>
      _selectedMonthStart ?? DateTime(_now.year, _now.month, 1);

  int get _activeYear => _selectedYear ?? _now.year;

  bool get _isViewingCurrentPeriod {
    switch (_selectedPeriod) {
      case SummaryPeriod.week:
        return _activeWeekStart == TransactionSummaryService.startOfWeek(_now);
      case SummaryPeriod.month:
        return _activeMonthStart.year == _now.year &&
            _activeMonthStart.month == _now.month;
      case SummaryPeriod.year:
        return _activeYear == _now.year;
      case SummaryPeriod.lifetime:
        return true;
    }
  }

  DateTime get _activeReferenceDate {
    switch (_selectedPeriod) {
      case SummaryPeriod.week:
        return _activeWeekStart;
      case SummaryPeriod.month:
        return _activeMonthStart;
      case SummaryPeriod.year:
        return DateTime(_activeYear, 1, 1);
      case SummaryPeriod.lifetime:
        return _now;
    }
  }

  void _cyclePeriod() {
    setState(() {
      switch (_selectedPeriod) {
        case SummaryPeriod.week:
          _selectedPeriod = SummaryPeriod.month;
          break;
        case SummaryPeriod.month:
          _selectedPeriod = SummaryPeriod.year;
          break;
        case SummaryPeriod.year:
          _selectedPeriod = SummaryPeriod.lifetime;
          break;
        case SummaryPeriod.lifetime:
          _selectedPeriod = SummaryPeriod.week;
          break;
      }
      _selectedCategoryId = null;
    });
  }

  void _stepPeriod(int delta) {
    if (_selectedPeriod == SummaryPeriod.lifetime) return;
    setState(() {
      switch (_selectedPeriod) {
        case SummaryPeriod.week:
          final currentStart = TransactionSummaryService.startOfWeek(_now);
          final next = _activeWeekStart.add(Duration(days: 7 * delta));
          if (!next.isAfter(currentStart)) {
            _selectedWeekStart = next == currentStart ? null : next;
          }
          break;
        case SummaryPeriod.month:
          final currentMonth = DateTime(_now.year, _now.month, 1);
          final next = DateTime(
            _activeMonthStart.year,
            _activeMonthStart.month + delta,
            1,
          );
          if (!next.isAfter(currentMonth)) {
            _selectedMonthStart = next == currentMonth ? null : next;
          }
          break;
        case SummaryPeriod.year:
          final next = _activeYear + delta;
          if (next <= _now.year && next >= 2000) {
            _selectedYear = next == _now.year ? null : next;
          }
          break;
        case SummaryPeriod.lifetime:
          break;
      }
      _selectedCategoryId = null;
    });
  }

  String _cycleButtonLabel() {
    switch (_selectedPeriod) {
      case SummaryPeriod.week:
        return 'Week';
      case SummaryPeriod.month:
        return 'Month';
      case SummaryPeriod.year:
        return 'Year';
      case SummaryPeriod.lifetime:
        return 'Lifetime';
    }
  }

  String _heroHeading() {
    switch (_selectedPeriod) {
      case SummaryPeriod.week:
        return _isViewingCurrentPeriod ? 'THIS WEEK' : 'PAST WEEK';
      case SummaryPeriod.month:
        return _isViewingCurrentPeriod ? 'THIS MONTH' : 'PAST MONTH';
      case SummaryPeriod.year:
        return _isViewingCurrentPeriod ? 'THIS YEAR' : 'PAST YEAR';
      case SummaryPeriod.lifetime:
        return 'LIFETIME';
    }
  }

  String _heroRangeLabel() {
    switch (_selectedPeriod) {
      case SummaryPeriod.week:
        final ws = _activeWeekStart;
        final we = ws.add(const Duration(days: 6));
        return '${DateFormat('d MMM').format(ws)} – ${DateFormat('d MMM yyyy').format(we)}';
      case SummaryPeriod.month:
        return DateFormat('MMMM yyyy').format(_activeMonthStart);
      case SummaryPeriod.year:
        return '$_activeYear';
      case SummaryPeriod.lifetime:
        return 'All Time';
    }
  }

  Future<void> _openPastPeriodPicker(
    List<SummaryTransactionModel> allEntries,
  ) async {
    if (_selectedPeriod == SummaryPeriod.lifetime) return;

    final List<PeriodOption> options;
    final String sheetTitle;
    switch (_selectedPeriod) {
      case SummaryPeriod.week:
        options = TransactionSummaryService.buildWeeklyOptions(
          allEntries,
          referenceNow: _now,
        );
        sheetTitle = 'Select Week';
        break;
      case SummaryPeriod.month:
        options = TransactionSummaryService.buildMonthlyOptions(
          allEntries,
          referenceNow: _now,
        );
        sheetTitle = 'Select Month';
        break;
      case SummaryPeriod.year:
        options = TransactionSummaryService.buildYearlyOptions(
          allEntries,
          referenceNow: _now,
        );
        sheetTitle = 'Select Year';
        break;
      case SummaryPeriod.lifetime:
        return;
    }

    final picked = await showModalBottomSheet<PeriodOption>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16.0)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.65,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20.0, 16.0, 12.0, 8.0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          sheetTitle,
                          style: TextStyle(
                            fontSize: 17.0,
                            fontWeight: FontWeight.w800,
                            color: ctx.textPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(16.0),
                    itemCount: options.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8.0),
                    itemBuilder: (itemCtx, index) {
                      final opt = options[index];
                      bool selected = false;
                      if (_selectedPeriod == SummaryPeriod.week) {
                        selected = opt.anchorDate == _activeWeekStart;
                      } else if (_selectedPeriod == SummaryPeriod.month) {
                        selected =
                            opt.anchorDate.year == _activeMonthStart.year &&
                                opt.anchorDate.month == _activeMonthStart.month;
                      } else if (_selectedPeriod == SummaryPeriod.year) {
                        selected = opt.anchorDate.year == _activeYear;
                      }

                      return InkWell(
                        key: Key('past_period_option_$index'),
                        borderRadius: BorderRadius.circular(10.0),
                        onTap: () => Navigator.pop(ctx, opt),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14.0,
                            vertical: 12.0,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? ctx.accentPrimary
                                : ctx.bgPage,
                            borderRadius: BorderRadius.circular(10.0),
                            border: Border.all(
                              color: selected
                                  ? ctx.accentPrimary
                                  : ctx.borderSubtle,
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      opt.title,
                                      style: TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                        color: selected
                                            ? ctx.accentOnPrimary
                                            : ctx.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      opt.subtitle,
                                      style: TextStyle(
                                        fontSize: 12.0,
                                        color: selected
                                            ? ctx.accentOnPrimary
                                                .withValues(alpha: 0.75)
                                            : ctx.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                SummaryTransactionModel.formatCurrencyValue(
                                  opt.total,
                                ),
                                style: TextStyle(
                                  fontSize: 15.0,
                                  fontWeight: FontWeight.w800,
                                  color: selected
                                      ? ctx.accentOnPrimary
                                      : ctx.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (picked != null && mounted) {
      setState(() {
        switch (_selectedPeriod) {
          case SummaryPeriod.week:
            final current = TransactionSummaryService.startOfWeek(_now);
            _selectedWeekStart =
                picked.anchorDate == current ? null : picked.anchorDate;
            break;
          case SummaryPeriod.month:
            final current = DateTime(_now.year, _now.month, 1);
            _selectedMonthStart =
                picked.anchorDate == current ? null : picked.anchorDate;
            break;
          case SummaryPeriod.year:
            _selectedYear =
                picked.anchorDate.year == _now.year ? null : picked.anchorDate.year;
            break;
          case SummaryPeriod.lifetime:
            break;
        }
        _selectedCategoryId = null;
      });
    }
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
        title: const Text('Transaction Summary'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12.0),
            child: InkWell(
              key: const Key('summary_cycle_period_btn'),
              borderRadius: BorderRadius.circular(20.0),
              onTap: _cyclePeriod,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12.0,
                  vertical: 6.0,
                ),
                decoration: BoxDecoration(
                  color: context.accentPrimary,
                  borderRadius: BorderRadius.circular(20.0),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _cycleButtonLabel(),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: context.accentOnPrimary,
                      ),
                    ),
                    const SizedBox(width: 4.0),
                    Icon(
                      Icons.swap_horiz_rounded,
                      size: 16,
                      color: context.accentOnPrimary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      body: StreamBuilder<List<SummaryTransactionModel>>(
        stream:
            TransactionSummaryService.instance.streamTransactions(currentUser.id),
        initialData: TransactionSummaryService.instance
            .getCachedTransactions(currentUser.id),
        builder: (context, snapshot) {
          final allEntries = snapshot.data ?? [];
          final periodEntries = TransactionSummaryService.filterByPeriod(
            allEntries,
            _selectedPeriod,
            referenceNow: _activeReferenceDate,
          );
          final filteredEntries = _selectedCategoryId == null
              ? periodEntries
              : periodEntries
                  .where((e) => e.categoryId == _selectedCategoryId)
                  .toList();
          final displayedTotal =
              TransactionSummaryService.sumSignedAmount(filteredEntries);
          final selectedCategory = _selectedCategoryId == null
              ? null
              : TransactionCategory.byId(_selectedCategoryId!);

          final breakdown =
              TransactionSummaryService.buildCategoryBreakdown(periodEntries);

          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16.0, 14.0, 16.0, 16.0),
                  children: [
                    // Single Active Hero Summary Card (This Week -> Month -> Year -> Lifetime)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16.0,
                        vertical: 16.0,
                      ),
                      decoration: BoxDecoration(
                        color: context.bgSurface,
                        borderRadius: BorderRadius.circular(12.0),
                        border: Border.all(color: context.borderSubtle),
                      ),
                      child: Column(
                        children: [
                          Text(
                            selectedCategory == null
                                ? _heroHeading()
                                : '${_heroHeading()} • ${selectedCategory.label.toUpperCase()}',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.0,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.0,
                              color: context.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 8.0),
                          Text(
                            SummaryTransactionModel.formatCurrencyValue(
                              displayedTotal,
                            ),
                            key: const Key('summary_active_total_text'),
                            style: TextStyle(
                              fontSize: 34.0,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                              color: context.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 10.0),
                          if (_selectedPeriod != SummaryPeriod.lifetime)
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                IconButton(
                                  key: const Key('summary_prev_period_btn'),
                                  tooltip: 'Previous',
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(
                                    Icons.chevron_left_rounded,
                                    color: context.textPrimary,
                                  ),
                                  onPressed: () => _stepPeriod(-1),
                                ),
                                Flexible(
                                  child: InkWell(
                                    key: const Key(
                                      'summary_past_period_picker_btn',
                                    ),
                                    borderRadius: BorderRadius.circular(20.0),
                                    onTap: () =>
                                        _openPastPeriodPicker(allEntries),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12.0,
                                        vertical: 6.0,
                                      ),
                                      decoration: BoxDecoration(
                                        color: context.bgSubtle,
                                        borderRadius:
                                            BorderRadius.circular(20.0),
                                        border: Border.all(
                                          color: context.borderSubtle,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.calendar_today_outlined,
                                            size: 13.5,
                                            color: context.textSecondary,
                                          ),
                                          const SizedBox(width: 6.0),
                                          Flexible(
                                            child: Text(
                                              _heroRangeLabel(),
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w700,
                                                color: context.textPrimary,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 2.0),
                                          Icon(
                                            Icons.arrow_drop_down_rounded,
                                            size: 18,
                                            color: context.textSecondary,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  key: const Key('summary_next_period_btn'),
                                  tooltip: 'Next',
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(
                                    Icons.chevron_right_rounded,
                                    color: _isViewingCurrentPeriod
                                        ? context.textMuted
                                            .withValues(alpha: 0.4)
                                        : context.textPrimary,
                                  ),
                                  onPressed: _isViewingCurrentPeriod
                                      ? null
                                      : () => _stepPeriod(1),
                                ),
                              ],
                            )
                          else
                            Text(
                              'All Time • ${periodEntries.length} ${periodEntries.length == 1 ? 'entry' : 'entries'}',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: context.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),

                    // Category Breakdown Section
                    if (breakdown.isNotEmpty) ...[
                      const SizedBox(height: 16.0),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Categories',
                            style: TextStyle(
                              fontSize: 14.0,
                              fontWeight: FontWeight.w800,
                              color: context.textPrimary,
                            ),
                          ),
                          if (_selectedCategoryId != null)
                            GestureDetector(
                              onTap: () =>
                                  setState(() => _selectedCategoryId = null),
                              child: Text(
                                'Show All',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: context.textSecondary,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8.0),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(right: 8.0),
                              child: ChoiceChip(
                                key: const Key('summary_cat_filter_all'),
                                label: const Text('All'),
                                selected: _selectedCategoryId == null,
                                selectedColor: context.accentPrimary,
                                backgroundColor: context.bgSurface,
                                labelStyle: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: _selectedCategoryId == null
                                      ? context.accentOnPrimary
                                      : context.textPrimary,
                                ),
                                onSelected: (_) =>
                                    setState(() => _selectedCategoryId = null),
                              ),
                            ),
                            ...breakdown.map((item) {
                              final selected =
                                  _selectedCategoryId == item.category.id;
                              return Padding(
                                padding: const EdgeInsets.only(right: 8.0),
                                child: ChoiceChip(
                                  key: Key(
                                    'summary_cat_filter_${item.category.id}',
                                  ),
                                  avatar: Icon(
                                    item.category.icon,
                                    size: 16,
                                    color: selected
                                        ? context.accentOnPrimary
                                        : item.category.color,
                                  ),
                                  label: Text(
                                    '${item.category.label} (${SummaryTransactionModel.formatCurrencyValue(item.total)})',
                                  ),
                                  selected: selected,
                                  selectedColor: context.accentPrimary,
                                  backgroundColor: context.bgSurface,
                                  labelStyle: TextStyle(
                                    fontSize: 12.0,
                                    fontWeight: FontWeight.w600,
                                    color: selected
                                        ? context.accentOnPrimary
                                        : context.textPrimary,
                                  ),
                                  onSelected: (_) => setState(() {
                                    _selectedCategoryId =
                                        selected ? null : item.category.id;
                                  }),
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 16.0),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Transactions (${filteredEntries.length})',
                          style: TextStyle(
                            fontSize: 14.0,
                            fontWeight: FontWeight.w800,
                            color: context.textPrimary,
                          ),
                        ),
                        Text(
                          _heroRangeLabel(),
                          style: TextStyle(
                            fontSize: 12.0,
                            fontWeight: FontWeight.w600,
                            color: context.textMuted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8.0),

                    if (filteredEntries.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 28.0),
                        child: EmptyState(
                          icon: Icons.pie_chart_outline_rounded,
                          title: 'No summary entries yet',
                          subtitle:
                              'Transfer completed entries from your Groups or tap + Add Entry below.',
                        ),
                      )
                    else
                      ...filteredEntries.map((entry) {
                        final cat = entry.category;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8.0),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10.0),
                            child: Dismissible(
                              key: Key('summary_dismiss_${entry.id}'),
                              direction: DismissDirection.endToStart,
                              confirmDismiss: (_) async {
                                return await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: const Text('Delete Summary Entry?'),
                                    content: Text(
                                      'Remove "${entry.title}" (${entry.formattedSignedAmount}) from Transaction Summary?',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, false),
                                        child: const Text('Cancel'),
                                      ),
                                      ElevatedButton(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor:
                                              const Color(0xFFDC2626),
                                          foregroundColor: Colors.white,
                                        ),
                                        onPressed: () =>
                                            Navigator.pop(ctx, true),
                                        child: const Text('Delete'),
                                      ),
                                    ],
                                  ),
                                );
                              },
                              onDismissed: (_) {
                                TransactionSummaryService.instance
                                    .deleteTransaction(
                                  userId: currentUser.id,
                                  transactionId: entry.id,
                                );
                              },
                              background: Container(
                                color: const Color(0xFFDC2626),
                                alignment: Alignment.centerRight,
                                padding: const EdgeInsets.only(right: 20.0),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Delete',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.0,
                                      ),
                                    ),
                                    SizedBox(width: 6.0),
                                    Icon(
                                      Icons.delete_outline,
                                      color: Colors.white,
                                      size: 20,
                                    ),
                                  ],
                                ),
                              ),
                              child: Container(
                                key: Key('summary_tx_card_${entry.id}'),
                                decoration: BoxDecoration(
                                  color: context.bgSurface,
                                  borderRadius: BorderRadius.circular(10.0),
                                  border:
                                      Border.all(color: context.borderSubtle),
                                ),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(10.0),
                                  onTap: () => showSummaryTransactionEntrySheet(
                                    context: context,
                                    userId: currentUser.id,
                                    existing: entry,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14.0,
                                      vertical: 12.0,
                                    ),
                                    child: Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 20,
                                          backgroundColor:
                                              cat.color.withValues(alpha: 0.14),
                                          child: Icon(
                                            cat.icon,
                                            size: 20,
                                            color: cat.color,
                                          ),
                                        ),
                                        const SizedBox(width: 12.0),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                entry.title,
                                                style: TextStyle(
                                                  fontSize: 15.0,
                                                  fontWeight: FontWeight.w700,
                                                  color: context.textPrimary,
                                                ),
                                              ),
                                              const SizedBox(height: 2.0),
                                              Text(
                                                [
                                                  cat.label,
                                                  DateFormat('d MMM yyyy')
                                                      .format(entry.date),
                                                  if (entry.sourceGroupName !=
                                                          null &&
                                                      entry.sourceGroupName!
                                                          .isNotEmpty)
                                                    entry.sourceGroupName!,
                                                ].join(' • '),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 12.0,
                                                  color: context.textSecondary,
                                                ),
                                              ),
                                              if (entry.note.isNotEmpty)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                    top: 2.0,
                                                  ),
                                                  child: Text(
                                                    entry.note,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      color: context.textMuted,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 10.0),
                                        Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          children: [
                                            Text(
                                              entry.formattedSignedAmount,
                                              style: TextStyle(
                                                fontSize: 15.5,
                                                fontWeight: FontWeight.w800,
                                                color: entry.isRefund
                                                    ? context.positiveText
                                                    : context.textPrimary,
                                              ),
                                            ),
                                            const SizedBox(height: 2.0),
                                            Icon(
                                              Icons.edit_outlined,
                                              size: 13.5,
                                              color: context.textMuted,
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                  ],
                ),
              ),

              // Bottom Action Bar: Transfer from Groups & Add Entry
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16.0,
                  vertical: 12.0,
                ),
                decoration: BoxDecoration(
                  color: context.bgSurface,
                  border: Border(
                    top: BorderSide(color: context.borderSubtle),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const Key('summary_from_groups_btn'),
                          onPressed: () => showTransferFromGroupsSheet(
                            context: context,
                            userId: currentUser.id,
                          ),
                          icon: const Icon(
                            Icons.drive_file_move_outlined,
                            size: 18,
                          ),
                          label: const Text('From Groups'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: context.textPrimary,
                            side: BorderSide(color: context.borderStrong),
                            minimumSize: const Size(0, 48),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12.0),
                      Expanded(
                        child: ElevatedButton.icon(
                          key: const Key('summary_add_manual_btn'),
                          onPressed: () => showSummaryTransactionEntrySheet(
                            context: context,
                            userId: currentUser.id,
                          ),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Add Entry'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: context.accentPrimary,
                            foregroundColor: context.accentOnPrimary,
                            minimumSize: const Size(0, 48),
                            elevation: 0,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
