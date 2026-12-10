import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../core/gs1_parser.dart';
import '../core/invite_parser.dart';

// Issue #103 / S6-06
/// İlaç ve yakın davet kodu tarama modları.
enum ScannerMode { medication, invite }

class ScannerPage extends StatefulWidget {
  const ScannerPage({super.key, this.mode = ScannerMode.medication});

  final ScannerMode mode;

  @override
  State<ScannerPage> createState() => _ScannerPageState();
}

class _ScannerPageState extends State<ScannerPage> {
  final MobileScannerController _scannerController = MobileScannerController();

  bool handled = false;
  bool _manualEntryOpen = false;
  String? _scanWarning;

  bool get _isInviteMode => widget.mode == ScannerMode.invite;

  @override
  void dispose() {
    _scannerController.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (!mounted || handled || _manualEntryOpen) return;

    String? warning;

    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue;

      // Yakın davet kodu tarama modu.
      if (_isInviteMode) {
        if (barcode.format == BarcodeFormat.dataMatrix) {
          warning = 'Bu bir DataMatrix kodu. Yakın davet QR kodunu okutun.';
          continue;
        }

        if (barcode.format != BarcodeFormat.qrCode) {
          warning = 'Bu kod desteklenmiyor. Yakın davet QR kodunu okutun.';
          continue;
        }

        if (value == null || value.isEmpty) {
          warning = 'Davet QR kodu okunamadı. Tekrar deneyin.';
          continue;
        }

        final inviteCode = parseInviteQr(value);

        if (inviteCode == null) {
          warning =
              'Geçersiz davet QR kodu. Hastanın oluşturduğu davet kodunu okutun.';
          continue;
        }

        handled = true;
        Navigator.of(context).pop(inviteCode);
        return;
      }

      // Mevcut ilaç tarama modu.
      if (barcode.format != BarcodeFormat.dataMatrix) {
        if (barcode.format == BarcodeFormat.qrCode &&
            value != null &&
            parseInviteQr(value) != null) {
          warning =
              'Bu bir yakın davet kodu. İlaç kutusundaki DataMatrix kodunu okutun.';
        } else {
          warning =
              'Bu kod desteklenmiyor. İlaç kutusundaki DataMatrix kodunu okutun.';
        }

        continue;
      }

      if (value == null || value.isEmpty) continue;

      handled = true;
      Navigator.of(context).pop(value);
      return;
    }

