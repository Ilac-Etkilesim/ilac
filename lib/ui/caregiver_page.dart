import 'package:flutter/material.dart';

import '../models/linked_patient.dart';
import '../services/auth_service.dart';
import '../services/caregiver_summary_service.dart';
import 'caregiver_invite_button.dart';
import 'medication_app.dart';

/// Ekranın hangi veriyle çalıştığı (Issue #101).
enum CaregiverDataMode {
  /// Liste henüz okunmadı.
  yukleniyor,

  /// Supabase yapılandırılmamış veya oturum yok; temsili içerik gösteriliyor.
  demo,

  /// Hasta listesi sunucudan geldi.
  sunucu,

  /// Sunucuya gidildi ama hasta listesi alınamadı. DEMO'ya düşülmez.
  hata,

  /// Hasta listesi okunamadı çünkü erişim yetkisi yok.
  ///
  /// [hata]'dan ayrı tutulur: yeniden denemek durumu değiştirmediği için
  /// bu modda "Tekrar dene" düğmesi gösterilmez.
  izinKaldirildi,
}

/// Bir hastanın kartında gösterilecek veri.
@immutable
class _HastaOzeti {
  const _HastaOzeti({
    required this.patient,
    required this.doses,
    required this.status,
    this.message,
  });

  final LinkedPatient patient;
  final List<PatientDoseSummary> doses;
  final CaregiverSummaryStatus status;
  final String? message;

  bool get basarili => status == CaregiverSummaryStatus.basarili;

  bool get izinKalkti => status == CaregiverSummaryStatus.izinKaldirildi;

  /// Onaylanan doz sayısı. Bu sayı ilacın alındığını değil, uygulamada
  /// onay kaydı bulunduğunu gösterir.
  int get onaylananSayisi =>
      doses.where((d) => d.status == DoseSummaryStatus.taken).length;
}

class CaregiverPage extends StatefulWidget {
  const CaregiverPage({
    super.key,
    this.summaryService = const CaregiverSummaryService(),
    this.authService = const AuthService(),
  });

  final CaregiverSummaryService summaryService;
  final AuthService authService;

  @override
  State<CaregiverPage> createState() => _CaregiverPageState();
}

class _CaregiverPageState extends State<CaregiverPage> {
  CaregiverDataMode _mode = CaregiverDataMode.yukleniyor;
  List<_HastaOzeti> _hastalar = const [];
  String? _hataMesaji;

  bool _isLoading = false;
  bool _reloadRequested = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Listeyi yeniden okur.
  ///
  /// Yarış koruması: yükleme sürerken gelen ikinci istek kuyruğa alınır,
  /// böylece önce başlayan bir sorgunun geç dönen yanıtı yeni veriyi
  /// ezmez. Ayrıca her tur sonunda oturum sahibi kontrol edilir; kullanıcı
  /// değiştiyse yanıt yok sayılır.
  Future<void> _load() async {
    if (!mounted) return;

    if (_isLoading) {
      _reloadRequested = true;
      return;
    }

    _isLoading = true;
    try {
      do {
        _reloadRequested = false;
        if (!mounted) return;
        await _loadInternal();
      } while (_reloadRequested && mounted);
    } finally {
      _isLoading = false;
    }
  }

  Future<void> _loadInternal() async {
    final requestUserId = widget.authService.currentUser?.id;

    setState(() {
      // Elde gösterilecek kart varsa "Yükleniyor" araya girmesin.
      if (_hastalar.isEmpty) _mode = CaregiverDataMode.yukleniyor;
      _hataMesaji = null;
    });

    if (!widget.summaryService.sunucuyaHazir) {
      if (!mounted) return;
      setState(() {
        _hastalar = [
          _HastaOzeti(
            patient: CaregiverSummaryService.demoPatient(),
            doses: CaregiverSummaryService.demoDoses(),
            status: CaregiverSummaryStatus.basarili,
          ),
        ];
        _mode = CaregiverDataMode.demo;
      });
      return;
    }

    // Kimlik ekranın kendi AuthService'inden geçirilir; servis kendi statik
    // oturumuna düşerse testlerde ve enjekte edilmiş kaynakta kimlik bulunamaz.
    final listeSonucu = await widget.summaryService.loadLinkedPatients(
      caregiverId: requestUserId,
    );
    if (!mounted || widget.authService.currentUser?.id != requestUserId) {
      return;
    }

    if (!listeSonucu.basarili) {
      setState(() {
        _hastalar = const [];
        _mode = listeSonucu.status == CaregiverSummaryStatus.izinKaldirildi
            ? CaregiverDataMode.izinKaldirildi
            : CaregiverDataMode.hata;
        _hataMesaji = listeSonucu.message ?? 'Hasta listesi alınamadı.';
      });
      return;
    }

    // Her hastanın özeti ayrı ayrı çekilir: birinin izni kaldırılmışsa
    // diğerlerinin verisi yine de gösterilir.
    final ozetler = <_HastaOzeti>[];
    for (final hasta in listeSonucu.patients) {
      final sonuc = await widget.summaryService.loadDailySummary(
        hasta.patientId,
      );
      if (!mounted || widget.authService.currentUser?.id != requestUserId) {
        return;
      }
      ozetler.add(
        _HastaOzeti(
          patient: hasta,
          doses: sonuc.doses,
          status: sonuc.status,
          message: sonuc.message,
        ),
      );
    }

    if (!mounted) return;
    setState(() {
      _hastalar = ozetler;
      _mode = CaregiverDataMode.sunucu;
    });
  }

