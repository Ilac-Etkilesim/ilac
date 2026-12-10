import 'package:flutter/material.dart';
import '../models/patient_medication.dart';
import '../services/dose_storage.dart';
import '../services/medication_service.dart';
import '../services/notification_service.dart';
import '../services/reminder_planner.dart';
import '../services/auth_service.dart';
import '../services/caregiver_management_service.dart';
import 'caregiver_management_page.dart';
import 'medication_app.dart';

/// Ekranın hangi veriyle çalıştığı.
enum PatientDataMode {
  /// Liste henüz okunmadı.
  yukleniyor,

  /// Supabase yapılandırılmamış veya oturum yok; temsili liste gösteriliyor.
  demo,

  /// Liste hastanın sunucudaki kaydından geldi.
  sunucu,

  /// Sunucuya gidildi ama liste alınamadı. DEMO'ya düşülmez.
  hata,
}

/// Ekranda gösterilen tek doz satırı.
///
/// Hem DEMO hem sunucu kaydı bu modele dönüşür, böylece arayüz tek bir
/// listeyle çalışır.
class DoseItem {
  DoseItem({
    required this.localId,
    required this.label,
    required this.dose,
    required this.time,
    this.medicationId,
    this.isDemo = false,
    this.pharmacistNote,
    this.expiryDate,
    this.lotNumber,
    this.taken = false,
    this.serverConfirmed = false,
  });

  /// Cihazdaki doz kaydı ve hatırlatma kimliği için kullanılan kararlı sayı.
  /// Sunucu kayıtlarında [PatientMedication.reminderId] değeridir.
  final int localId;

  final String label;
  final String dose;

  /// `HH:mm`.
  final String time;

  /// `patient_medications.id`. DEMO satırlarında null'dur.
  final String? medicationId;

  /// Katalog kaydı DEMO ürün olarak işaretliyse true.
  final bool isDemo;
  final String? pharmacistNote;
  final DateTime? expiryDate;
  final String? lotNumber;

  /// Bu cihazda alındı olarak işaretlendi mi.
  bool taken;

  /// Sunucudaki `confirm_dose` çağrısı başarılı oldu mu.
  /// DEMO satırlarında her zaman false kalır.
  bool serverConfirmed;

  /// Kayıt sunucudan geldiyse true.
  bool get sunucudan => medicationId != null;

  /// Saatten türetilen gün bölümü. Bozuk saat "Sabah" sayılır.
  String get period {
    final hour = int.tryParse(time.split(':').first) ?? 0;
    if (hour < 12) return 'Sabah';
    if (hour < 18) return 'Öğle';
    return 'Akşam';
  }

  /// Sunucu kaydından ekran satırı üretir.
  ///
  /// Ürün adı okunamadıysa GTIN gösterilir; "ürün adı yok" demek "ilaç yok"
  /// değildir.
  factory DoseItem.fromMedication(PatientMedication medication) {
    final name = medication.productName?.trim();
    final label = (name == null || name.isEmpty)
        ? 'GTIN ${medication.productGtin}'
        : name;
    final dose = medication.doseLabel.trim();
    return DoseItem(
      localId: medication.reminderId,
      label: label,
      dose: dose.isEmpty ? 'Doz bilgisi girilmemiş' : dose,
      time: medication.scheduledTime,
      medicationId: medication.id,
      isDemo: medication.isDemo,
      pharmacistNote: medication.pharmacistNote,
      expiryDate: medication.expiryDate,
      lotNumber: medication.lotNumber,
    );
  }
}

class PatientPage extends StatefulWidget {
  const PatientPage({
    super.key,
    this.medicationService = const MedicationService(),
    this.authService = const AuthService(),
    this.caregiverManagementService = const CaregiverManagementService(),
  });

  final MedicationService medicationService;
  final AuthService authService;
  final CaregiverManagementService caregiverManagementService;

  @override
  State<PatientPage> createState() => _PatientPageState();
}

class _PatientPageState extends State<PatientPage> {
  final DoseStorage _doseStorage = const DoseStorage();

  PatientDataMode _mode = PatientDataMode.yukleniyor;
  List<DoseItem> doses = <DoseItem>[];
  String? _hataMesaji;

  bool _loadingReminders = true;
  Map<int, String?>? _pendingReminderTimes;
  bool sending = false;
  bool _isLoadingDoses = false;
  bool _reloadDosesRequested = false;

