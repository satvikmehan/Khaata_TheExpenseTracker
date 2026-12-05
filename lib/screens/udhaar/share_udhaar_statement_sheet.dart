import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import '../../theme/app_colors.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../models/udhaar_model.dart';
import '../../services/auth_service.dart';
import '../../services/udhaar_service.dart';

enum _UdhaarShareMode { text, image }

enum _UdhaarFilterMode { dateRange, lastN }

class ShareUdhaarStatementSheet extends StatefulWidget {
  final String? initialPersonId;

  const ShareUdhaarStatementSheet({
    super.key,
    this.initialPersonId,
  });

  @override
  State<ShareUdhaarStatementSheet> createState() => _ShareUdhaarStatementSheetState();
}

class _ShareUdhaarStatementSheetState extends State<ShareUdhaarStatementSheet> {
  static const String _allContactsKey = '__all_contacts__';

  final GlobalKey _pageSsKey = GlobalKey();
  late final TextEditingController _lastNController;
  late String _selectedScope;
  late DateTime _fromDate;
  late DateTime _tillDate;
  _UdhaarShareMode _shareMode = _UdhaarShareMode.text;
  _UdhaarFilterMode _filterMode = _UdhaarFilterMode.dateRange;
  int _lastNEntries = 25;
  int _currentPage = 0;