  /// Başlığın altındaki açıklama satırı.
  String get _altBaslik => switch (_mode) {
    CaregiverDataMode.yukleniyor => 'Hasta listesi getiriliyor...',
    CaregiverDataMode.demo =>
      'Aşağıdaki kayıtlar örnektir, gerçek hasta verisi değildir.',
    CaregiverDataMode.sunucu =>
      'Bu bilgiler bağlı olduğunuz hastaların sunucudaki kaydından geldi.',
    CaregiverDataMode.hata => 'Hasta listesi getirilemedi.',
    CaregiverDataMode.izinKaldirildi => 'Hasta verisine erişiminiz yok.',
  };

  /// Sayfanın altındaki sınır notu. Her modda farklı.
  String get _altNot => switch (_mode) {
    CaregiverDataMode.sunucu =>
      'Not: "Alımı onaylanmadı", ilacın alınmadığı anlamına gelmez; yalnızca '
          'uygulamada o doz için onay kaydı bulunmadığını gösterir.',
    CaregiverDataMode.hata =>
      'Not: Liste alınamadığı için hiçbir doz durumu gösterilmiyor. Bu, '
          'hastanın ilacı olmadığı ya da dozlarını onayladığı anlamına gelmez.',
    CaregiverDataMode.izinKaldirildi =>
      'Not: Erişim izni hasta tarafından yönetilir. İzin yeniden verilirse '
          'veriler burada görünür.',
    _ =>
      'Not: DEMO modunda gösterilen hasta ve dozlar temsilidir; gerçek bir '
          'hasta kaydı değildir.',
  };

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 104),
        children: [
          Text(
            'Aile ve yakınlık takibi',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 6),
          Text(
            _altBaslik,
            style: const TextStyle(color: Color(0xFF526783), fontSize: 15),
          ),
          if (_mode == CaregiverDataMode.demo) ...[
            const SizedBox(height: 6),
            const Text(
              'TEMSİLİ EKRAN — henüz gerçek hasta hesabı bağlı değil.',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: Color(0xFF8D5B16),
                fontSize: 15,
              ),
            ),
          ],
          const SizedBox(height: 18),
          // Davet okutma yalnızca oturum açıkken anlamlı: DEMO modunda sunucu
          // yok, yükleme sürerken de liste zaten değişiyor.
          if (_mode != CaregiverDataMode.demo &&
              _mode != CaregiverDataMode.yukleniyor) ...[
            CaregiverInviteButton(onConnected: _load),
            const SizedBox(height: 16),
          ],
          if (_mode == CaregiverDataMode.yukleniyor)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Center(
                child: Text(
                  'Yükleniyor...',
                  style: TextStyle(color: Color(0xFF526783)),
                ),
              ),
            ),
          if (_mode == CaregiverDataMode.hata) _hataKarti(),
          if (_mode == CaregiverDataMode.izinKaldirildi) _izinKartiListe(),
          if (_mode == CaregiverDataMode.sunucu && _hastalar.isEmpty)
            _bosListeKarti(),
          ..._hastalar.map(_hastaKarti),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Text(_altNot, style: const TextStyle(fontSize: 15)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _hataKarti() => Card(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.cloud_off_outlined,
                color: Color(0xFF526783),
                size: 30,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _hataMesaji ?? 'Hasta listesi getirilemedi.',
                  style: const TextStyle(fontSize: 16),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 50,
            child: FilledButton.tonalIcon(
              onPressed: _load,
              icon: const Icon(Icons.refresh),
              label: const Text('Tekrar dene'),
            ),
          ),
        ],
      ),
    ),
  );

  /// Liste düzeyinde erişim yokken gösterilir.
  ///
  /// Bilerek "Tekrar dene" düğmesi yok: izin hasta tarafından kaldırıldığı
  /// için yeniden denemek sonucu değiştirmez.
  Widget _izinKartiListe() => Card(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          const Icon(Icons.lock_outline, color: Color(0xFF8D5B16), size: 30),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _hataMesaji ?? CaregiverSummaryService.izinKaldirildiMesaji,
              style: const TextStyle(fontSize: 16),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _bosListeKarti() => const Card(
    child: Padding(
      padding: EdgeInsets.all(18),
      child: Row(
        children: [
          Icon(Icons.people_outline, color: Color(0xFF526783), size: 30),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'Henüz bağlı olduğunuz bir hasta yok. Hasta size davet kodu '
              'gönderdiğinde burada görünecek.',
              style: TextStyle(fontSize: 16),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _hastaKarti(_HastaOzeti ozet) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.person_outline, color: kBlue, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    ozet.patient.gosterilecekAd,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: kNavy,
                    ),
                  ),
                ),
                if (ozet.patient.isDemo)
                  const Text(
                    'DEMO',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF8D5B16),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            if (ozet.izinKalkti)
              _hastaIzinSatiri(ozet)
            else if (!ozet.basarili)
              _hastaHataSatiri(ozet)
            else if (ozet.doses.isEmpty)
              const Text(
                'Bugün için planlanmış doz yok.',
                style: TextStyle(fontSize: 16),
              )
            else ...[
              Text(
                'Bugün ${ozet.onaylananSayisi} / ${ozet.doses.length} doz '
                'onaylandı',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                ),
              ),
              const SizedBox(height: 12),
              ...ozet.doses.map(_dozSatiri),
            ],
          ],
        ),
      ),
    );
  }

  /// Tek hastanın izni kaldırılmışsa. Yine "Tekrar dene" yok.
  Widget _hastaIzinSatiri(_HastaOzeti ozet) => Row(
    children: [
      const Icon(Icons.lock_outline, color: Color(0xFF8D5B16), size: 28),
      const SizedBox(width: 12),
      Expanded(
        child: Text(
          ozet.message ?? CaregiverSummaryService.izinKaldirildiMesaji,
          style: const TextStyle(fontSize: 16),
        ),
      ),
    ],
  );

  Widget _hastaHataSatiri(_HastaOzeti ozet) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          const Icon(
            Icons.cloud_off_outlined,
            color: Color(0xFF526783),
            size: 28,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              ozet.message ?? 'Doz özeti alınamadı.',
              style: const TextStyle(fontSize: 16),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      SizedBox(
        height: 50,
        child: FilledButton.tonalIcon(
          onPressed: _load,
          icon: const Icon(Icons.refresh),
          label: const Text('Tekrar dene'),
        ),
      ),
    ],
  );

  Widget _dozSatiri(PatientDoseSummary doz) {
    final (ikon, renk) = _durumGorunumu(doz.status);
    final altSatir = [
      ?doz.scheduledTime,
      ?doz.doseLabel,
      doz.statusLabel,
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 48,
            height: 48,
            child: Icon(ikon, color: renk, size: 30),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  doz.gosterilecekAd,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  altSatir,
                  style: const TextStyle(fontSize: 15, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Durumun ikonu ve rengi. Renk tek başına bilgi taşımaz; durum metni
  /// her satırda yazılıdır.
  (IconData, Color) _durumGorunumu(DoseSummaryStatus status) =>
      switch (status) {
        DoseSummaryStatus.taken => (
          Icons.check_circle_outline,
          const Color(0xFF14794D),
        ),
        DoseSummaryStatus.skipped => (
          Icons.remove_circle_outline,
          const Color(0xFF526783),
        ),
        DoseSummaryStatus.notConfirmed => (
          Icons.help_outline,
          const Color(0xFFD58A24),
        ),
        DoseSummaryStatus.upcoming => (Icons.schedule, kBlue),
        DoseSummaryStatus.unknown => (
          Icons.info_outline,
          const Color(0xFF526783),
        ),
      };
}