  final Map<int, GlobalKey> _doseKeys = {};
  int? _highlightedDoseId;

  /// DEMO modunda gösterilen temsili liste.
  static List<DoseItem> demoDoses() => <DoseItem>[
    DoseItem(
      localId: 1,
      label: 'Örnek İlaç A',
      dose: '1 tablet · demo',
      time: '08:00',
      isDemo: true,
    ),
    DoseItem(
      localId: 2,
      label: 'Örnek İlaç B',
      dose: '1 tablet · demo',
      time: '09:00',
      isDemo: true,
    ),
    DoseItem(
      localId: 3,
      label: 'Örnek İlaç C',
      dose: '1 tablet · demo',
      time: '13:00',
      isDemo: true,
    ),
    DoseItem(
      localId: 4,
      label: 'Örnek İlaç A',
      dose: '1 tablet · demo',
      time: '20:00',
      isDemo: true,
    ),
  ];

  int _reminderId(DoseItem dose) =>
      NotificationService.dailyReminderId(dose.localId);

  bool? _hasReminder(DoseItem dose) =>
      _pendingReminderTimes?.containsKey(_reminderId(dose));

  String _reminderTime(DoseItem dose) =>
      _pendingReminderTimes?[_reminderId(dose)] ?? dose.time;

  @override
  void initState() {
    super.initState();
    MedicationService.medicationsChanged.addListener(_onMedicationsChanged);

    NotificationService.instance.selectedDoseId.addListener(_onNotificationTap);

    if (!widget.medicationService.sunucuyaHazir) {
      doses = demoDoses();
      _mode = PatientDataMode.demo;
    }

    _loadDoses();
  }

  void _onMedicationsChanged() {
    if (!mounted) return;

    if (!widget.medicationService.sunucuyaHazir) {
      return;
    }

    _loadDoses();
  }

