import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/gs1_parser.dart';
import '../models/risk_result.dart';
import '../services/auth_service.dart';
import '../services/caregiver_management_service.dart';
import '../services/caregiver_summary_service.dart';
import '../services/catalog_service.dart';
import '../services/device_registration.dart';
import '../services/device_token_service.dart';
import '../services/medication_service.dart';
import 'add_medication_sheet.dart';
import '../services/risk_service.dart';
import 'alert_history_page.dart';
import 'caregiver_management_page.dart';
import 'caregiver_page.dart';
import 'login_page.dart';
import 'patient_page.dart';
import 'scan_result_sheet.dart';
import 'scanner_page.dart';
import '../services/notification_service.dart';

const kBlue = Color(0xFF2469CE);
const kNavy = Color(0xFF19345E);
const kBackground = Color(0xFFF3F7FC);

class MedicationApp extends StatelessWidget {
  const MedicationApp({
    super.key,
    this.home,
    this.authService = const AuthService(),
    this.catalogService = const CatalogService(),
    this.medicationService = const MedicationService(),
    this.riskService = const RiskService(),
    this.caregiverManagementService = const CaregiverManagementService(),
    this.caregiverSummaryService = const CaregiverSummaryService(),
  });

  /// Test veya özel durumlar için başlangıç ekranı override'ı.
  final Widget? home;
  final AuthService authService;
  final CatalogService catalogService;
  final MedicationService medicationService;
  final RiskService riskService;
  final CaregiverManagementService caregiverManagementService;
  final CaregiverSummaryService caregiverSummaryService;

