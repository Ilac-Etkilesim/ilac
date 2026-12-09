import 'package:flutter/material.dart';

import '../services/caregiver_invite_service.dart';
import 'scanner_page.dart';

class CaregiverInviteButton extends StatefulWidget {
  const CaregiverInviteButton({
    super.key,
    this.service = const CaregiverInviteService(),
    this.onConnected,
  });

  final CaregiverInviteService service;
  final VoidCallback? onConnected;

  @override
  State<CaregiverInviteButton> createState() => _CaregiverInviteButtonState();
}

class _CaregiverInviteButtonState extends State<CaregiverInviteButton> {
  bool _busy = false;

  Future<void> _scanInvite() async {
    if (_busy) return;

    setState(() => _busy = true);

    try {
      final code = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          builder: (_) => const ScannerPage(mode: ScannerMode.invite),
        ),
      );

      if (!mounted || code == null) return;

      final result = await widget.service.acceptInvite(code);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          backgroundColor: result.isOk
              ? const Color(0xFF14794D)
              : const Color(0xFFC81E1E),
        ),
      );

      if (result.isOk) {
        widget.onConnected?.call();
      }
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('İşlem tamamlanamadı. Tekrar deneyin.')),
      );
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: FilledButton.icon(
        key: const Key('scan_caregiver_invite_button'),
        onPressed: _busy ? null : _scanInvite,
        icon: _busy
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.qr_code_scanner, size: 26),
        label: Text(
          _busy ? 'İşlem yapılıyor...' : 'Daveti okut',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
