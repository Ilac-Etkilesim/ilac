import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core/invite_parser.dart';

import '../models/caregiver_link.dart';
import '../services/caregiver_management_service.dart';
import 'medication_app.dart';

/// Hasta tarafı yakın yönetimi ekranı (Issue #100 / S6-03).
///
/// Hasta bu ekrandan:
/// - Yakının yalnızca doz onaylarını gördüğünü açıkça okur,
/// - "Yakınımı ekle" ile tek kullanımlık, süreli davet kodu oluşturur,
/// - Bağlı yakınlarını (ad ve bağlantı tarihi) görür,
/// - Onay sorusuyla yakının iznini geri alabilir.
class CaregiverManagementPage extends StatefulWidget {
  const CaregiverManagementPage({
    super.key,
    this.service = const CaregiverManagementService(),
    this.now = DateTime.now,
  });

  final CaregiverManagementService service;

  /// Şimdiki zaman. Testler davet süresinin geri sayımını gerçek saati
  /// beklemeden denetleyebilsin diye dışarıdan verilebilir.
  final DateTime Function() now;

  @override
  State<CaregiverManagementPage> createState() =>
      _CaregiverManagementPageState();
}

class _CaregiverManagementPageState extends State<CaregiverManagementPage> {
  bool _loadingLinks = true;
  bool _isDemo = false;
  String? _linksError;
  List<CaregiverLink> _links = const [];

  bool _creatingInvite = false;
  CaregiverInvite? _activeInvite;
  String? _inviteError;

  String? _revokingLinkId;
  String? _revokeError;

  /// [_revokeError]'un ait olduğu bağlantı. Yenilenen listede bu bağlantı
  /// yoksa eski hata kutusu kaldırılır.
  String? _revokeErrorLinkId;

  /// Her liste isteğine artan bir sıra numarası verilir. Yalnızca en son
  /// başlatılan isteğin sonucu ekrana yazılır; izin geri alındıktan sonra
  /// sonuçlanan eski bir yenileme, kaldırılan yakını listeye geri getiremez.
  int _loadSeq = 0;

  /// Davet kodunun kalan süresini ekranda güncel tutar.
  Timer? _expiryTicker;

  @override
  void initState() {
    super.initState();
    _loadLinks();
  }

  @override
  void dispose() {
    _expiryTicker?.cancel();
    super.dispose();
  }

  Future<void> _loadLinks() async {
    final seq = ++_loadSeq;
    setState(() {
      _loadingLinks = true;
      _linksError = null;
    });

    final result = await widget.service.loadLinkedCaregivers();
    if (!mounted || seq != _loadSeq) return;

    setState(() {
      _loadingLinks = false;
      if (result.isFailed) {
        _linksError = result.error;
      } else {
        _links = result.links;
        _isDemo = result.isDemo;
        final errorLinkId = _revokeErrorLinkId;
        if (errorLinkId != null &&
            !result.links.any((link) => link.id == errorLinkId)) {
          _revokeError = null;
          _revokeErrorLinkId = null;
        }
      }
    });
  }

  void _startExpiryTicker() {
    _expiryTicker?.cancel();
    final invite = _activeInvite;
    if (invite == null) return;
    final remaining = invite.expiresAt.difference(widget.now());
    if (remaining <= Duration.zero) return;

    const refreshInterval = Duration(seconds: 30);
    _expiryTicker = Timer(
      remaining < refreshInterval ? remaining : refreshInterval,
      () {
        if (!mounted) return;
        setState(() {});
        _startExpiryTicker();
      },
    );
  }

  Future<void> _createInvite() async {
    setState(() {
      _creatingInvite = true;
      _inviteError = null;
    });

    final result = await widget.service.createInvite();
    if (!mounted) return;

    setState(() {
      _creatingInvite = false;
      if (result.isOk) {
        _activeInvite = result.invite;
        _isDemo = _isDemo || result.isDemo;
        _startExpiryTicker();
      } else {
        _inviteError = result.error;
      }
    });
  }