    if (warning != null && warning != _scanWarning) {
      setState(() {
        _scanWarning = warning;
      });
    }
  }

  /// Kamera okuyamadığında elle kod girişi yapılabilir.
  Future<void> _enterManually() async {
    if (handled || _manualEntryOpen) return;

    _manualEntryOpen = true;

    final result = await showDialog<String>(
      context: context,
      builder: (_) => _ManualCodeDialog(mode: widget.mode),
    );

    _manualEntryOpen = false;

    if (!mounted || result == null || handled) return;

    handled = true;
    Navigator.of(context).pop(result);
  }

  /// Kamera flaşını açar veya kapatır.
  Future<void> _toggleFlash() async {
    try {
      await _scannerController.toggleTorch();
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Flaş kullanılamıyor.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isInviteMode ? 'Daveti okut' : 'DataMatrix okut'),
        actions: [
          IconButton(
            onPressed: _toggleFlash,
            icon: const Icon(Icons.flashlight_on),
            tooltip: 'Flaşı aç/kapat',
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _scannerController,
            onDetect: _onDetect,
            errorBuilder: (context, error) => Center(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Text(
                  'Kamera açılamadı: $error\n'
                  'Kamera iznini kontrol edin.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),

          // Yanlış türde kod okutulduğunda gösterilen uyarı.
          if (_scanWarning != null)
            Align(
              alignment: Alignment.topCenter,
              child: Container(
                margin: const EdgeInsets.all(16),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.orange.shade800,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _scanWarning!,
                        style: const TextStyle(
                          fontSize: 16,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () {
                        setState(() => _scanWarning = null);
                      },
                      icon: const Icon(Icons.close, color: Colors.white),
                      tooltip: 'Uyarıyı kapat',
                    ),
                  ],
                ),
              ),
            ),

          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              color: Colors.black87,
              padding: const EdgeInsets.all(24),
              child: SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _isInviteMode
                          ? 'Hastanın telefonundaki davet QR kodunu '
                                'kameraya tutun.\n'
                                'Okuyamazsanız davet kodunu elle girebilirsiniz.'
                          : 'İlaç kutusundaki karekod alanını kameraya tutun.\n'
                                'Yalnızca GS1 DataMatrix/GTIN okuma denemesidir; '
                                'etkileşim ve klinik kontrol yapılmaz.',
                      style: const TextStyle(fontSize: 17, color: Colors.white),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 60,
                      child: FilledButton.icon(
                        onPressed: _enterManually,
                        icon: const Icon(Icons.keyboard, size: 26),
                        label: Text(
                          _isInviteMode
                              ? 'Davet kodunu elle gir'
                              : 'Kodu elle gir',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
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
    );
  }
}

/// Tarama moduna göre GTIN veya davet kodu girişi.
class _ManualCodeDialog extends StatefulWidget {
  const _ManualCodeDialog({required this.mode});

  final ScannerMode mode;

  @override
  State<_ManualCodeDialog> createState() => _ManualCodeDialogState();
}

class _ManualCodeDialogState extends State<_ManualCodeDialog> {
  final _controller = TextEditingController();
  String? _error;

  bool get _isInviteMode => widget.mode == ScannerMode.invite;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final normalized = _isInviteMode
        ? normalizeInviteCode(_controller.text)
        : normalizeManualGtin(_controller.text);

    if (normalized == null) {
      setState(() {
        _error = _isInviteMode
            ? '8 karakterli geçerli bir davet kodu girin.'
            : '14 haneli geçerli bir GTIN kodu girin.';
      });

      return;
    }

    Navigator.of(context).pop(normalized);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),

      // Klavye açıkken tüm pencerenin kaydırılmasını sağlar.
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _isInviteMode ? 'Davet kodunu elle gir' : 'Kodu elle gir',
              style: Theme.of(context).textTheme.titleLarge,
            ),

            const SizedBox(height: 16),

            Text(
              _isInviteMode
                  ? 'Hastanın oluşturduğu 8 karakterli davet kodunu yazın.'
                  : 'Kutunun üzerindeki 14 haneli numarayı yazın.',
              style: const TextStyle(fontSize: 16),
            ),

            const SizedBox(height: 12),

            TextField(
              controller: _controller,
              autofocus: true,
              keyboardType: _isInviteMode
                  ? TextInputType.text
                  : TextInputType.number,

              textCapitalization: _isInviteMode
                  ? TextCapitalization.characters
                  : TextCapitalization.none,

              autocorrect: false,
              enableSuggestions: false,

              inputFormatters: _isInviteMode
                  ? null
                  : [
                      TextInputFormatter.withFunction((oldValue, newValue) {
                        String? error;

                        if (RegExp(r'[^0-9]').hasMatch(newValue.text)) {
                          error = 'GTIN kodu yalnızca rakamlardan oluşmalıdır.';
                        } else if (newValue.text.length > 14) {
                          error = 'GTIN kodu 14 haneden uzun olamaz.';
                        }

                        if (error != null) {
                          setState(() => _error = error);
                          return oldValue;
                        }

                        return newValue;
                      }),
                    ],
              maxLength: _isInviteMode ? null : 14,

              style: const TextStyle(fontSize: 18),

              decoration: InputDecoration(
                hintText: _isInviteMode ? 'ABCD-EFGH' : '99990000000008',
                border: const OutlineInputBorder(),
                errorText: _error,
                errorMaxLines: 3,
                errorStyle: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFFB3261E),
                ),
              ),

              onChanged: (_) {
                if (_error != null) {
                  setState(() {
                    _error = null;
                  });
                }
              },

              onSubmitted: (_) => _submit(),
            ),

            const SizedBox(height: 8),

            Text(
              _isInviteMode
                  ? 'Davet kodunun geçerliliği sunucuda kontrol edilir.'
                  : 'Elle girilen kod ilaç güvenliğini doğrulamaz; '
                        'yalnızca katalog eşleştirme denemesidir.',
              style: const TextStyle(fontSize: 13, color: Color(0xFF526783)),
            ),

            const SizedBox(height: 16),

            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Vazgeç'),
                ),

                FilledButton(onPressed: _submit, child: const Text('Onayla')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
