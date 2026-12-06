import 'package:flutter/material.dart';
import '../services/catalog_service.dart';
import '../services/medication_service.dart';
import 'scan_result_sheet.dart' show kNavy, kBlue, kWarningAmber, kWarningBg;

/// Okutulan ürünü hastanın sunucudaki listesine ekleyen alt sayfa (Issue #62).
///
/// Ekleme yalnızca katalogda **bulunan** ürünler için açılır; `patient_medications`
/// tablosu `products` tablosuna yabancı anahtarla bağlı olduğu için katalogda
/// olmayan bir GTIN zaten kaydedilemez.
class AddMedicationSheet extends StatefulWidget {
  const AddMedicationSheet({
    super.key,
    required this.result,
    this.medicationService = const MedicationService(),
  });

  final CatalogResult result;
  final MedicationService medicationService;

  /// Alt sayfayı açar. Ekleme başarılıysa `true` döner.
  static Future<bool?> show(
    BuildContext context, {
    required CatalogResult result,
    MedicationService medicationService = const MedicationService(),
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: AddMedicationSheet(
          result: result,
          medicationService: medicationService,
        ),
      ),
    );
  }

  @override
  State<AddMedicationSheet> createState() => _AddMedicationSheetState();
}

class _AddMedicationSheetState extends State<AddMedicationSheet> {
  final _dozController = TextEditingController(text: '1 tablet');
  TimeOfDay _saat = const TimeOfDay(hour: 8, minute: 0);
  bool _gonderiliyor = false;
  String? _hata;

  @override
  void dispose() {
    _dozController.dispose();
    super.dispose();
  }

  String get _saatMetni =>
      '${_saat.hour.toString().padLeft(2, '0')}:'
      '${_saat.minute.toString().padLeft(2, '0')}';

  String get _urunAdi {
    final ad = widget.result.productName?.trim();
    if (ad != null && ad.isNotEmpty) return ad;
    return 'GTIN ${widget.result.gtin}';
  }

  Future<void> _saatSec() async {
    final secilen = await showTimePicker(
      context: context,
      initialTime: _saat,
      helpText: 'Doz saati',
    );
    if (secilen != null && mounted) setState(() => _saat = secilen);
  }

  Future<void> _ekle() async {
    final doz = _dozController.text.trim();
    if (doz.isEmpty) {
      setState(() => _hata = 'Doz bilgisini yazınız (örnek: 1 tablet).');
      return;
    }

    setState(() {
      _gonderiliyor = true;
      _hata = null;
    });

    final sonuc = await widget.medicationService.addMedication(
      productGtin: widget.result.gtin,
      doseLabel: doz,
      scheduledTime: _saatMetni,
    );

    if (!mounted) return;

    if (sonuc.basarili) {
      Navigator.of(context).pop(true);
      return;
    }

    // Zaten ekliyse bu bir hata değil; kullanıcıya durum söylenip kapatılır.
    if (sonuc.status == MedicationOpStatus.zatenEkli) {
      Navigator.of(context).pop(false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(sonuc.message ?? 'Bu ilaç listenizde zaten var.'),
        ),
      );
      return;
    }

    setState(() {
      _gonderiliyor = false;
      _hata = sonuc.message ?? 'İlaç eklenemedi.';
    });
  }

  @override
  Widget build(BuildContext context) {
    // Etken maddesi kayıtlı değilse ekleme engellenmez, ama etkileşim
    // kontrolünün tamamlanamayacağı açıkça söylenir.
    final etkenMaddeYok =
        widget.result.status == CatalogStatus.degerlendirilmedi ||
            widget.result.ingredients.isEmpty;

    return SafeArea(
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
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
              ),
              if (widget.result.isDemo) ...[
                const SizedBox(height: 4),
                const Text(
                  'DEMO katalog kaydı',
                  style: TextStyle(fontSize: 14, color: Color(0xFF526783)),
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
                    'Eklenebilir, ancak etkileşim kontrolü tamamlanamaz.',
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
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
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
                'Doz saati',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 56,
                child: OutlinedButton.icon(
                  key: const Key('add_medication_time_button'),
                  onPressed: _gonderiliyor ? null : _saatSec,
                  icon: const Icon(Icons.schedule, size: 24),
                  label: Text(
                    _saatMetni,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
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
                    _gonderiliyor ? 'Ekleniyor...' : 'Listeme ekle',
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
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