  Future<void> _copyInviteCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Davet kodu kopyalandı.')));
  }

  Future<void> _confirmAndRevoke(CaregiverLink link) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const Key('revoke_confirm_dialog'),
        title: const Text(
          'İzni Geri Al',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        content: Text(
          '${link.caregiverName} adlı yakının izni geri alınsın mı? '
          'Onaylarsanız doz onaylarınızı artık göremez.',
          style: const TextStyle(fontSize: 16, height: 1.4),
        ),
        actions: [
          TextButton(
            key: const Key('revoke_cancel_button'),
            style: TextButton.styleFrom(minimumSize: const Size(88, 48)),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Vazgeç', style: TextStyle(fontSize: 16)),
          ),
          ElevatedButton(
            key: const Key('revoke_confirm_button'),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(120, 48),
              backgroundColor: const Color(0xFFC81E1E),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'İzni Geri Al',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() {
      _revokingLinkId = link.id;
      _revokeError = null;
      _revokeErrorLinkId = null;
    });

    final result = await widget.service.revokeLink(link);
    if (!mounted) return;

    if (result.isOk) {
      // Bu andan önce başlamış bir yenileme sonuçlanırsa yok sayılır.
      _loadSeq++;
      setState(() {
        _revokingLinkId = null;
        _loadingLinks = false;
        _links = _links.where((item) => item.id != link.id).toList();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.isDemo
                ? 'DEMO: ${link.caregiverName} için izin geri alma gösterildi. '
                    'Temsili veri; gerçek bir hesapta değişiklik yapılmadı.'
                : '${link.caregiverName} için izin geri alındı.',
          ),
        ),
      );
    } else {
      final errorMsg =
          result.error ?? 'İşlem tamamlanamadı; yakının izni değiştirilmedi.';
      setState(() {
        _revokingLinkId = null;
        _revokeError = errorMsg;
        _revokeErrorLinkId = link.id;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorMsg)),
      );
      // Sunucunun gerçek durumunu göster: işlem sunucuda tamamlanmış ama
      // yanıt kaybolmuş olabilir.
      unawaited(_loadLinks());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Yakın Yönetimi',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _loadLinks,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
          children: [
            if (_isDemo)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                  'TEMSİLİ EKRAN — örnek veriler gösteriliyor, gerçek hesap bağlı değil.',
                  key: Key('caregiver_mgmt_demo_label'),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF8D5B16),
                  ),
                ),
              ),
            _buildPrivacyNoticeCard(),
            const SizedBox(height: 16),
            _buildInviteSection(context),
            const SizedBox(height: 20),
            Text(
              'Bağlı Yakınlar',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontSize: 20),
            ),
            const SizedBox(height: 10),
            if (_revokeError != null) ...[
              _ErrorBanner(
                key: const Key('revoke_error_banner'),
                message: _revokeError!,
              ),
              const SizedBox(height: 12),
            ],
            _buildLinkedCaregiversSection(),
          ],
        ),
      ),
    );
  }

  Widget _buildPrivacyNoticeCard() {
    return Container(
      key: const Key('caregiver_privacy_notice'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF2FD),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFC5DAF8)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.shield_outlined, color: kNavy, size: 28),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Yakınınız neyi görebilir?',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: kNavy,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'Yalnızca doz onaylarınızı görür.',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: kNavy,
                    height: 1.35,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Diğer sağlık bilgileriniz paylaşılmaz; verdiğiniz izni istediğiniz zaman geri alabilirsiniz.',
                  style: TextStyle(
                    fontSize: 15,
                    color: Color(0xFF334E6F),
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInviteSection(BuildContext context) {
    final invite = _activeInvite;
    final now = widget.now();
    final qrPayload =
        invite == null ||
            invite.isDemo ||
            !invite.expiresAt.isAfter(now)
        ? null
        : buildInviteQrPayload(invite.code);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Yakın Davet Et',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontSize: 20),
            ),
            const SizedBox(height: 6),
            const Text(
              'Tek kullanımlık ve süreli davet kodu oluşturup yakınınızla paylaşın.',
              style: TextStyle(
                fontSize: 15,
                color: Color(0xFF475569),
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: FilledButton.icon(
                key: const Key('create_invite_button'),
                onPressed: _creatingInvite ? null : _createInvite,
                style: FilledButton.styleFrom(
                  backgroundColor: kBlue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: _creatingInvite
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.person_add_alt_1_rounded, size: 24),
                label: Text(
                  _creatingInvite ? 'Kod oluşturuluyor...' : 'Yakınımı ekle',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            if (_inviteError != null) ...[
              const SizedBox(height: 14),
              _ErrorBanner(
                key: const Key('invite_error_banner'),
                message: _inviteError!,
              ),
            ],
            if (invite != null) ...[
              const SizedBox(height: 16),
              Container(
                key: const Key('invite_code_card'),
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFCBD5E1)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text(
                          'Davet Kodunuz',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: kNavy,
                          ),
                        ),
                        if (invite.isDemo) ...[
                          const SizedBox(width: 8),
                          const Chip(
                            label: Text(
                              'DEMO',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    SelectionArea(
                      child: Text(
                        invite.code,
                        key: const Key('invite_code_text'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 3,
                          color: kNavy,
                        ),
                      ),
                    ),
                    if (qrPayload != null) ...[
                      const SizedBox(height: 12),
                      QrImageView(
                        key: const Key('invite_qr_image'),
                        data: qrPayload,
                        version: QrVersions.auto,
                        size: 180,
                        backgroundColor: Colors.white,
                      ),
                      const Text(
                        'Yakınınız bu QR kodunu okutabilir.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.timer_outlined,
                          size: 20,
                          color: Color(0xFF475569),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            formatInviteExpiry(invite.expiresAt, now),
                            key: const Key('invite_expiry_text'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF334155),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: OutlinedButton.icon(
                        key: const Key('copy_invite_button'),
                        onPressed: invite.expiresAt.isAfter(now)
                            ? () => _copyInviteCode(invite.code)
                            : null,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: kNavy,
                          side: const BorderSide(color: Color(0xFFCBD5E1)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.copy_rounded, size: 22),
                        label: const Text(
                          'Kodu kopyala',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLinkedCaregiversSection() {
    if (_loadingLinks) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 28),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_linksError != null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 48,
                color: Color(0xFF64748B),
              ),
              const SizedBox(height: 12),
              Text(
                _linksError!,
                key: const Key('caregiver_list_error'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  key: const Key('caregiver_list_retry'),
                  onPressed: _loadLinks,
                  child: const Text(
                    'Yeniden Dene',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_links.isEmpty) {
      return const Card(
        key: Key('caregiver_list_empty'),
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            children: [
              Icon(Icons.group_outlined, size: 48, color: Color(0xFF64748B)),
              SizedBox(height: 12),
              Text(
                'Henüz bağlı bir yakınınız yok.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: kNavy,
                ),
              ),
              SizedBox(height: 6),
              Text(
                'Yukarıdaki "Yakınımı ekle" düğmesiyle davet kodu oluşturarak yakınınızı ekleyebilirsiniz.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  color: Color(0xFF475569),
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: _links
          .map(
            (link) => _CaregiverLinkCard(
              link: link,
              isRevoking: _revokingLinkId == link.id,
              disableActions: _revokingLinkId != null,
              onRevoke: () => _confirmAndRevoke(link),
            ),
          )
          .toList(),
    );
  }
}

class _CaregiverLinkCard extends StatelessWidget {
  const _CaregiverLinkCard({
    required this.link,
    required this.isRevoking,
    required this.disableActions,
    required this.onRevoke,
  });

  final CaregiverLink link;
  final bool isRevoking;
  final bool disableActions;
  final VoidCallback onRevoke;

  @override
  Widget build(BuildContext context) {
    return Card(
      key: Key('caregiver_link_${link.id}'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF2FD),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.person_rounded,
                    color: kBlue,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              link.caregiverName,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: kNavy,
                              ),
                            ),
                          ),
                          if (link.isDemo) ...[
                            const SizedBox(width: 8),
                            const Chip(
                              label: Text(
                                'DEMO',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Bağlantı tarihi: ${formatConnectionDate(link.connectedAt)}',
                        style: const TextStyle(
                          fontSize: 15,
                          color: Color(0xFF475569),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton.icon(
                key: Key('revoke_link_${link.id}'),
                onPressed: disableActions ? null : onRevoke,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(120, 48),
                  foregroundColor: const Color(0xFFC81E1E),
                  side: const BorderSide(color: Color(0xFFF98080)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: isRevoking
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.2),
                      )
                    : const Icon(Icons.link_off_rounded, size: 22),
                label: Text(
                  isRevoking ? 'İşlem yapılıyor...' : 'İzni geri al',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFDE8E8),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF98080)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: Color(0xFFC81E1E),
            size: 24,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Color(0xFF9B1C1C),
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