  @override
  Widget build(BuildContext context) {
    // Başlangıç ekranını belirle:
    // 1. Parametre olarak home verildiyse onu kullan.
    // 2. Supabase yapılandırılmamışsa (publishable key boşsa veya demo modunda) -> doğrudan HomeShell(isDemoMode: true).
    // 3. Supabase yapılandırılmış ve oturum açıksa -> HomeShell(isDemoMode: false).
    // 4. Supabase yapılandırılmış ama oturum yoksa -> LoginPage().
    final Widget initialScreen =
        home ??
        (!AuthService.isConfigured
            ? HomeShell(
                isDemoMode: true,
                catalogService: catalogService,
                medicationService: medicationService,
                riskService: riskService,
                caregiverManagementService: caregiverManagementService,
                caregiverSummaryService: caregiverSummaryService,
              )
            : (authService.isAuthenticated
                ? HomeShell(
                    isDemoMode: false,
                    catalogService: catalogService,
                    medicationService: medicationService,
                    riskService: riskService,
                    caregiverManagementService: caregiverManagementService,
                    caregiverSummaryService: caregiverSummaryService,
                  )
                : const LoginPage()));

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'İlaç ve Yakınlık Takibi',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: kBlue,
          surface: Colors.white,
        ),
        scaffoldBackgroundColor: kBackground,
        appBarTheme: const AppBarTheme(
          backgroundColor: kBackground,
          foregroundColor: kNavy,
          centerTitle: false,
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(
            side: const BorderSide(color: Color(0xFFE1E9F3)),
            borderRadius: BorderRadius.circular(20),
          ),
        ),
        textTheme: const TextTheme(
          headlineSmall: TextStyle(fontWeight: FontWeight.bold, color: kNavy),
          titleLarge: TextStyle(fontWeight: FontWeight.w700, color: kNavy),
          titleMedium: TextStyle(fontWeight: FontWeight.w700, color: kNavy),
        ),
      ),
      home: initialScreen,
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    this.isDemoMode = true,
    this.authService = const AuthService(),
    this.catalogService = const CatalogService(),
    this.medicationService = const MedicationService(),
    this.riskService = const RiskService(),
    this.caregiverManagementService = const CaregiverManagementService(),
    this.caregiverSummaryService = const CaregiverSummaryService(),
    this.deviceRegistration,
  });

  final bool isDemoMode;
  final AuthService authService;
  final CatalogService catalogService;
  final MedicationService medicationService;
  final RiskService riskService;
  final CaregiverManagementService caregiverManagementService;
  final CaregiverSummaryService caregiverSummaryService;

  /// Cihaz bildirim kaydı (Issue #74). Verilmezse varsayılan kurulur;
  /// varsayılan sağlayıcı altyapı kurulu olmadığı için kayıt denemez.
  final DeviceRegistration? deviceRegistration;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int selectedIndex = 0;
  bool _alertHistoryOpen = false;

  late final DeviceRegistration _deviceRegistration =
      widget.deviceRegistration ?? DeviceRegistration();

  @override
  void initState() {
    super.initState();
    final userId = widget.authService.currentUser?.id;

    if (userId != null && !widget.isDemoMode) {
      NotificationService.instance.allowUserReminders(userId);

      _registerDevice();
      _deviceRegistration.listenTokenRefresh(_showDeviceTokenResult);
    }

    NotificationService.instance.selectedDoseId.addListener(_onNotificationTap);

    NotificationService.instance.selectedAlertId
        .addListener(_onAlertNotificationTap);

    // Uygulama bildirime dokunularak açıldıysa kimlik köprü tarafından
    // zaten yazılmıştır; dinleyici bu durumda tetiklenmez.
    if (NotificationService.instance.selectedAlertId.value != null) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _onAlertNotificationTap());
    }

    if (NotificationService.instance.selectedDoseId.value != null) {
      selectedIndex = 0;
    }
  }

  /// Girişte cihazı bildirim için kaydeder.
  ///
  /// Sonuç null ise kayıt bilinçli olarak atlanmıştır (bildirim altyapısı
  /// kurulu değil); bu bir arıza değildir ve kullanıcıya söylenmez.
  Future<void> _registerDevice() async {
    final sonuc = await _deviceRegistration.registerCurrentDevice();
    if (sonuc == null || !mounted) return;
    _showDeviceTokenResult(sonuc);

    if (sonuc.basarili) await _bildirimIzniniDogrula();
  }

  /// Cihaz kaydı yapıldıysa bildirim iznini bir kez ister ve reddedilmişse
  /// bunun sonucunu açıkça söyler (Issue #74 kabul kriteri).
  ///
  /// İzin yalnızca burada istenir. Android sistem diyaloğunu kullanıcıya bir
  /// kez gösterdiği için, hatırlatma kurulumundaki istekle art arda iki
  /// diyalog çıkmaz. İzin kapalıyken sunucu bildirimi yine gönderir, FCM
  /// yine kabul eder — ama telefon hiçbir şey göstermez; bunu sessizce
  /// geçmek kullanıcıya uyarıların geleceğini düşündürürdü.
  Future<void> _bildirimIzniniDogrula() async {
    bool? izin;
    try {
      izin = await NotificationService.instance.bildirimIzniIste();
    } catch (e) {
      debugPrint('Bildirim izni sorulamadı: $e');
      return;
    }

    if (!mounted || izin == null) return;
    final userId = widget.authService.currentUser?.id;
    if (userId == null) return;
    final key = 'bildirim_izni_uyarisi_$userId';
    final prefs = await SharedPreferences.getInstance();
    if (!mounted || widget.authService.currentUser?.id != userId) return;
    if (izin) {
      if (prefs.containsKey(key)) await prefs.remove(key);
      return;
    }
    if (prefs.getBool(key) == true) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        key: Key('bildirim_izni_reddedildi'),
        duration: Duration(seconds: 8),
        content: Text(
          'Bildirim izni kapalı. Takip ettiğiniz kişiyle ilgili uyarılar '
          'telefonunuzda görünmez; uygulamayı açıp Uyarı Geçmişi\'nden '
          'bakmanız gerekir. İzni telefon ayarlarından açabilirsiniz.',
        ),
      ),
    );
    await prefs.setBool(key, true);
  }

  /// Cihaz kaydı başarısızsa nedenini söyler.
  ///
  /// Kaydı yapılmamış cihaza bildirim gitmez; bunu sessizce geçmek
  /// kullanıcıya bildirim alacağını düşündürürdü (docs/26).
  void _showDeviceTokenResult(DeviceTokenResult sonuc) {
    if (!mounted || sonuc.basarili) return;
    final mesaj = sonuc.message;
    if (mesaj == null) return;

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(mesaj)));
  }

  void _onNotificationTap() {
    if (!mounted) return;

    if (NotificationService.instance.selectedDoseId.value == null) {
      return;
    }

    setState(() {
      selectedIndex = 0;
    });
  }

  /// Yakın uyarısı bildirimine dokunulduğunda uyarı ekranını açar.
  ///
  /// Bildirimdeki `alert_id` yalnızca yön gösterir: ekran listeyi sunucudan
  /// yeniden okur, yani yetkisi olmayan bir uyarı bildirimle açılamaz.
  void _onAlertNotificationTap() {
    final alertId = NotificationService.instance.selectedAlertId.value;
    if (!mounted || alertId == null) return;

    // Kimlik tüketildi; aynı dokunuş ekranı ikinci kez açmasın.
    NotificationService.instance.selectedAlertId.value = null;

    if (widget.authService.currentUser == null || widget.isDemoMode) return;
    setState(() => selectedIndex = 1);

    _openAlertHistory();
  }

  Future<void> _openAlertHistory() async {
    if (_alertHistoryOpen) return;
    _alertHistoryOpen = true;
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => const AlertHistoryPage()),
      );
    } finally {
      _alertHistoryOpen = false;
    }
  }

  @override
  void dispose() {
    NotificationService.instance.selectedDoseId.removeListener(
      _onNotificationTap,
    );

    NotificationService.instance.selectedAlertId
        .removeListener(_onAlertNotificationTap);

    _deviceRegistration.dispose();

    super.dispose();
  }

  Future<void> _scan() async {
    final code = await Navigator.of(
      context,
    ).push<String?>(MaterialPageRoute(builder: (_) => const ScannerPage()));
    if (!mounted || code == null) return;

    final scanResult = parseGs1DataMatrix(code);
    final gtin = scanResult?.gtin;
    final CatalogResult lookupResult;
    if (gtin == null) {
      lookupResult = const CatalogResult(
        status: CatalogStatus.sorgulanamadi,
        gtin: '',
        reason:
            'Karekoddan standart barkod numarası (GTIN) ayrıştırılamadı. Kod biçimi geçersiz olabilir.',
      );
    } else {
      lookupResult = await widget.catalogService.lookupGtin(gtin);
    }
    if (!mounted) return;

    // "Listeme ekle" yalnızca sunucuya yazabildiğimizde anlamlı; DEMO modunda
    // düğme hiç gösterilmez, çünkü kayıt hiçbir yere gitmez (Issue #62).
    final eklenebilir = widget.medicationService.sunucuyaHazir;
    // Etkileşim kontrolü yalnızca katalogda karşılığı bulunan bir ürün için
    // anlamlıdır (Issue #54). Ürün bulunamadıysa ya da katalog sorgulanamadıysa
    // sunucuya sorulacak bir ürün yok; risk kartı gösterilmez.
    RiskResult? risk;
    if (lookupResult.status == CatalogStatus.bulundu ||
        lookupResult.status == CatalogStatus.degerlendirilmedi) {
      risk = await widget.riskService.checkGtin(lookupResult.gtin);
      if (!mounted) return;
    }

    await ScanResultSheet.show(
      context,
      result: lookupResult,
      scanResult: scanResult,
      risk: risk,
      onRetry: lookupResult.status == CatalogStatus.sorgulanamadi
          ? _scan
          : null,
      onAddToList: eklenebilir
          ? () => _addToList(lookupResult, scanResult: scanResult)
          : null,
    );
  }

  /// Okutulan ürünü hastanın listesine ekler ve liste ekranını tazeler.
  Future<void> _addToList(
    CatalogResult result, {
    Gs1ScanResult? scanResult,
  }) async {
    // Önce sonuç sayfasını kapat, ekleme formu onun yerine açılsın.
    Navigator.of(context).pop();

    final eklendi = await AddMedicationSheet.show(
      context,
      result: result,
      expiryDate: scanResult?.expiryDate,
      lotNumber: scanResult?.lotNumber,
      medicationService: widget.medicationService,
      riskService: widget.riskService,
    );
    if (!mounted || eklendi != true) return;

    // Liste tazelemesi MedicationService.medicationsChanged uzerinden
    // kendiliginden olur; addMedication basarili olunca sinyali artiriyor.
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('İlaç listenize eklendi.')));
  }

  Future<void> _handleSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Çıkış Yap'),
        content: Text(
          widget.isDemoMode
              ? 'Demo modundan çıkıp giriş ekranına dönmek istiyor musunuz?'
              : 'Oturumunuz kapatılacaktır. Emin misiniz?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('İptal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE02424),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Çıkış Yap'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final userId = widget.authService.currentUser?.id;

      try {
        if (userId != null) {
          NotificationService.instance.blockUserReminders(userId);

          await NotificationService.instance.clearUserReminders(userId);
        }
      } catch (e) {
        debugPrint('Hatırlatmalar temizlenemedi: $e');
        if (userId != null) {
          NotificationService.instance.allowUserReminders(userId);

          MedicationService.medicationsChanged.value++;
        }

        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Hatırlatmalar temizlenemedi. '
              'Lütfen tekrar deneyiniz.',
            ),
          ),
        );

        return;
      }

      // Cihaz kaydı çıkıştan ÖNCE silinir: oturum kapandıktan sonra JWT
      // düşer, RLS silmeyi reddeder ve kayıt sunucuda kalır. O durumda
      // kullanıcı çıktıktan sonra bile bu cihaza bildirim gitmeye devam
      // eder (docs/26). Silme başarısız olursa çıkış yine de yapılır —
      // oturumu açık bırakmak daha kötü olurdu — ama kullanıcıya söylenir.
      final cihazSilme = await _deviceRegistration.removeCurrentDevice();

      if (!mounted) return;

      await widget.authService.signOut();
      NotificationService.instance.selectedAlertId.value = null;

      if (!mounted) return;

      if (cihazSilme != null && !cihazSilme.basarili) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Çıkış yapıldı, ancak bu cihazın bildirim kaydı sunucudan '
              'silinemedi. Bu cihaza bildirim gelmeye devam edebilir.',
            ),
          ),
        );
      }

      if (widget.authService.isAuthenticated) {
        if (userId != null) {
          NotificationService.instance.allowUserReminders(userId);

          MedicationService.medicationsChanged.value++;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Oturum kapatılamadı. Lütfen tekrar deneyiniz.'),
          ),
        );

        return;
      }

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginPage()),
        (route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final userEmail = widget.authService.currentUserEmail;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'İlaç ve Yakınlık Takibi',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        actions: [
          if (widget.isDemoMode)
            const Padding(
              padding: EdgeInsets.only(right: 6),
              child: Center(child: Chip(label: Text('DEMO'))),
            )
          else if (userEmail != null)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Center(
                child: Tooltip(
                  message: userEmail,
                  child: Chip(
                    avatar: const Icon(Icons.person, size: 16),
                    label: Text(
                      userEmail.length > 14
                          ? '${userEmail.substring(0, 11)}...'
                          : userEmail,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ),
            ),
          IconButton(
            key: const Key('open_caregiver_management'),
            icon: const Icon(Icons.group_add_outlined),
            tooltip: 'Yakın Yönetimi',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => CaregiverManagementPage(
                  service: widget.caregiverManagementService,
                ),
              ),
            ),
          ),
          IconButton(
            key: const Key('open_alert_history'),
            icon: const Icon(Icons.history_rounded),
            tooltip: 'Uyarı Geçmişi',
            onPressed: _openAlertHistory,
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Çıkış Yap',
            onPressed: _handleSignOut,
          ),
        ],
      ),
      body: IndexedStack(
        index: selectedIndex,
        children: [
          PatientPage(
            medicationService: widget.medicationService,
            caregiverManagementService: widget.caregiverManagementService,
          ),
          CaregiverPage(
            summaryService: widget.caregiverSummaryService,
            authService: widget.authService,
          ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: selectedIndex == 0
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: SizedBox(
                  width: double.infinity,
                  height: 66,
                  child: FloatingActionButton.extended(
                    onPressed: _scan,
                    icon: const Icon(Icons.qr_code_scanner, size: 30),
                    label: const Text(
                      'Karekod / İlaç Okut',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    backgroundColor: kBlue,
                    foregroundColor: Colors.white,
                    elevation: 4,
                  ),
                ),
              ),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (index) => setState(() => selectedIndex = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.medication_outlined),
            label: 'Hasta',
          ),
          NavigationDestination(
            icon: Icon(Icons.family_restroom),
            label: 'Yakınım',
          ),
        ],
      ),
    );
  }
}
