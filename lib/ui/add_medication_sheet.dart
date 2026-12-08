import 'package:flutter/material.dart';
import '../services/catalog_service.dart';
import '../services/medication_service.dart';
import '../services/risk_service.dart';
import '../models/risk_result.dart';
import 'scan_result_sheet.dart' show kNavy, kBlue, kWarningAmber, kWarningBg;

/// Okutulan ürünü hastanın listesine ekleyen alt sayfa.
/// Issue #62 - S5-03.
class AddMedicationSheet extends StatefulWidget {
  const AddMedicationSheet({
    super.key,
    required this.result,
    this.medicationService = const MedicationService(),
    this.riskService = const RiskService(),
  });

  final CatalogResult result;
  final MedicationService medicationService;
  final RiskService riskService;

  static Future<bool?> show(
    BuildContext context, {
    required CatalogResult result,
    MedicationService medicationService = const MedicationService(),
    RiskService riskService = const RiskService(),
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(24),
        ),
      ),
      builder: (_) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: AddMedicationSheet(
          result: result,
          medicationService: medicationService,
          riskService: riskService,
        ),
      ),
    );
  }

  @override
  State<AddMedicationSheet> createState() =>
      _AddMedicationSheetState();
}

class _AddMedicationSheetState
    extends State<AddMedicationSheet> {
  final _dozController =
      TextEditingController(text: '1 tablet');

  // Her doz saati ayrı bir kayıt olarak saklanır.
  final List<TimeOfDay> _saatler = [
    const TimeOfDay(hour: 8, minute: 0),
  ];

  static const int _maksimumSaat = 3;

  bool _gonderiliyor = false;
  String _islemMesaji = 'Risk kontrol ediliyor...';
  String? _hata;

  @override
  void dispose() {
    _dozController.dispose();
    super.dispose();
  }

  String _saatMetni(TimeOfDay saat) =>
      '${saat.hour.toString().padLeft(2, '0')}:'
      '${saat.minute.toString().padLeft(2, '0')}';

  String get _urunAdi {
    final ad = widget.result.productName?.trim();

    if (ad != null && ad.isNotEmpty) return ad;

    return 'GTIN ${widget.result.gtin}';
  }

  bool _ayniSaat(TimeOfDay a, TimeOfDay b) {
    return a.hour == b.hour && a.minute == b.minute;
  }

  // Mevcut doz saatini değiştirir.
  Future<void> _saatSec(int index) async {
    if (_gonderiliyor) return;

    final secilen = await showTimePicker(
      context: context,
      initialTime: _saatler[index],
      helpText: 'Doz saati',
    );

    if (secilen == null || !mounted) return;

    for (int i = 0; i < _saatler.length; i++) {
      if (i != index && _ayniSaat(_saatler[i], secilen)) {
        setState(() {
          _hata = 'Aynı doz saati birden fazla seçilemez.';
        });
        return;
      }
    }

    setState(() {
      _saatler[index] = secilen;
      _hata = null;
    });
  }

  // En fazla üç farklı doz saati seçilebilir.
  Future<void> _saatEkle() async {
    if (_gonderiliyor || _saatler.length >= _maksimumSaat) {
      return;
    }

    final secilen = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
      helpText: 'Yeni doz saati',
    );

    if (secilen == null || !mounted) return;

    if (_saatler.any((saat) => _ayniSaat(saat, secilen))) {
      setState(() {
        _hata = 'Aynı doz saati birden fazla seçilemez.';
      });
      return;
    }

    setState(() {
      _saatler.add(secilen);
      _hata = null;
    });
  }

  // En az bir doz saati kalmalıdır.
  void _saatSil(int index) {
    if (_gonderiliyor || _saatler.length <= 1) return;

    setState(() {
      _saatler.removeAt(index);
      _hata = null;
    });
  }

  // Risk değerlendirmesi tamamlanamadığında kalıcı not.
  String? _eczaciNotu(RiskResult risk) {
    if (risk.status == RiskStatus.notEvaluated ||
        risk.status == RiskStatus.queryFailed ||
        risk.status == RiskStatus.demoOnly ||
        risk.needsReview) {
      return 'Etkileşim değerlendirmesi tamamlanamadı. '
          'Eczacınıza danışın. Bu kayıt, ilacın güvenli '
          'olduğu anlamına gelmez.';
    }

    return null;
  }

  // Risk sonucuna göre kullanıcıya gösterilecek uyarılar.
  List<String> _riskUyarilari(RiskResult risk) {
    final uyarilar = <String>[];

    if (risk.status == RiskStatus.riskFound) {
      uyarilar.add(
        '${risk.severityLabel}\n'
        '${risk.explanation ?? 'Bir etkileşim kuralı eşleşti.'}',
      );

      if (risk.source != null &&
          risk.source!.trim().isNotEmpty) {
        uyarilar.add('Kaynak: ${risk.source}');
      }
    }

    if (risk.status == RiskStatus.sameIngredient ||
        risk.sameIngredient) {
      uyarilar.add(
        'Aynı etken madde uyarısı\n'
        'Etken madde: ${risk.ingredient ?? 'Belirtilmedi'}\n'
        'Listedeki ürün: '
        '${risk.existingProduct ?? 'Belirtilmedi'}',
      );
    }

    if (risk.status == RiskStatus.notEvaluated ||
        risk.status == RiskStatus.queryFailed) {
      uyarilar.add(
        'Kontrol tamamlanamadı.\n'
        '${risk.reason ?? 'Etkileşim değerlendirmesi yapılamadı.'}',
      );
    }

    if (risk.status == RiskStatus.demoOnly) {
      uyarilar.add(
        'Bu bir demo katalog ürünüdür. '
        'Etkileşim kontrolü yapılmamıştır.',
      );
    }

    if (risk.needsReview) {
      uyarilar.add(
        'Etken madde bilgileri inceleme gerektiriyor.',
      );
    }

    uyarilar.add(
      'Eczacınıza danışın. Bu değerlendirme, '
      'ilacın güvenli olduğu anlamına gelmez.',
    );

    return uyarilar;
  }

  // Kullanıcıdan ayrı bilgilendirme onayı alınır.
  Future<bool> _riskOnayiAl(RiskResult risk) async {
    final uyarilar = _riskUyarilari(risk);

    final onay = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text(
          'İlaç risk değerlendirmesi',
          style: TextStyle(
            color: kWarningAmber,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _urunAdi,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Doz saatleri: '
                '${_saatler.map(_saatMetni).join(', ')}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              for (final uyari in uyarilar)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    uyari,
                    style: const TextStyle(fontSize: 15),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(false),
            child: const Text('Vazgeç'),
          ),
          ElevatedButton(
            key: const Key('add_medication_risk_confirm'),
            style: ElevatedButton.styleFrom(
              backgroundColor: kBlue,
              foregroundColor: Colors.white,
            ),
            onPressed: () =>
                Navigator.of(dialogContext).pop(true),
            child: const Text(
              'Bilgilendirildim, listeme ekle',
            ),
          ),
        ],
      ),
    );

    return onay == true;
  }

  Future<void> _ekle() async {
    if (_gonderiliyor) return;

    final doz = _dozController.text.trim();

    if (doz.isEmpty) {
      setState(() {
        _hata = 'Doz bilgisini yazınız (örnek: 1 tablet).';
      });
      return;
    }

    if (_saatler.isEmpty ||
        _saatler.length > _maksimumSaat) {
      setState(() {
        _hata = 'Bir ile üç arasında doz saati seçiniz.';
      });
      return;
    }

    final secilenSaatler =
        _saatler.map(_saatMetni).toList()..sort();

    if (secilenSaatler.toSet().length !=
        secilenSaatler.length) {
      setState(() {
        _hata = 'Aynı doz saati birden fazla seçilemez.';
      });
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _gonderiliyor = true;
      _islemMesaji = 'Risk kontrol ediliyor...';
      _hata = null;
    });

    // S5-03: Tüm doz saatleri için risk sorgusu
    // yalnızca bir kez yapılır.
    RiskResult risk;
    try {
      risk = await widget.riskService
          .checkGtin(widget.result.gtin)
          .timeout(const Duration(seconds: 15));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _gonderiliyor = false;
        _hata = 'Risk kontrolü tamamlanamadı. Lütfen tekrar deneyiniz.';
      });
      return;
    }

    if (!mounted) return;

    // Ürün katalogda bulunmuyorsa kayıt yapılmaz.
    if (risk.status == RiskStatus.productNotFound) {
      setState(() {
        _gonderiliyor = false;
        _hata = 'Ürün katalogda bulunamadı; ilaç eklenmedi.';
      });
      return;
    }

    // Risk sonucu gösterilir ve ayrı onay alınır.
    final onaylandi = await _riskOnayiAl(risk);

    if (!mounted) return;

    if (!onaylandi) {
      setState(() {
        _gonderiliyor = false;
      });
      return;
    }

    setState(() {
      _islemMesaji = 'Ekleniyor...';
    });

    // Risk değerlendirmesi tamamlanamadıysa
    // eczacı uyarısı her doz kaydına eklenir.
    final eczaciNotu = _eczaciNotu(risk);

    // Bütün doz saatleri tek servis çağrısıyla gönderilir.
    // MedicationService toplu INSERT işlemini yönetir.
    MedicationOpResult sonuc;
    try {
      sonuc = await widget.medicationService
          .addMedication(
            productGtin: widget.result.gtin,
            doseLabel: doz,
            scheduledTimes: secilenSaatler,
            pharmacistNote: eczaciNotu,
          )
          .timeout(const Duration(seconds: 30));
    } catch (_) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop(false);
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Kayıt sonucu doğrulanamadı. Tekrar eklemeden önce ilaç listenizi kontrol ediniz.',
          ),
        ),
      );
      return;
    }

    if (!mounted) return;

    if (sonuc.basarili) {
      Navigator.of(context).pop(true);
      return;
    }

    // Mükerrer kayıtta kullanıcı bilgilendirilir.
    if (sonuc.status == MedicationOpStatus.zatenEkli) {
      final messenger = ScaffoldMessenger.of(context);

      Navigator.of(context).pop(false);

      messenger.showSnackBar(
        SnackBar(
          content: Text(
            sonuc.message ?? 'Bu ilaç listenizde zaten var.',
          ),
        ),
      );

      return;
    }

    // Sunucu hatasında başarılı kayıt mesajı verilmez.
    setState(() {
      _gonderiliyor = false;
      _hata = sonuc.message ?? 'İlaç eklenemedi.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final etkenMaddeYok =
        widget.result.status == CatalogStatus.degerlendirilmedi ||
            widget.result.ingredients.isEmpty;

    return PopScope(
      canPop: !_gonderiliyor,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 48,
                    height: 5,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Listeme ekle',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: kNavy,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  _urunAdi,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (widget.result.isDemo) ...[
                  const SizedBox(height: 4),
                  const Text(
                    'DEMO katalog kaydı',
                    style: TextStyle(
                      fontSize: 14,
                      color: Color(0xFF526783),
                    ),
                  ),
                ],
                if (etkenMaddeYok) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: kWarningBg,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Text(
                      'Bu ürünün etken maddesi katalogda kayıtlı değil. '
                      'Eklenebilir, ancak etkileşim kontrolü tamamlanamaz. '
                      'Eczacınıza danışın.',
                      style: TextStyle(
                        fontSize: 15,
                        color: kWarningAmber,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                const Text(
                  'Doz',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('add_medication_dose_field'),
                  controller: _dozController,
                  enabled: !_gonderiliyor,
                  style: const TextStyle(fontSize: 18),
                  decoration: InputDecoration(
                    hintText: 'Örnek: 1 tablet',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Doz saatleri',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Reçetenize uygun 1–3 farklı doz saati seçiniz. '
                  'Doz bilgisi her seçilen saat için geçerlidir.',
                  style: TextStyle(
                    fontSize: 14,
                    color: Color(0xFF526783),
                  ),
                ),
                const SizedBox(height: 12),

                // Seçilen doz saatleri.
                for (int i = 0; i < _saatler.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 56,
                            child: OutlinedButton.icon(
                              key: Key(
                                i == 0
                                    ? 'add_medication_time_button'
                                    : 'add_medication_time_button_$i',
                              ),
                              onPressed: _gonderiliyor
                                  ? null
                                  : () => _saatSec(i),
                              icon: const Icon(
                                Icons.schedule,
                                size: 24,
                              ),
                              label: Text(
                                _saatMetni(_saatler[i]),
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (_saatler.length > 1)
                          IconButton(
                            key: Key(
                              'add_medication_remove_time_$i',
                            ),
                            tooltip: 'Doz saatini kaldır',
                            onPressed: _gonderiliyor
                                ? null
                                : () => _saatSil(i),
                            icon: const Icon(
                              Icons.remove_circle_outline,
                              color: Color(0xFFB91C1C),
                            ),
                          ),
                      ],
                    ),
                  ),

                if (_saatler.length < _maksimumSaat)
                  OutlinedButton.icon(
                    key: const Key('add_medication_add_time'),
                    onPressed: _gonderiliyor
                        ? null
                        : _saatEkle,
                    icon: const Icon(Icons.add),
                    label: const Text('Doz saati ekle'),
                  ),

                Text(
                  '${_saatler.length} / $_maksimumSaat doz saati seçildi',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF526783),
                  ),
                ),

                if (_hata != null) ...[
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      _hata!,
                      style: const TextStyle(
                        fontSize: 15,
                        color: Color(0xFFB91C1C),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                SizedBox(
                  height: 56,
                  child: ElevatedButton(
                    key: const Key('add_medication_submit_button'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kBlue,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _gonderiliyor ? null : _ekle,
                    child: Text(
                      _gonderiliyor ? _islemMesaji : 'Listeme ekle',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 52,
                  child: TextButton(
                    onPressed: _gonderiliyor
                        ? null
                        : () => Navigator.of(context).pop(false),
                    child: const Text(
                      'Vazgeç',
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
        ),
      ),
    );
  }
}