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
  late String _selectedScope;
  late DateTime _fromDate;
  late DateTime _tillDate;
  _UdhaarShareMode _shareMode = _UdhaarShareMode.text;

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
    _loadData();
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

  ({DateTime start, DateTime end}) get _normalizedRange {
    var start = DateTime(_fromDate.year, _fromDate.month, _fromDate.day);
    var end = DateTime(_tillDate.year, _tillDate.month, _tillDate.day);
    if (start.isAfter(end)) {
      final tmp = start;
      start = end;
      end = tmp;
    }
    return (start: start, end: end);
  }

  bool _inRange(DateTime dt) {
    final range = _normalizedRange;
    final d = DateTime(dt.year, dt.month, dt.day);
    return !d.isBefore(range.start) && !d.isAfter(range.end);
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

  List<UdhaarTransactionModel> _filteredTransactionsForScope() {
    if (_persons.isEmpty) return [];
    final list = <UdhaarTransactionModel>[];
    if (_selectedScope != _allContactsKey) {
      final person = _persons.firstWhere(
        (p) => p.id == _selectedScope,
        orElse: () => _persons.first,
      );
      list.addAll((_txByPersonId[person.id] ?? []).where((t) => _inRange(t.date)));
    } else {
      for (final p in _persons) {
        list.addAll((_txByPersonId[p.id] ?? []).where((t) => _inRange(t.date)));
      }
    }
    list.sort((a, b) {
      final dateComp = b.date.compareTo(a.date);
      if (dateComp != 0) return dateComp;
      return b.createdAt.compareTo(a.createdAt);
    });
    return list;
  }

  String _buildPreviewText() {
    if (_persons.isEmpty) {
      return 'No Udhaar contacts or transactions found.';
    }

    final selectedMap = <UdhaarPersonModel, List<UdhaarTransactionModel>>{};
    final isSingle = _selectedScope != _allContactsKey;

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

    return UdhaarService.buildReadableStatement(
      personTransactions: selectedMap,
      fromDate: _fromDate,
      tillDate: _tillDate,
      isSinglePerson: isSingle,
    );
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
    required List<UdhaarTransactionModel> filteredTxs,
  }) {
    final dateFmt = DateFormat('dd MMM yyyy');
    final range = _normalizedRange;
    final periodStr = '${dateFmt.format(range.start)} - ${dateFmt.format(range.end)}';

    double totalGiven = 0.0;
    double totalReceived = 0.0;
    for (final t in filteredTxs) {
      if (t.type == '+') {
        totalGiven += t.amount;
      } else {
        totalReceived += t.amount;
      }
    }
    final netTotal = totalGiven - totalReceived;
    final totalColor = netTotal > 0.001
        ? const Color(0xFF16A34A)
        : (netTotal < -0.001 ? const Color(0xFFDC2626) : const Color(0xFF0F172A));

    return RepaintBoundary(
      key: _pageSsKey,
      child: Container(
        width: double.infinity,
        color: const Color(0xFFF8FAFC),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header bar matching detail screen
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
                          periodStr,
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
                        ? 'YOU WILL GET (NET)'
                        : (netTotal < -0.001 ? 'YOU WILL PAY (NET)' : 'NET BALANCE'),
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
                  const SizedBox(height: 14.0),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      Column(
                        children: [
                          Text(
                            'Debt Given (+)',
                            style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                          ),
                          const SizedBox(height: 3.0),
                          Text(
                            '+₹${_formatNum(totalGiven)}',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF16A34A),
                            ),
                          ),
                        ],
                      ),
                      Container(width: 1, height: 28, color: Colors.grey.shade200),
                      Column(
                        children: [
                          Text(
                            'Debt Taken / Received (-)',
                            style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                          ),
                          const SizedBox(height: 3.0),
                          Text(
                            '-₹${_formatNum(totalReceived)}',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFDC2626),
                            ),
                          ),
                        ],
                      ),
                    ],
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
                    '${filteredTxs.length} entries',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.grey.shade500,
                    ),
                  ),
                ],
              ),
            ),

            if (filteredTxs.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24.0),
                child: Text(
                  'No transactions in selected date range.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13.0, color: Colors.grey.shade600),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(14.0, 4.0, 14.0, 14.0),
                child: Column(
                  children: filteredTxs.map((tx) {
                    final isPlus = tx.type == '+';
                    final sign = isPlus ? '+' : '-';
                    final color = isPlus ? const Color(0xFF16A34A) : const Color(0xFFDC2626);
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
                              color: isPlus ? const Color(0xFFDCFCE7) : const Color(0xFFFEE2E2),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              isPlus ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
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
                                      : (isPlus ? 'Debt Given' : 'Debt Received / Taken'),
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
                          Text(
                            '$sign₹${_formatNum(tx.amount)}',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: color,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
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
    final previewText = _isLoading ? 'Loading transactions...' : _buildPreviewText();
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

    final filteredTxs = _filteredTransactionsForScope();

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
                    setState(() => _selectedScope = val);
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
            const SizedBox(height: 12.0),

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
            ),
            const SizedBox(height: 12.0),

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
                  border: Border.all(color: Colors.grey.shade300),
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
                          filteredTxs: filteredTxs,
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
