import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import '../../services/auth_service.dart';
import '../../services/upi_service.dart';
import '../../theme/app_colors.dart';
import '../splitwise/splitwise_transfer_sheet.dart';

class ReceiveQrScreen extends StatefulWidget {
  final double? initialAmount;
  final String? initialNote;
  final String? payerName;
  final bool showTransferShortcut;
  final bool suggestedTheyOwe;
  final bool allowGroupTransfer;

  const ReceiveQrScreen({
    super.key,
    this.initialAmount,
    this.initialNote,
    this.payerName,
    this.showTransferShortcut = false,
    this.suggestedTheyOwe = true,
    this.allowGroupTransfer = false,
  });

  @override
  State<ReceiveQrScreen> createState() => _ReceiveQrScreenState();
}

class _ReceiveQrScreenState extends State<ReceiveQrScreen> {
  final GlobalKey _qrCardKey = GlobalKey();
  late final TextEditingController _upiController;
  late final TextEditingController _payeeNameController;
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;

  bool _isEditingUpi = false;
  bool _isSharing = false;
  String? _upiError;

  @override
  void initState() {
    super.initState();
    final user = AuthService.instance.currentUser;
    final userId = user?.id ?? '';
    final savedUpi = userId.isNotEmpty ? UpiService.instance.getUpiId(userId) : '';
    final savedName = userId.isNotEmpty
        ? UpiService.instance.getPayeeName(userId, fallback: user?.name ?? '')
        : '';

    _upiController = TextEditingController(text: savedUpi);
    _payeeNameController = TextEditingController(text: savedName);
    _amountController = TextEditingController(
      text: widget.initialAmount != null && widget.initialAmount! > 0
          ? _formatAmount(widget.initialAmount!)
          : '',
    );
    _noteController = TextEditingController(text: widget.initialNote ?? '');
    _isEditingUpi = savedUpi.isEmpty;

    if (userId.isNotEmpty && savedUpi.isEmpty) {
      UpiService.instance.syncFromRemoteIfNeeded(userId).then((_) {
        if (!mounted) return;
        final syncedUpi = UpiService.instance.getUpiId(userId);
        if (syncedUpi.isNotEmpty) {
          setState(() {
            _upiController.text = syncedUpi;
            final syncedName = UpiService.instance.getPayeeName(
              userId,
              fallback: user?.name ?? '',
            );
            if (syncedName.isNotEmpty) {
              _payeeNameController.text = syncedName;
            }
            _isEditingUpi = false;
          });
        }
      });
    }
  }