  void _onNotificationTap() {
    if (!mounted) return;

    final notifier = NotificationService.instance.selectedDoseId;
    final doseId = notifier.value;

    if (doseId == null) return;

    if (!doses.any((dose) => dose.localId == doseId)) {
      return;
    }

    setState(() {
      _highlightedDoseId = doseId;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || notifier.value != doseId) return;

      final cardContext = _doseKeys[doseId]?.currentContext;

      if (cardContext == null) return;

      Scrollable.ensureVisible(
        cardContext,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
        alignment: 0.2,
      );

      notifier.value = null;
    });
  }

  @override
  void dispose() {
    NotificationService.instance.selectedDoseId.removeListener(
      _onNotificationTap,
    );

    MedicationService.medicationsChanged.removeListener(_onMedicationsChanged);
    super.dispose();
  }

  /// Listeyi belirler: oturum varsa sunucudan, yoksa DEMO.
  ///
  /// Sunucu hatasında sessizce DEMO'ya düşülmez; kullanıcıya listenin
  /// alınamadığı söylenir.
  Future<void> _loadDoses() async {
    if (!mounted) return;

    if (_isLoadingDoses) {
      _reloadDosesRequested = true;
      return;
    }

    _isLoadingDoses = true;

    try {
      do {
        _reloadDosesRequested = false;

        if (!mounted) return;

        await _loadDosesInternal();
      } while (_reloadDosesRequested && mounted);
    } finally {
      _isLoadingDoses = false;
    }
  }

  Future<void> _loadDosesInternal() async {
    final requestUserId = widget.authService.currentUser?.id;
    setState(() {
      // Elde gösterilecek satır varsa "Yükleniyor" yazısı araya girmesin.
      if (doses.isEmpty) _mode = PatientDataMode.yukleniyor;
      _hataMesaji = null;
    });

    List<DoseItem> yeniListe;
    PatientDataMode yeniMod;
    String? mesaj;

    if (!widget.medicationService.sunucuyaHazir) {
      yeniListe = demoDoses();
      yeniMod = PatientDataMode.demo;
    } else {
      final sonuc = await widget.medicationService.listMedications();
      if (!mounted || widget.authService.currentUser?.id != requestUserId) {
        return;
      }

      if (sonuc.basarili) {
        yeniListe = sonuc.items.map(DoseItem.fromMedication).toList();
        yeniMod = PatientDataMode.sunucu;

        await _syncServerReminders(sonuc.items);
      } else {
        yeniListe = <DoseItem>[];
        yeniMod = PatientDataMode.hata;
        mesaj = sonuc.message ?? 'İlaç listesi getirilemedi.';
      }
    }

    // Bugün onaylanmış dozlar cihazda tutulur. Sunucu modunda bu kayda
    // yalnızca `confirm_dose` başarılı olduktan sonra yazılır.
    final takenIds = await _doseStorage.loadTaken(DateTime.now());
    for (final dose in yeniListe) {
      final onayli = takenIds.contains(dose.localId);
      dose.taken = onayli;
      dose.serverConfirmed = onayli && dose.sunucudan;
    }
    if (!mounted) return;
    setState(() {
      doses = yeniListe;
      _mode = yeniMod;
      _hataMesaji = mesaj;

      _doseKeys.removeWhere(
        (id, key) => !doses.any((dose) => dose.localId == id),
      );
    });

    if (_mode == PatientDataMode.sunucu || _mode == PatientDataMode.demo) {
      _onNotificationTap();
    }

    await _loadReminders();
  }

  Future<void> _syncServerReminders(List<PatientMedication> medications) async {
    final userId = widget.authService.currentUser?.id;

    if (userId == null) return;

    final reminderDoses = <ReminderDose>[];
    final usedIds = <int>{};

    for (final medication in medications) {
      if (!medication.active) continue;

      final time = medication.timeOfDay;

      if (time == null) {
        _showMessage('Geçersiz ilaç saati. Hatırlatmalar güncellenmedi.');
        return;
      }

      if (!usedIds.add(medication.reminderId)) {
        _showMessage('Hatırlatma kimliği çakışması tespit edildi.');
        return;
      }

      reminderDoses.add(
        ReminderDose(
          id: medication.reminderId,
          hour: time.hour,
          minute: time.minute,
          isActive: medication.active,
        ),
      );
    }

    try {
      await NotificationService.instance.syncUserReminders(
        userId: userId,
        doses: reminderDoses,
      );
    } catch (e) {
      debugPrint('Hatırlatmalar güncellenemedi: $e');
      _showMessage('Hatırlatmalar güncellenemedi.');
    }
  }

  Future<void> _loadReminders() async {
    if (!mounted) return;
    setState(() => _loadingReminders = true);
    try {
      final times = await NotificationService.instance.pendingReminderTimes(
        doses.map(_reminderId).toSet(),
      );
      if (!mounted) return;
      _pendingReminderTimes = times;
    } catch (error) {
      debugPrint('Hatırlatma durumu okunamadı: $error');
    } finally {
      if (mounted) setState(() => _loadingReminders = false);
    }
  }

  Future<void> _saveTakenLocally() async {
    final takenIds = doses.where((d) => d.taken).map((d) => d.localId).toSet();
    await _doseStorage.saveTaken(DateTime.now(), takenIds);
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  /// DEMO satırında alındı/geri al. Yalnızca cihazda tutulur.
  Future<void> _toggleDemoDose(DoseItem dose) async {
    final taken = !dose.taken;
    setState(() => dose.taken = taken);
    await _saveTakenLocally();
    if (!taken) return;

    try {
      await NotificationService.instance.cancelSnooze(_reminderId(dose));
    } catch (error) {
      debugPrint('Ertelenen hatırlatma iptal edilemedi: $error');
      _showMessage('Ertelenen hatırlatma iptal edilemedi.');
    }
  }

  /// Sunucu satırında "İçtim". Önce sunucuya yazılır; yazılamazsa satır
  /// onaylanmamış kalır ve kullanıcıya nedeni söylenir.
  ///
  /// `dose_events` yalnızca ekleme kabul ettiği için onayın geri alınması
  /// yoktur; onaylanan satırın düğmesi kapanır.
  Future<void> _confirmServerDose(DoseItem dose) async {
    if (dose.serverConfirmed || sending) return;
    setState(() => sending = true);

    try {
      final sonuc = await widget.medicationService.confirmDose(
        dose.medicationId!,
      );

      if (!mounted) return;

      if (!sonuc.basarili) {
        _showMessage(
          sonuc.message ??
              'Doz onayı sunucuya gönderilemedi; alımı onaylanmadı.',
        );
        return;
      }

      setState(() {
        dose.taken = true;
        dose.serverConfirmed = true;
      });
      await _saveTakenLocally();

      try {
        await NotificationService.instance.cancelSnooze(_reminderId(dose));
      } catch (error) {
        debugPrint('Ertelenen hatırlatma iptal edilemedi: $error');
      }

      _showMessage('${dose.label} için doz onayı sunucuya kaydedildi.');
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> _scheduleReminder(DoseItem dose) async {
    setState(() => sending = true);

    try {
      final currentTime = dose.sunucudan ? dose.time : _reminderTime(dose);

      final parts = currentTime.split(':');
      final selectedTime = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(
          hour: int.tryParse(parts.first) ?? 8,
          minute: parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0,
        ),
        helpText: 'Hatırlatma saati',
      );
      if (!mounted || selectedTime == null) return;

      final time =
          '${selectedTime.hour.toString().padLeft(2, '0')}:'
          '${selectedTime.minute.toString().padLeft(2, '0')}';
      if (dose.sunucudan) {
        final userId = widget.authService.currentUser?.id;

        if (userId == null) {
          _showMessage('Oturum bulunamadı.');
          return;
        }

        final sonuc = await widget.medicationService.setScheduledTime(
          dose.medicationId!,
          time,
        );

        if (!mounted) return;

        if (!sonuc.basarili) {
          _showMessage(sonuc.message ?? 'Saat değişikliği kaydedilemedi.');
          return;
        }

        if (widget.authService.currentUser?.id != userId) {
          return;
        }

        await NotificationService.instance.setUserReminderEnabled(
          userId: userId,
          doseId: dose.localId,
          enabled: true,
        );

        if (!mounted) return;

        await _loadDoses();

        if (!mounted) return;

        _showMessage('Hatırlatma saati kaydedildi: $time');
        return;
      }
      final result = await NotificationService.instance.scheduleDailyMedication(
        id: _reminderId(dose),
        medicationName: dose.label,
        hour: selectedTime.hour,
        minute: selectedTime.minute,
      );

      if (!mounted) return;

      if (result == DailyReminderResult.exact ||
          result == DailyReminderResult.approximate) {
        if (time != currentTime) {
          await NotificationService.instance.cancelSnooze(_reminderId(dose));
        }

        if (!mounted) return;

        _pendingReminderTimes?[_reminderId(dose)] = time;
      }

      if (!mounted) return;

      final message = switch (result) {
        DailyReminderResult.exact =>
          '${dose.label} için günlük hatırlatma saat $time için kuruldu.',
        DailyReminderResult.approximate =>
          '${dose.label} için günlük hatırlatma yaklaşık $time için kuruldu. '
              'Kesin alarm izni kapalı olduğundan bildirim gecikebilir.',
        DailyReminderResult.notificationPermissionDenied =>
          'Hatırlatma kurulamadı. Ayarlardan bildirimlere izin verin.',
        DailyReminderResult.unsupportedPlatform =>
          'Günlük hatırlatma bu cihazda desteklenmiyor.',
      };

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Hatırlatma hatası: $e')));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> _cancelReminder(DoseItem dose) async {
    setState(() => sending = true);

    try {
      if (dose.sunucudan) {
        final userId = widget.authService.currentUser?.id;

        if (userId == null) {
          _showMessage('Oturum bulunamadı.');
          return;
        }

        await NotificationService.instance.setUserReminderEnabled(
          userId: userId,
          doseId: dose.localId,
          enabled: false,
        );
      } else {
        await NotificationService.instance.cancelMedication(_reminderId(dose));
      }

      if (!mounted) return;
      _pendingReminderTimes?.remove(_reminderId(dose));

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${dose.label} hatırlatması iptal edildi.')),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('İptal hatası: $e')));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> _testNotification() async {
    setState(() => sending = true);
    try {
      final granted = await NotificationService.instance.showTestNotification();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            granted
                ? 'Deneme bildirimi gönderildi.'
                : 'Bildirim izni verilmedi, bildirim gösterilemedi. Telefon ayarlarından izni açın.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Bildirim denemesi başarısız: $e')),
      );
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  /// Başlığın altındaki açıklama satırı.
  String get _altBaslik => switch (_mode) {
    PatientDataMode.yukleniyor => 'İlaç listeniz getiriliyor...',
    PatientDataMode.demo =>
      'Aşağıdaki kayıtlar örnektir, gerçek hasta verisi değildir.',
    PatientDataMode.sunucu => 'Bu liste sunucudaki kaydınızdan geldi.',
    PatientDataMode.hata => 'İlaç listesi getirilemedi.',
  };

  /// Sayfanın altındaki sınır notu. Her modda farklı.
  String get _altNot => switch (_mode) {
    PatientDataMode.sunucu =>
      'Not: Doz onayları sunucuya yazılır. Yakına bildirim gönderimi '
          'henüz yoktur.',
    PatientDataMode.hata =>
      'Not: Liste alınamadığı için hiçbir doz durumu gösterilmiyor. '
          'Bu, ilacınız yok anlamına gelmez.',
    _ =>
      'Not: DEMO modunda doz onayları yalnızca bu cihazda tutulur, '
          'sunucuya yazılmaz ve yakına bildirim gönderilmez.',
  };

  @override
  Widget build(BuildContext context) {
    final taken = doses.where((d) => d.taken).length;
    final gosterilecekBolumler = [
      'Sabah',
      'Öğle',
      'Akşam',
    ].where((p) => doses.any((d) => d.period == p)).toList();

    return RefreshIndicator(
      onRefresh: _loadDoses,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 104),
        children: [
          Text(
            'Bugünün ilaçları',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 6),
          Text(
            _altBaslik,
            style: const TextStyle(color: Color(0xFF526783), fontSize: 15),
          ),
          const SizedBox(height: 18),
          if (_mode == PatientDataMode.yukleniyor)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Center(
                child: Text(
                  'Yükleniyor...',
                  style: TextStyle(color: Color(0xFF526783)),
                ),
              ),
            ),
          if (_mode == PatientDataMode.hata) _hataKarti(),
          if (_mode == PatientDataMode.sunucu && doses.isEmpty)
            _bosListeKarti(),
          if (doses.isNotEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Row(
                  children: [
                    const Icon(Icons.today_outlined, color: kBlue, size: 32),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Bugün $taken / ${doses.length} doz onaylandı',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ...gosterilecekBolumler.map(
            (period) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 18, 0, 10),
                  child: Text(
                    period,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                ...doses.where((d) => d.period == period).map(_doseKarti),
              ],
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 52,
            child: OutlinedButton.icon(
              key: const Key('patient_manage_caregivers_button'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => CaregiverManagementPage(
                    service: widget.caregiverManagementService,
                  ),
                ),
              ),
              icon: const Icon(Icons.group_add_outlined),
              label: const Text(
                'Yakın Yönetimi ve Davet',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: sending ? null : _testNotification,
            icon: const Icon(Icons.notifications_active_outlined),
            label: const Text('Telefonuma deneme bildirimi gönder'),
          ),
          const SizedBox(height: 12),
          Text(
            _altNot,
            style: const TextStyle(color: Color(0xFF526783), fontSize: 13),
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
                  _hataMesaji ?? 'İlaç listesi getirilemedi.',
                  style: const TextStyle(fontSize: 16),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 50,
            child: FilledButton.tonalIcon(
              onPressed: sending ? null : _loadDoses,
              icon: const Icon(Icons.refresh),
              label: const Text('Tekrar dene'),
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
          Icon(Icons.inbox_outlined, color: Color(0xFF526783), size: 30),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'İlaç listeniz boş. Karekod okutarak ilaç ekleyebilirsiniz.',
              style: TextStyle(fontSize: 16),
            ),
          ),
        ],
      ),
    ),
  );

  /// Satırın durum metni. "alınmadı" yerine "alımı onaylanmadı" kullanılır.
  String _durumMetni(DoseItem dose) {
    if (dose.sunucudan) {
      return dose.serverConfirmed
          ? 'Doz onayı sunucuya kaydedildi'
          : 'Alımı onaylanmadı';
    }
    return dose.taken
        ? 'Alındı olarak işaretlendi (demo)'
        : 'Alımı onaylanmadı (demo)';
  }

  Widget _doseKarti(DoseItem dose) {
    final onayli = dose.taken;
    final sunucuda = dose.sunucudan;

    return Card(
      key: _doseKeys.putIfAbsent(dose.localId, () => GlobalKey()),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: _highlightedDoseId == dose.localId
              ? kBlue
              : const Color(0xFFE1E9F3),
          width: _highlightedDoseId == dose.localId ? 2.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              decoration: BoxDecoration(
                color: onayli
                    ? const Color(0xFFE2F5EB)
                    : const Color(0xFFEAF2FD),
                borderRadius: BorderRadius.circular(12),
              ),
              width: 53,
              height: 53,
              child: Icon(
                onayli ? Icons.check_circle : Icons.medication,
                color: onayli ? const Color(0xFF14794D) : kBlue,
                size: 30,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    dose.label,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Doz saati: ${dose.time} · ${dose.dose}',
                    style: const TextStyle(fontSize: 14),
                  ),
                  if (dose.isDemo && sunucuda)
                    const Text(
                      'DEMO ürün kaydı',
                      style: TextStyle(fontSize: 13, color: Color(0xFF526783)),
                    ),
                  if (dose.expiryDate != null || dose.lotNumber != null)
                    ExpansionTile(
                      key: ValueKey('package_details_${dose.localId}'),
                      tilePadding: EdgeInsets.zero,
                      title: const Text('İlaç detayları'),
                      children: [
                        if (dose.expiryDate != null)
                          ListTile(
                            title: const Text('Son kullanma tarihi'),
                            subtitle: Text(
                              '${dose.expiryDate!.day.toString().padLeft(2, '0')}.'
                              '${dose.expiryDate!.month.toString().padLeft(2, '0')}.'
                              '${dose.expiryDate!.year}',
                            ),
                          ),
                        if (dose.lotNumber != null)
                          ListTile(
                            title: const Text('Lot / Parti numarası'),
                            subtitle: Text(dose.lotNumber!),
                          ),
                        if (dose.expiryDate != null &&
                            dose.expiryDate!.isBefore(
                              DateUtils.dateOnly(DateTime.now()),
                            ))
                          const ListTile(
                            leading: Icon(
                              Icons.warning_amber,
                              color: Colors.red,
                            ),
                            title: Text(
                              'Son kullanma tarihi geçmiş görünüyor.',
                              style: TextStyle(color: Colors.red),
                            ),
                            subtitle: Text(
                              'Kullanmadan önce eczacınıza danışın.',
                            ),
                          ),
                      ],
                    ),
                  if (dose.pharmacistNote != null &&
                      dose.pharmacistNote!.trim().isNotEmpty)
                    Container(
                      key: ValueKey('pharmacist_note_${dose.localId}'),
                      margin: const EdgeInsets.only(top: 8, bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF4D6),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'Etkileşim kontrolü notu:\n${dose.pharmacistNote!}',
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF92400E),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),

                  if (_hasReminder(dose) == true)
                    Text(
                      'Hatırlatma: ${_reminderTime(dose)}',
                      style: const TextStyle(fontSize: 13),
                    ),
                  Text(
                    _durumMetni(dose),
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF526783),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            PopupMenuButton<String>(
              enabled: !sending && !_loadingReminders,
              icon: Icon(
                _hasReminder(dose) == true
                    ? Icons.notifications
                    : Icons.notifications_outlined,
              ),
              tooltip: _hasReminder(dose) == true
                  ? 'Hatırlatma kurulu'
                  : 'İlaç hatırlatması',
              onSelected: (value) async {
                if (value == 'schedule') {
                  await _scheduleReminder(dose);
                } else if (value == 'cancel') {
                  await _cancelReminder(dose);
                }
              },
              itemBuilder: (context) {
                final scheduled = _hasReminder(dose);
                return [
                  PopupMenuItem(
                    value: 'schedule',
                    child: Text(
                      scheduled == true
                          ? 'Hatırlatma saatini değiştir'
                          : 'Hatırlatma kur',
                    ),
                  ),
                  if (scheduled != false)
                    const PopupMenuItem(
                      value: 'cancel',
                      child: Text('Hatırlatmayı iptal et'),
                    ),
                ];
              },
            ),
            SizedBox(
              height: 50,
              child: FilledButton.tonal(
                // Sunucudaki onay geri alınamaz; onaylanan satırda düğme kapanır.
                onPressed: sunucuda
                    ? (dose.serverConfirmed || sending
                          ? null
                          : () => _confirmServerDose(dose))
                    : () => _toggleDemoDose(dose),
                child: Text(
                  sunucuda
                      ? (dose.serverConfirmed ? 'Onaylandı' : 'İçtim')
                      : (dose.taken ? 'Geri al' : 'İçtim'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