  bool _isLoading = true;
  bool _isSharingImage = false;
  List<UdhaarPersonModel> _persons = [];
  final Map<String, List<UdhaarTransactionModel>> _txByPersonId = {};

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _fromDate = DateTime(now.year, now.month, 1);
    _tillDate = DateTime(now.year, now.month, now.day);
    _selectedScope = widget.initialPersonId ?? _allContactsKey;
    _lastNController = TextEditingController(text: '$_lastNEntries');
    _loadData();
  }

  @override
  void dispose() {
    _lastNController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final userId = AuthService.instance.currentUser?.id;
    if (userId == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    final persons = await UdhaarService.instance.getPersonsOnce(userId);
    final entries = await Future.wait(
      persons.map((p) async {
        final txs = await UdhaarService.instance.getTransactionsOnce(userId, p.id);
        return MapEntry(p.id, txs);
      }),
    );

    DateTime? earliest;
    for (final entry in entries) {
      _txByPersonId[entry.key] = entry.value;
      for (final tx in entry.value) {
        final d = DateTime(tx.date.year, tx.date.month, tx.date.day);
        if (earliest == null || d.isBefore(earliest)) {
          earliest = d;
        }
      }
    }

    if (mounted) {
      setState(() {
        _persons = persons;
        if (earliest != null && earliest.isBefore(_fromDate)) {
          _fromDate = earliest;
        }
        if (_selectedScope != _allContactsKey &&
            !_persons.any((p) => p.id == _selectedScope)) {
          _selectedScope = _allContactsKey;
        }
        _isLoading = false;
      });
    }
  }

  String _formatNum(double amount) {
    final absAmt = amount.abs();
    return absAmt.truncateToDouble() == absAmt
        ? absAmt.toInt().toString()
        : absAmt.toStringAsFixed(2);
  }

  String _formatCurrency(double amount) {
    if (amount > 0.001) return '₹${_formatNum(amount)}';
    if (amount < -0.001) return '-₹${_formatNum(amount)}';
    return '₹0';
  }

  String _formatWithSign(double amount) {
    if (amount > 0.001) return '+₹${_formatNum(amount)}';
    if (amount < -0.001) return '-₹${_formatNum(amount)}';
    return '₹0';
  }

  ({Map<UdhaarPersonModel, List<UdhaarTransactionModel>> map, bool isSingle})
      _selectedPersonMap() {
    final selectedMap = <UdhaarPersonModel, List<UdhaarTransactionModel>>{};
    final isSingle = _selectedScope != _allContactsKey;

    if (_persons.isEmpty) {
      return (map: selectedMap, isSingle: isSingle);
    }

    if (isSingle) {
      final person = _persons.firstWhere(
        (p) => p.id == _selectedScope,
        orElse: () => _persons.first,
      );
      selectedMap[person] = _txByPersonId[person.id] ?? [];
    } else {
      for (final p in _persons) {
        selectedMap[p] = _txByPersonId[p.id] ?? [];
      }
    }
    return (map: selectedMap, isSingle: isSingle);
  }

  int _totalAvailableTxCount() {
    final selection = _selectedPersonMap();
    int total = 0;
    for (final list in selection.map.values) {
      total += list.length;
    }
    return total;
  }

  UdhaarPassbookStatement _buildPassbook() {
    final selection = _selectedPersonMap();
    return UdhaarService.buildPassbookStatement(
      personTransactions: selection.map,
      fromDate: _fromDate,
      tillDate: _tillDate,
      isSinglePerson: selection.isSingle,
      lastNEntries: _filterMode == _UdhaarFilterMode.lastN ? _lastNEntries : null,
      page: _currentPage,
      pageSize: UdhaarService.statementPageSize,
    );
  }

  String _buildPreviewText(UdhaarPassbookStatement st) {
    if (_persons.isEmpty) {
      return 'No Udhaar contacts or transactions found.';
    }

    final selection = _selectedPersonMap();
    return UdhaarService.buildReadableStatement(
      personTransactions: selection.map,
      fromDate: _fromDate,
      tillDate: _tillDate,
      isSinglePerson: selection.isSingle,
      lastNEntries: _filterMode == _UdhaarFilterMode.lastN ? _lastNEntries : null,
      page: st.currentPage,
      pageSize: UdhaarService.statementPageSize,
    );
  }

  void _applyLastN(int n) {
    final safeN = n < 1 ? 1 : n;
    setState(() {
      _lastNEntries = safeN;
      _currentPage = 0;
      if (_lastNController.text != '$safeN') {
        _lastNController.text = '$safeN';
      }
    });
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final initial = isFrom ? _fromDate : _tillDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2015),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() {
        _currentPage = 0;
        if (isFrom) {
          _fromDate = picked;
          if (_fromDate.isAfter(_tillDate)) {
            _tillDate = _fromDate;
          }
        } else {
          _tillDate = picked;
          if (_tillDate.isBefore(_fromDate)) {
            _fromDate = _tillDate;
          }
        }
      });
    }
  }

  Future<void> _shareText(String message) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await SharePlus.instance.share(ShareParams(text: message));
    } catch (e) {
      if (mounted) {
        messenger
          ..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text('Unable to share text: $e')));
      }
    }
  }

  Future<void> _shareWholePageImage() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isSharingImage = true);
    try {
      await WidgetsBinding.instance.endOfFrame;
      final boundary =
          _pageSsKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) {
        throw Exception('Could not render statement picture');
      }

      final image = await boundary.toImage(pixelRatio: 2.5);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final pngBytes = byteData?.buffer.asUint8List();
      if (pngBytes == null) {
        throw Exception('Could not encode PNG image');
      }

      final fileName =
          'khaata_udhaar_statement_${DateTime.now().millisecondsSinceEpoch}.png';

      XFile xFile;
      if (kIsWeb) {
        xFile = XFile.fromData(
          pngBytes,
          name: fileName,
          mimeType: 'image/png',
        );
      } else {
        final tempDir = await getTemporaryDirectory();
        final file = File('${tempDir.path}/$fileName');
        await file.writeAsBytes(pngBytes, flush: true);
        xFile = XFile(file.path, mimeType: 'image/png', name: fileName);
      }

      await SharePlus.instance.share(ShareParams(files: [xFile]));
    } catch (e) {
      if (mounted) {
        messenger
          ..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text('Unable to share picture: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _isSharingImage = false);
      }
    }
  }

  Future<void> _copyText(String message) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: message));
    if (mounted) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            content: Text('Statement copied to clipboard'),
            duration: Duration(seconds: 2),
          ),
        );
    }
  }

  Widget _buildWholePagePictureWidget({
    required String headerName,
    required UdhaarPassbookStatement statement,
  }) {
    final dateFmt = DateFormat('dd MMM yyyy');
    final netTotal = statement.overallClosingBalance;
    final totalColor = netTotal > 0.001
        ? const Color(0xFF16A34A)
        : (netTotal < -0.001 ? const Color(0xFFDC2626) : const Color(0xFF0F172A));
    final pageBadge = statement.totalPages > 1
        ? '${statement.filterLabel} • Pg ${statement.currentPage + 1}/${statement.totalPages}'
        : statement.filterLabel;

    final entriesLabel = statement.totalEntriesCount == 0
        ? '0 entries'
        : (statement.totalPages > 1
            ? '${statement.pageStartIndex}-${statement.pageEndIndex} of ${statement.totalEntriesCount} entries'
            : '${statement.totalEntriesCount} entries');

    return RepaintBoundary(
      key: _pageSsKey,
      child: Container(
        width: double.infinity,
        color: const Color(0xFFF8FAFC),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header bar showing only new passbook net balance (no net given / taken breakdown)
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(18.0, 16.0, 18.0, 18.0),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          headerName,
                          style: const TextStyle(
                            fontSize: 18.0,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 3.0),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(4.0),
                        ),
                        child: Text(
                          pageBadge,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16.0),
                  Text(
                    netTotal > 0.001
                        ? 'YOU WILL GET'
                        : (netTotal < -0.001 ? 'YOU OWE' : 'SETTLED'),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      color: Colors.grey.shade500,
                    ),
                  ),
                  const SizedBox(height: 6.0),
                  Text(
                    _formatCurrency(netTotal),
                    key: const Key('udhaar_picture_net_text'),
                    style: TextStyle(
                      fontSize: 32.0,
                      fontWeight: FontWeight.w800,
                      color: totalColor,
                    ),
                  ),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(16.0, 14.0, 16.0, 6.0),
              child: Row(
                children: [
                  const Text(
                    'History of Transactions',
                    style: TextStyle(
                      fontSize: 14.0,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    entriesLabel,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.grey.shade500,
                    ),
                  ),
                ],
              ),
            ),

            if (statement.contacts.isEmpty ||
                (statement.totalEntriesCount == 0 &&
                    !statement.contacts.any((c) => c.showPreviousPending)))
              Padding(
                padding: const EdgeInsets.all(24.0),
                child: Text(
                  'No transactions in selected filter.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13.0, color: Colors.grey.shade600),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(14.0, 4.0, 14.0, 14.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final c in statement.contacts) ...[
                      if (statement.contacts.length > 1)
                        Padding(
                          padding: const EdgeInsets.only(top: 6.0, bottom: 6.0, left: 2.0),
                          child: Text(
                            '${c.person.name} (${_formatCurrency(c.closingBalance)})',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF334155),
                            ),
                          ),
                        ),
                      if (c.showPreviousPending)
                        Container(
                          margin: const EdgeInsets.only(bottom: 8.0),
                          padding: const EdgeInsets.symmetric(horizontal: 13.0, vertical: 11.0),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(8.0),
                            border: Border.all(color: Colors.grey.shade300),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.grey.shade300),
                                ),
                                child: const Icon(
                                  Icons.history_rounded,
                                  size: 16,
                                  color: Color(0xFF475569),
                                ),
                              ),
                              const SizedBox(width: 12.0),
                              Expanded(
                                child: Text(
                                  statement.currentPage > 0
                                      ? 'Brought Forward'
                                      : 'Previous Pending Balance',
                                  style: const TextStyle(
                                    fontSize: 13.0,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                              ),
                              Text(
                                _formatWithSign(c.openingBalance),
                                style: TextStyle(
                                  fontSize: 14.0,
                                  fontWeight: FontWeight.w700,
                                  color: c.openingBalance > 0.001
                                      ? const Color(0xFF16A34A)
                                      : (c.openingBalance < -0.001
                                          ? const Color(0xFFDC2626)
                                          : const Color(0xFF0F172A)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ...c.entries.map((entry) {
                        final tx = entry.tx;
                        final isPlus = tx.type == '+';
                        final sign = isPlus ? '+' : '-';
                        final color =
                            isPlus ? const Color(0xFF16A34A) : const Color(0xFFDC2626);
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8.0),
                          padding: const EdgeInsets.all(13.0),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8.0),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: isPlus
                                      ? const Color(0xFFDCFCE7)
                                      : const Color(0xFFFEE2E2),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  isPlus
                                      ? Icons.arrow_upward_rounded
                                      : Icons.arrow_downward_rounded,
                                  size: 17,
                                  color: color,
                                ),
                              ),
                              const SizedBox(width: 12.0),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      tx.note.isNotEmpty
                                          ? tx.note
                                          : (isPlus
                                              ? 'Debt Given'
                                              : 'Debt Received / Taken'),
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF0F172A),
                                      ),
                                    ),
                                    const SizedBox(height: 2.0),
                                    Text(
                                      dateFmt.format(tx.date),
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: Colors.grey.shade500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '$sign₹${_formatNum(tx.amount)}',
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                      color: color,
                                    ),
                                  ),
                                  const SizedBox(height: 2.0),
                                  Text(
                                    'Bal: ${_formatCurrency(entry.runningBalance)}',
                                    style: TextStyle(
                                      fontSize: 11.0,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      }),
                      if (statement.currentPage < statement.totalPages - 1 &&
                          c == statement.contacts.last)
                        Padding(
                          padding: const EdgeInsets.only(top: 4.0),
                          child: Text(
                            'Carried Forward (Page ${statement.currentPage + 1}): ${_formatCurrency(c.pageClosingBalance)}',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.grey.shade700,
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dateFmt = DateFormat('dd MMM yyyy');
    final statement = _buildPassbook();
    final previewText =
        _isLoading ? 'Loading transactions...' : _buildPreviewText(statement);
    final totalAvailable = _totalAvailableTxCount();
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    final scopeItems = <DropdownMenuItem<String>>[
      const DropdownMenuItem<String>(
        value: _allContactsKey,
        child: Text('All Contacts'),
      ),
      ..._persons.map(
        (p) => DropdownMenuItem<String>(
          value: p.id,
          child: Text(p.name),
        ),
      ),
    ];

    final isLockedSingle = widget.initialPersonId != null && _persons.isNotEmpty;
    final lockedPerson = isLockedSingle
        ? _persons.firstWhere(
            (p) => p.id == widget.initialPersonId,
            orElse: () => _persons.first,
          )
        : null;

    final headerName = lockedPerson?.name ??
        (_selectedScope != _allContactsKey && _persons.isNotEmpty
            ? _persons
                .firstWhere(
                  (p) => p.id == _selectedScope,
                  orElse: () => _persons.first,
                )
                .name
            : 'All Contacts');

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
                  lockedPerson != null
                      ? 'Share ${lockedPerson.name} Statement'
                      : 'Share Udhaar Statement',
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
            const SizedBox(height: 8.0),

            if (!isLockedSingle) ...[
              DropdownButtonFormField<String>(
                key: const Key('udhaar_share_scope_dropdown'),
                initialValue: scopeItems.any((i) => i.value == _selectedScope)
                    ? _selectedScope
                    : _allContactsKey,
                decoration: const InputDecoration(
                  labelText: 'Contact',
                  isDense: true,
                ),
                items: scopeItems,
                onChanged: (val) {
                  if (val != null) {
                    setState(() {
                      _selectedScope = val;
                      _currentPage = 0;
                    });
                  }
                },
              ),
              const SizedBox(height: 12.0),
            ],

            // Mode toggle: Text vs Picture (Page SS)
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    key: const Key('share_mode_text'),
                    avatar: Icon(
                      Icons.subject_rounded,
                      size: 16,
                      color: _shareMode == _UdhaarShareMode.text
                          ? context.accentOnPrimary
                          : context.textPrimary,
                    ),
                    label: const Text('Readable Text'),
                    selected: _shareMode == _UdhaarShareMode.text,
                    selectedColor: context.accentPrimary,
                    backgroundColor: context.bgSubtle,
                    labelStyle: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: _shareMode == _UdhaarShareMode.text
                          ? context.accentOnPrimary
                          : context.textPrimary,
                    ),
                    onSelected: (_) => setState(() => _shareMode = _UdhaarShareMode.text),
                  ),
                ),
                const SizedBox(width: 8.0),
                Expanded(
                  child: ChoiceChip(
                    key: const Key('share_mode_image'),
                    avatar: Icon(
                      Icons.image_outlined,
                      size: 16,
                      color: _shareMode == _UdhaarShareMode.image
                          ? context.accentOnPrimary
                          : context.textPrimary,
                    ),
                    label: const Text('Page Picture'),
                    selected: _shareMode == _UdhaarShareMode.image,
                    selectedColor: context.accentPrimary,
                    backgroundColor: context.bgSubtle,
                    labelStyle: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: _shareMode == _UdhaarShareMode.image
                          ? context.accentOnPrimary
                          : context.textPrimary,
                    ),
                    onSelected: (_) => setState(() => _shareMode = _UdhaarShareMode.image),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10.0),

            // Filter Mode: Date Range vs Last N Entries
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    key: const Key('share_filter_date'),
                    label: const Center(child: Text('Date Range')),
                    selected: _filterMode == _UdhaarFilterMode.dateRange,
                    selectedColor: context.accentPrimary,
                    backgroundColor: context.bgSubtle,
                    labelStyle: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: _filterMode == _UdhaarFilterMode.dateRange
                          ? context.accentOnPrimary
                          : context.textPrimary,
                    ),
                    onSelected: (_) => setState(() {
                      _filterMode = _UdhaarFilterMode.dateRange;
                      _currentPage = 0;
                    }),
                  ),
                ),
                const SizedBox(width: 8.0),
                Expanded(
                  child: ChoiceChip(
                    key: const Key('share_filter_last_n'),
                    label: const Center(child: Text('Last N Entries')),
                    selected: _filterMode == _UdhaarFilterMode.lastN,
                    selectedColor: context.accentPrimary,
                    backgroundColor: context.bgSubtle,
                    labelStyle: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: _filterMode == _UdhaarFilterMode.lastN
                          ? context.accentOnPrimary
                          : context.textPrimary,
                    ),
                    onSelected: (_) => setState(() {
                      _filterMode = _UdhaarFilterMode.lastN;
                      _currentPage = 0;
                    }),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10.0),

            if (_filterMode == _UdhaarFilterMode.dateRange)
              // From -> Till Date Pickers
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      key: const Key('udhaar_share_from_btn'),
                      onTap: () => _pickDate(isFrom: true),
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'From',
                          isDense: true,
                          prefixIcon: Icon(Icons.date_range_outlined, size: 18),
                        ),
                        child: Text(
                          dateFmt.format(_fromDate),
                          style: TextStyle(
                            fontSize: 13.0,
                            fontWeight: FontWeight.w600,
                            color: context.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10.0),
                  Expanded(
                    child: InkWell(
                      key: const Key('udhaar_share_till_btn'),
                      onTap: () => _pickDate(isFrom: false),
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Till',
                          isDense: true,
                          prefixIcon: Icon(Icons.event_available_outlined, size: 18),
                        ),
                        child: Text(
                          dateFmt.format(_tillDate),
                          style: TextStyle(
                            fontSize: 13.0,
                            fontWeight: FontWeight.w600,
                            color: context.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              )
            else
              Row(
                children: [
                  SizedBox(
                    width: 112.0,
                    child: TextField(
                      key: const Key('udhaar_share_last_n_input'),
                      controller: _lastNController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Last N',
                        isDense: true,
                      ),
                      onChanged: (val) {
                        final parsed = int.tryParse(val.trim());
                        if (parsed != null && parsed > 0) {
                          setState(() {
                            _lastNEntries = parsed;
                            _currentPage = 0;
                          });
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8.0),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final preset in [10, 25, 50])
                            Padding(
                              padding: const EdgeInsets.only(right: 6.0),
                              child: ChoiceChip(
                                key: Key('share_last_n_chip_$preset'),
                                label: Text('$preset'),
                                selected: _lastNEntries == preset,
                                selectedColor: context.accentPrimary,
                                backgroundColor: context.bgSubtle,
                                labelStyle: TextStyle(
                                  fontSize: 12.0,
                                  fontWeight: FontWeight.w600,
                                  color: _lastNEntries == preset
                                      ? context.accentOnPrimary
                                      : context.textPrimary,
                                ),
                                onSelected: (_) => _applyLastN(preset),
                              ),
                            ),
                          ChoiceChip(
                            key: const Key('share_last_n_chip_all'),
                            label: const Text('All'),
                            selected: totalAvailable > 0 && _lastNEntries >= totalAvailable,
                            selectedColor: context.accentPrimary,
                            backgroundColor: context.bgSubtle,
                            labelStyle: TextStyle(
                              fontSize: 12.0,
                              fontWeight: FontWeight.w600,
                              color: totalAvailable > 0 && _lastNEntries >= totalAvailable
                                  ? context.accentOnPrimary
                                  : context.textPrimary,
                            ),
                            onSelected: (_) =>
                                _applyLastN(totalAvailable > 0 ? totalAvailable : 25),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 12.0),

            if (!_isLoading && statement.totalPages > 1) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 6.0),
                decoration: BoxDecoration(
                  color: context.bgSubtle,
                  borderRadius: BorderRadius.circular(8.0),
                  border: Border.all(color: context.borderSubtle),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton.icon(
                      key: const Key('udhaar_share_prev_page_btn'),
                      onPressed: statement.currentPage > 0
                          ? () => setState(() => _currentPage = statement.currentPage - 1)
                          : null,
                      icon: const Icon(Icons.chevron_left, size: 18),
                      label: const Text('Prev'),
                    ),
                    Text(
                      'Page ${statement.currentPage + 1} of ${statement.totalPages} (${statement.pageStartIndex}-${statement.pageEndIndex}/${statement.totalEntriesCount})',
                      key: const Key('udhaar_share_page_indicator'),
                      style: TextStyle(
                        fontSize: 12.0,
                        fontWeight: FontWeight.w700,
                        color: context.textPrimary,
                      ),
                    ),
                    TextButton.icon(
                      key: const Key('udhaar_share_next_page_btn'),
                      onPressed: statement.currentPage < statement.totalPages - 1
                          ? () => setState(() => _currentPage = statement.currentPage + 1)
                          : null,
                      icon: const Text('Next'),
                      label: const Icon(Icons.chevron_right, size: 18),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10.0),
            ],

            if (_shareMode == _UdhaarShareMode.text) ...[
              Container(
                constraints: const BoxConstraints(maxHeight: 220.0),
                padding: const EdgeInsets.all(12.0),
                decoration: BoxDecoration(
                  color: context.bgPage,
                  borderRadius: BorderRadius.circular(8.0),
                  border: Border.all(color: context.borderStrong),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    previewText,
                    key: const Key('udhaar_statement_preview'),
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.45,
                      color: context.textPrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14.0),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('udhaar_copy_text_btn'),
                      onPressed: _isLoading ? null : () => _copyText(previewText),
                      icon: const Icon(Icons.copy_rounded, size: 17),
                      label: const Text('Copy Text'),
                    ),
                  ),
                  const SizedBox(width: 10.0),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      key: const Key('udhaar_share_text_btn'),
                      onPressed: _isLoading ? null : () => _shareText(previewText),
                      icon: const Icon(Icons.share_rounded, size: 18),
                      label: const Text('Share Message'),
                    ),
                  ),
                ],
              ),
            ] else ...[
              Container(
                constraints: const BoxConstraints(maxHeight: 300.0),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10.0),
                  border: Border.all(color: context.borderStrong),
                ),
                clipBehavior: Clip.antiAlias,
                child: _isLoading
                    ? const Padding(
                        padding: EdgeInsets.all(24.0),
                        child: Center(child: CircularProgressIndicator(strokeWidth: 2.0)),
                      )
                    : SingleChildScrollView(
                        child: _buildWholePagePictureWidget(
                          headerName: headerName,
                          statement: statement,
                        ),
                      ),
              ),
              const SizedBox(height: 14.0),
              SizedBox(
                height: 46.0,
                child: ElevatedButton.icon(
                  key: const Key('udhaar_share_image_btn'),
                  onPressed: (_isLoading || _isSharingImage) ? null : _shareWholePageImage,
                  icon: _isSharingImage
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2.0, color: Colors.white),
                        )
                      : const Icon(Icons.share_rounded, size: 18),
                  label: Text(
                    _isSharingImage ? 'Preparing Picture...' : 'Share Page Picture',
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