  @override
  void dispose() {
    _upiController.dispose();
    _payeeNameController.dispose();
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  String _formatAmount(double amount) {
    final absAmt = amount.abs();
    return absAmt.truncateToDouble() == absAmt
        ? absAmt.toInt().toString()
        : absAmt.toStringAsFixed(2);
  }

  double? get _parsedAmount {
    final raw = _amountController.text.trim().replaceAll(',', '');
    if (raw.isEmpty) return null;
    final val = double.tryParse(raw);
    if (val == null || val <= 0) return null;
    return val;
  }

  String get _activeUpiId {
    final userId = AuthService.instance.currentUser?.id ?? '';
    return userId.isNotEmpty ? UpiService.instance.getUpiId(userId) : _upiController.text.trim();
  }

  String get _activePayeeName {
    final user = AuthService.instance.currentUser;
    if (user == null) return _payeeNameController.text.trim();
    return UpiService.instance.getPayeeName(user.id, fallback: user.name);
  }

  Future<void> _saveUpiSettings() async {
    final user = AuthService.instance.currentUser;
    if (user == null) return;

    final rawUpi = _upiController.text.trim();
    if (!UpiService.isValidUpiId(rawUpi)) {
      setState(() {
        _upiError = 'Enter a valid UPI ID (e.g. name@okicici or 9876543210@ybl)';
      });
      return;
    }

    final rawName = _payeeNameController.text.trim();
    await UpiService.instance.saveUpiSettings(
      userId: user.id,
      upiId: rawUpi,
      payeeName: rawName.isNotEmpty ? rawName : user.name,
    );

    if (mounted) {
      setState(() {
        _upiError = null;
        _isEditingUpi = false;
      });
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            content: Text('UPI ID saved for receiving payments'),
            duration: Duration(seconds: 2),
          ),
        );
    }
  }

  Future<Uint8List?> _captureScreenshotBytes() async {
    final boundary =
        _qrCardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;

    final image = await boundary.toImage(pixelRatio: 3.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return byteData?.buffer.asUint8List();
  }

  Future<void> _shareQrScreenshot() async {
    if (_activeUpiId.isEmpty) {
      setState(() => _isEditingUpi = true);
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text('Please save your UPI ID first')),
        );
      return;
    }

    setState(() => _isSharing = true);
    try {
      // Allow pending frame to paint cleanly before rasterizing
      await WidgetsBinding.instance.endOfFrame;
      final pngBytes = await _captureScreenshotBytes();
      if (pngBytes == null) {
        throw Exception('Could not render QR card image');
      }

      final fileName =
          'khaata_upi_qr_${DateTime.now().millisecondsSinceEpoch}.png';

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

      await SharePlus.instance.share(
        ShareParams(
          files: [xFile],
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(content: Text('Unable to share QR screenshot: $e')),
          );
      }
    } finally {
      if (mounted) {
        setState(() => _isSharing = false);
      }
    }
  }

  Future<void> _copyUpiId() async {
    if (_activeUpiId.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: _activeUpiId));
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text('Copied UPI ID: $_activeUpiId')),
        );
    }
  }

  Future<void> _shareUpiLinkText() async {
    if (_activeUpiId.isEmpty) return;
    final amount = _parsedAmount;
    final payee = _activePayeeName.isNotEmpty ? _activePayeeName : 'me';
    final uri = UpiService.buildUpiUri(
      upiId: _activeUpiId,
      payeeName: payee,
      amount: amount,
      note: _noteController.text,
    );
    final msg = amount != null
        ? 'Pay ₹${_formatAmount(amount)} to $payee via UPI ($_activeUpiId)\n$uri'
        : 'Pay $payee via UPI ($_activeUpiId)\n$uri';
    try {
      await SharePlus.instance.share(ShareParams(text: msg));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text('Share failed: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasSavedUpi = _activeUpiId.isNotEmpty;
    final amount = _parsedAmount;
    final note = _noteController.text.trim();
    final payeeDisplay = _activePayeeName.isNotEmpty ? _activePayeeName : 'Khaata User';

    final upiUri = hasSavedUpi
        ? UpiService.buildUpiUri(
            upiId: _activeUpiId,
            payeeName: payeeDisplay,
            amount: amount,
            note: note,
          )
        : '';

    return Scaffold(
      backgroundColor: context.bgPage,
      appBar: AppBar(
        title: const Text('Receive via UPI QR'),
        actions: [
          if (hasSavedUpi)
            IconButton(
              key: const Key('appbar_share_qr_btn'),
              tooltip: 'Share QR Screenshot',
              icon: const Icon(Icons.share_rounded, size: 20),
              onPressed: _isSharing ? null : _shareQrScreenshot,
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16.0, 12.0, 16.0, 28.0),
          children: [
            // 1. Saved UPI ID Section
            Container(
              padding: const EdgeInsets.all(14.0),
              decoration: BoxDecoration(
                color: context.bgSurface,
                borderRadius: BorderRadius.circular(10.0),
                border: Border.all(color: context.borderSubtle),
              ),
              child: _isEditingUpi || !hasSavedUpi
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Your Receiving UPI Account',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: context.textPrimary,
                              ),
                            ),
                            if (hasSavedUpi)
                              TextButton(
                                onPressed: () => setState(() {
                                  _upiController.text = _activeUpiId;
                                  _payeeNameController.text = _activePayeeName;
                                  _upiError = null;
                                  _isEditingUpi = false;
                                }),
                                child: const Text('Cancel'),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4.0),
                        Text(
                          'Payments go straight to the bank account linked to this UPI ID.',
                          style: TextStyle(fontSize: 12.0, color: Colors.grey.shade600),
                        ),
                        const SizedBox(height: 12.0),
                        TextField(
                          key: const Key('upi_id_input'),
                          controller: _upiController,
                          keyboardType: TextInputType.emailAddress,
                          autocorrect: false,
                          decoration: InputDecoration(
                            labelText: 'UPI ID *',
                            hintText: 'e.g. satvik@okicici or 9876543210@ybl',
                            errorText: _upiError,
                            prefixIcon: const Icon(Icons.account_balance_wallet_outlined, size: 19),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8.0),
                            ),
                            isDense: true,
                          ),
                          onChanged: (_) {
                            if (_upiError != null) {
                              setState(() => _upiError = null);
                            }
                          },
                        ),
                        const SizedBox(height: 10.0),
                        TextField(
                          key: const Key('upi_payee_name_input'),
                          controller: _payeeNameController,
                          textCapitalization: TextCapitalization.words,
                          decoration: InputDecoration(
                            labelText: 'Account / Payee Name',
                            hintText: 'Name shown on QR screenshot',
                            prefixIcon: const Icon(Icons.person_outline, size: 19),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8.0),
                            ),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 12.0),
                        SizedBox(
                          width: double.infinity,
                          height: 44.0,
                          child: ElevatedButton.icon(
                            key: const Key('save_upi_btn'),
                            onPressed: _saveUpiSettings,
                            icon: const Icon(Icons.check_circle_outline, size: 18),
                            label: const Text('Save UPI ID'),
                          ),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: const Color(0xFFDCFCE7),
                            borderRadius: BorderRadius.circular(8.0),
                          ),
                          child: const Icon(
                            Icons.verified_outlined,
                            color: Color(0xFF15803D),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12.0),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                payeeDisplay,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: context.textPrimary,
                                ),
                              ),
                              Text(
                                _activeUpiId,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: context.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        TextButton.icon(
                          key: const Key('edit_upi_btn'),
                          onPressed: () => setState(() {
                            _upiController.text = _activeUpiId;
                            _payeeNameController.text = _activePayeeName;
                            _isEditingUpi = true;
                          }),
                          icon: const Icon(Icons.edit_outlined, size: 16),
                          label: const Text('Edit'),
                        ),
                      ],
                    ),
            ),

            const SizedBox(height: 12.0),

            // 2. Editable Amount & Note Inputs
            Container(
              padding: const EdgeInsets.all(14.0),
              decoration: BoxDecoration(
                color: context.bgSurface,
                borderRadius: BorderRadius.circular(10.0),
                border: Border.all(color: context.borderSubtle),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Request Details (Editable)',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: context.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 10.0),
                  TextField(
                    key: const Key('qr_amount_input'),
                    controller: _amountController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: TextStyle(
                      fontSize: 20.0,
                      fontWeight: FontWeight.w800,
                      color: context.textPrimary,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Amount to Receive (₹)',
                      hintText: 'Leave empty for any amount',
                      prefixText: '₹ ',
                      prefixStyle: TextStyle(
                        fontSize: 20.0,
                        fontWeight: FontWeight.w800,
                        color: context.textPrimary,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8.0),
                      ),
                      suffixIcon: _amountController.text.isNotEmpty
                          ? IconButton(
                              tooltip: 'Clear amount',
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () {
                                _amountController.clear();
                                setState(() {});
                              },
                            )
                          : null,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 10.0),
                  TextField(
                    key: const Key('qr_note_input'),
                    controller: _noteController,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      labelText: 'Note / Reason (Optional)',
                      hintText: 'e.g. Goa Trip split, Dinner share',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8.0),
                      ),
                      isDense: true,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16.0),

            // 3. Shareable Branded Screenshot Card (RepaintBoundary)
            if (hasSavedUpi) ...[
              RepaintBoundary(
                key: _qrCardKey,
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14.0),
                    border: Border.all(color: const Color(0xFFCBD5E1), width: 1.0),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      // Header strip
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 18.0, vertical: 14.0),
                        decoration: const BoxDecoration(
                          color: Color(0xFF0F172A),
                          borderRadius: BorderRadius.vertical(top: Radius.circular(13.0)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  payeeDisplay,
                                  style: const TextStyle(
                                    fontSize: 16.0,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 2.0),
                                Text(
                                  _activeUpiId,
                                  style: const TextStyle(
                                    fontSize: 12.0,
                                    color: Color(0xFFCBD5E1),
                                  ),
                                ),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(6.0),
                              ),
                              child: const Text(
                                'UPI PAY',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      Padding(
                        padding: const EdgeInsets.fromLTRB(20.0, 18.0, 20.0, 20.0),
                        child: Column(
                          children: [
                            if (widget.payerName != null && widget.payerName!.trim().isNotEmpty) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 4.0),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(20.0),
                                ),
                                child: Text(
                                  'Requested from ${widget.payerName!.trim()}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF475569),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10.0),
                            ],

                            Text(
                              amount != null
                                  ? '₹${_formatAmount(amount)}'
                                  : 'Scan & Pay Any Amount',
                              key: const Key('qr_card_amount_text'),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: amount != null ? 34.0 : 18.0,
                                fontWeight: FontWeight.w900,
                                color: const Color(0xFF0F172A),
                                letterSpacing: amount != null ? -0.5 : 0.0,
                              ),
                            ),

                            if (note.isNotEmpty) ...[
                              const SizedBox(height: 4.0),
                              Text(
                                note,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13.0,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                            ],

                            const SizedBox(height: 16.0),

                            Container(
                              padding: const EdgeInsets.all(12.0),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12.0),
                                border: Border.all(color: Colors.grey.shade200),
                              ),
                              child: Semantics(
                                key: const Key('upi_qr_semantics'),
                                label: upiUri,
                                child: QrImageView(
                                  key: const Key('upi_qr_code_view'),
                                  data: upiUri,
                                  version: QrVersions.auto,
                                  size: 210.0,
                                  backgroundColor: Colors.white,
                                  eyeStyle: const QrEyeStyle(
                                    eyeShape: QrEyeShape.square,
                                    color: Color(0xFF0F172A),
                                  ),
                                  dataModuleStyle: const QrDataModuleStyle(
                                    dataModuleShape: QrDataModuleShape.square,
                                    color: Color(0xFF0F172A),
                                  ),
                                  errorCorrectionLevel: QrErrorCorrectLevel.M,
                                ),
                              ),
                            ),

                            const SizedBox(height: 14.0),
                            Text(
                              'Scan with GPay, PhonePe, Paytm, BHIM or any UPI app',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.grey.shade600,
                              ),
                            ),
                            const SizedBox(height: 2.0),
                            Text(
                              'Powered by Khaata',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: Colors.grey.shade400,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16.0),

              // 4. Share Actions
              SizedBox(
                width: double.infinity,
                height: 48.0,
                child: ElevatedButton.icon(
                  key: const Key('share_qr_image_btn'),
                  onPressed: _isSharing ? null : _shareQrScreenshot,
                  icon: _isSharing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.0,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.share_rounded, size: 20),
                  label: Text(_isSharing ? 'Preparing QR Screenshot...' : 'Share QR Screenshot'),
                ),
              ),
              const SizedBox(height: 10.0),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('copy_upi_id_btn'),
                      onPressed: _copyUpiId,
                      icon: const Icon(Icons.copy_rounded, size: 17),
                      label: const Text('Copy UPI ID'),
                    ),
                  ),
                  const SizedBox(width: 10.0),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('share_upi_link_btn'),
                      onPressed: _shareUpiLinkText,
                      icon: const Icon(Icons.link_rounded, size: 18),
                      label: const Text('Share UPI Link'),
                    ),
                  ),
                ],
              ),
              if (widget.showTransferShortcut) ...[
                const SizedBox(height: 10.0),
                SizedBox(
                  width: double.infinity,
                  height: 44.0,
                  child: OutlinedButton.icon(
                    key: const Key('qr_transfer_shortcut_btn'),
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final noteText = _noteController.text.trim().isNotEmpty
                          ? _noteController.text.trim()
                          : (widget.initialNote ?? 'Splitwise Settlement');
                      final result = await showModalBottomSheet<String>(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: context.bgSurface,
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.vertical(top: Radius.circular(14.0)),
                        ),
                        builder: (_) => SplitwiseTransferSheet(
                          initialAmount: _parsedAmount,
                          initialNote: noteText,
                          suggestedPersonName: widget.payerName,
                          suggestedTheyOwe: widget.suggestedTheyOwe,
                          allowGroupTransfer: widget.allowGroupTransfer,
                        ),
                      );
                      if (result != null && result.isNotEmpty && mounted) {
                        messenger
                          ..clearSnackBars()
                          ..showSnackBar(SnackBar(content: Text(result)));
                      }
                    },
                    icon: const Icon(Icons.drive_file_move_outlined, size: 18),
                    label: Text(
                      widget.allowGroupTransfer ? 'Transfer to Group' : 'Transfer to Udhaar',
                    ),
                  ),
                ),
              ],
            ] else
              Container(
                padding: const EdgeInsets.all(24.0),
                decoration: BoxDecoration(
                  color: context.bgSurface,
                  borderRadius: BorderRadius.circular(10.0),
                  border: Border.all(color: context.borderSubtle),
                ),
                child: Column(
                  children: [
                    Icon(Icons.qr_code_2_rounded, size: 52, color: context.textMuted),
                    const SizedBox(height: 10.0),
                    Text(
                      'Save your UPI ID above to generate a shareable QR screenshot',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: context.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
