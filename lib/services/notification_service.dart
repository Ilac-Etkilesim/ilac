import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tzdata;
import 'dart:convert';
import 'package:flutter/widgets.dart';

import '../models/push_alert.dart';
import 'dose_storage.dart';
import 'reminder_planner.dart';
import 'reminder_storage.dart';

/// Sprint 0: Yalnızca anlık, test amaçlı yerel bildirim.
/// Planlı hatırlatma ve FCM bu sürümde yoktur.

@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse response) async {
  if (response.actionId != 'snooze_10') return;

  WidgetsFlutterBinding.ensureInitialized();

  final payload = response.payload;
  if (payload == null) return;

  final data = jsonDecode(payload) as Map<String, dynamic>;

  await NotificationService.instance.snoozeMedication(
    id: data['id'] as int,
    medicationName: data['medicationName'] as String? ?? '',
    isDemo: data['isDemo'] as bool? ?? true,
  );
}

enum DailyReminderResult {
  exact,
  approximate,
  notificationPermissionDenied,
  unsupportedPlatform,
}

class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();
  final ValueNotifier<int?> selectedDoseId = ValueNotifier<int?>(null);

  /// Dokunulan yakın uyarısının kimliği (Issue #74).
  ///
  /// Arayüz bunu dinleyip uyarı ekranını açar. Bildirimdeki veri yalnızca
  /// yön gösterir; uyarının içeriği ekranda RLS ile yeniden okunur.
  final ValueNotifier<String?> selectedAlertId = ValueNotifier<String?>(null);

  static const _dailyReminderOffset = 1000;
  static const _snoozeOffset = 10000;
  static const _serverIdStart = 0x20000000;

  /// Yakın uyarısı bildirimlerinin kimlik aralığı.
  ///
  /// Hatırlatma kimlikleri `_serverIdStart` (+ erteleme için bir o kadarı)
  /// ile 0x5FFFFFFF'a kadar uzanır; bu aralık onların üstünde başlar, yani
  /// bir uyarı bildirimi hiçbir hatırlatmanın yerine geçmez.
  static const _pushAlertIdStart = 0x60000000;

  /// Sunucunun gönderdiği bildirim kanalı (docs/37). Kanal uygulamada
  /// oluşturulmazsa Android bildirimi varsayılan kanala düşürür.
  static const yakinUyariKanaliId = 'yakin_uyarilari';
  static const _yakinUyariKanaliAdi = 'Yakın uyarıları';
  static const _yakinUyariKanaliAciklamasi =
      'Takip ettiğiniz kişiyle ilgili etkileşim ve doz onayı uyarıları';

  /// `alert_id` için her çalıştırmada aynı kalan bildirim kimliği.
  ///
  /// Android bildirimi `tag` + kimlik çiftiyle tanır. Dart'ın `hashCode`'u
  /// çalıştırmalar arasında aynı kalmayı garanti etmediği için kimlik
  /// burada sabit bir karma (FNV-1a) ile üretilir: aynı uyarı ikinci kez
  /// ulaşırsa bildirim alt alta iki kez değil, yerine geçerek görünür.
  static int alertNotificationId(String alertId) {
    var hash = 0x811c9dc5;
    for (final kod in alertId.codeUnits) {
      hash = (hash ^ kod) * 0x01000193 & 0xFFFFFFFF;
    }
    return _pushAlertIdStart + (hash & 0x0FFFFFFF);
  }

  static int dailyReminderId(int doseId) {
    if (doseId >= _serverIdStart) {
      return doseId;
    }

    return _dailyReminderOffset + doseId;
  }

  static int snoozeReminderId(int dailyId) {
    if (dailyId >= _serverIdStart) {
      return dailyId + _serverIdStart;
    }

    return dailyId + _snoozeOffset;
  }

  static int doseIdFromReminderId(int dailyId) {
    if (dailyId >= _serverIdStart) {
      return dailyId;
    }

    return dailyId - _dailyReminderOffset;
  }

  Future<bool> _isTakenToday(int id) async {
    final takenIds = await DoseStorage.instance.loadTaken(
      DateTime.now(),
      refresh: true,
    );
    return takenIds.contains(doseIdFromReminderId(id));
  }

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  bool _yakinUyariKanaliHazir = false;
  Future<void> _reminderQueue = Future<void>.value();
  final Set<String> _blockedReminderUsers = <String>{};
  @visibleForTesting
  void resetForTesting() {
    _initialized = false;
    _reminderQueue = Future<void>.value();
    _blockedReminderUsers.clear();
    selectedDoseId.value = null;
    selectedAlertId.value = null;
    _yakinUyariKanaliHazir = false;
  }

  void blockUserReminders(String userId) {
    _blockedReminderUsers.add(userId);
  }

  void allowUserReminders(String userId) {
    _blockedReminderUsers.remove(userId);
  }

  Future<T> _runReminderOperation<T>(Future<T> Function() operation) {
    final result = _reminderQueue.then((_) => operation());

    _reminderQueue = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {},
    );

    return result;
  }

  void _handleNotificationTap(NotificationResponse response) {
    if (response.actionId == 'snooze_10') {
      notificationTapBackground(response);
      return;
    }

    final payload = response.payload;
    if (payload == null) return;

    try {
      final data = jsonDecode(payload);

      if (data is! Map<String, dynamic>) return;

      // Ön planda gösterilen yakın uyarısı bildirimi: doz kimliği taşımaz.
      final uyari = PushAlert.fromData(data);

      if (uyari != null) {
        selectedAlertId.value = uyari.alertId;
        return;
      }

      final id = data['id'];

      if (id is! int || id <= _dailyReminderOffset) return;

      selectedDoseId.value = doseIdFromReminderId(id);
    } catch (e) {
      debugPrint('Bildirim verisi okunamadı: $e');
    }
  }

  Future<void> _prepare() async {
    if (_initialized) return;
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_notification'),
        iOS: DarwinInitializationSettings(),
      ),
      onDidReceiveNotificationResponse: _handleNotificationTap,
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );
    _initialized = true;
  }

  /// İzin verilmişse (veya platformda gerekmiyorsa) bildirimi gösterir ve `true` döner.
  /// Kullanıcı izni reddettiyse bildirim göstermeden `false` döner — çağıran taraf
  /// bunu kullanıcıya açıkça bildirmelidir, "gönderildi" gibi yanıltıcı mesaj vermemelidir.
  Future<void> initialize() async {
    await _prepare();

    final launchDetails = await _plugin.getNotificationAppLaunchDetails();

    if (launchDetails?.didNotificationLaunchApp == true) {
      final response = launchDetails?.notificationResponse;

      if (response != null) {
        _handleNotificationTap(response);
      }
    }
  }

  /// Yakın uyarısı kanalını oluşturur (bir kez yeter).
  ///
  /// Sunucu bildirimi `channel_id: yakin_uyarilari` ile gönderir (docs/37).
  /// Kanal yoksa Android bildirimi varsayılan kanala düşürür; kullanıcı da
  /// bu uyarıları ayarlarda ayrı olarak yönetemez.
  Future<void> ensureYakinUyariKanali() async {
    if (_yakinUyariKanaliHazir) return;
    await _prepare();

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    if (android == null) {
      // Android dışı platform: kanal kavramı yok, tekrar denemeye gerek yok.
      _yakinUyariKanaliHazir = true;
      return;
    }

    try {
      await android.createNotificationChannel(
        const AndroidNotificationChannel(
          yakinUyariKanaliId,
          _yakinUyariKanaliAdi,
          description: _yakinUyariKanaliAciklamasi,
          importance: Importance.high,
        ),
      );
      _yakinUyariKanaliHazir = true;
    } catch (e) {
      // Kanal kurulamazsa bildirim yine gelir, yalnızca varsayılan kanala
      // düşer. Bir sonraki denemede yeniden kurulsun diye işaretlenmez.
      debugPrint('Yakın uyarı kanalı oluşturulamadı: $e');
    }
  }

  /// Bildirim izni şu an açık mı? Android dışı platformda null.
  Future<bool?> bildirimIzniAcikMi() async {
    await _prepare();

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    if (android == null) return null;

    return android.areNotificationsEnabled();
  }

  /// Bildirim iznini ister; zaten verilmişse sistem diyalog göstermez.
  ///
  /// Android bu diyaloğu kullanıcıya ömründe bir kez gösterir, bu yüzden
  /// hatırlatma kurulumundaki istekle art arda iki diyalog çıkmaz.
  /// Dönen değer: izin açık mı. Android dışı platformda null.
  Future<bool?> bildirimIzniIste() async {
    await _prepare();

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    if (android == null) return null;

    if (await android.areNotificationsEnabled() ?? false) return true;

    return await android.requestNotificationsPermission() ?? false;
  }

  /// Uygulama ön plandayken gelen yakın uyarısını gösterir.
  ///
  /// Yalnızca ön plan içindir: arka planda ve kapalı uygulamada bildirimi
  /// Android, sunucunun `notification` alanıyla kendisi gösterir. Burada da
  /// gösterilseydi kullanıcı aynı uyarıyı iki kez görürdü (docs/37).
  ///
  /// Bildirim metni ilaç adı içermez; ayrıntı uygulamada RLS ile okunur.
  /// `tag` olarak `alert_id` verilir: aynı uyarı ikinci kez ulaşırsa
  /// bildirim yerine geçer, alt alta iki bildirim çıkmaz.
  Future<void> showYakinUyarisi(PushAlert uyari) async {
    await ensureYakinUyariKanali();

    await _plugin.show(
      id: alertNotificationId(uyari.alertId),
      title: uyari.title,
      body: uyari.body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          yakinUyariKanaliId,
          _yakinUyariKanaliAdi,
          channelDescription: _yakinUyariKanaliAciklamasi,
          importance: Importance.high,
          priority: Priority.high,
          tag: uyari.alertId,
          visibility: NotificationVisibility.private,
        ),
        iOS: const DarwinNotificationDetails(),
      ),
      payload: jsonEncode({
        'tur': 'yakin_uyarisi',
        'alert_id': uyari.alertId,
        'patient_id': uyari.patientId,
      }),
    );
  }

  Future<bool> showTestNotification() async {
    await _prepare();

    final androidGranted = await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
    if (androidGranted == false) return false;

    final iosGranted = await _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >()
        ?.requestPermissions(alert: true, badge: true, sound: true);
    if (iosGranted == false) return false;

    await _plugin.show(
      id: 101,
      title: 'İlaç Hatırlatıcısı — DEMO',
      body:
          'Bu, test amaçlı bir yerel bildirimdir. Gerçek ilaç planı değildir.',
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'demo_reminders',
          'Demo ilaç hatırlatmaları',
          channelDescription: 'Sprint 0 yerel bildirim denemesi',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
    );
    return true;
  }

  Future<Map<int, DailyReminderResult>> syncUserReminders({
    required String userId,
    required List<ReminderDose> doses,
  }) {
    return _runReminderOperation(
      () => _syncUserRemindersInternal(userId: userId, doses: doses),
    );
  }

  Future<Map<int, DailyReminderResult>> _syncUserRemindersInternal({
    required String userId,
    required List<ReminderDose> doses,
  }) async {
    if (_blockedReminderUsers.contains(userId)) {
      return <int, DailyReminderResult>{};
    }

    if (userId.trim().isEmpty) {
      throw ArgumentError('Kullanıcı kimliği boş olamaz.');
    }

    final storage = ReminderStorage.instance;

    final previousIds = await storage.loadManagedDoseIds(userId);

    final disabledIds = await storage.loadDisabledDoseIds(userId);

    final enabledDoses = doses
        .where((dose) => !disabledIds.contains(dose.id))
        .toList();

    final currentIds = {
      for (final dose in enabledDoses)
        if (dose.isActive) dose.id,
    };

    await storage.saveManagedDoseIds(userId, {...previousIds, ...currentIds});

    final results = await syncReminders(
      doses: enabledDoses,
      managedDoseIds: {...previousIds, ...disabledIds},
    );

    await storage.saveManagedDoseIds(userId, currentIds);

    return results;
  }

  Future<void> setUserReminderEnabled({
    required String userId,
    required int doseId,
    required bool enabled,
  }) {
    return _runReminderOperation(() async {
      if (userId.trim().isEmpty) {
        throw ArgumentError('Kullanıcı kimliği boş olamaz.');
      }

      if (_blockedReminderUsers.contains(userId)) {
        throw StateError('Kullanıcı oturumu aktif değil.');
      }

      await ReminderStorage.instance.setReminderEnabled(
        userId,
        doseId,
        enabled,
      );

      if (!enabled) {
        await cancelMedication(dailyReminderId(doseId));
      }
    });
  }

  Future<void> clearUserReminders(String userId) {
    return _runReminderOperation(() => _clearUserRemindersInternal(userId));
  }

  Future<void> _clearUserRemindersInternal(String userId) async {
    if (userId.trim().isEmpty) {
      throw ArgumentError('Kullanıcı kimliği boş olamaz.');
    }

    final storage = ReminderStorage.instance;

    final doseIds = await storage.loadManagedDoseIds(userId);

    for (final doseId in doseIds) {
      await cancelMedication(dailyReminderId(doseId));
    }

    await storage.clearManagedDoseIds(userId);

    selectedDoseId.value = null;
  }

  Future<Map<int, DailyReminderResult>> syncReminders({
    required List<ReminderDose> doses,
    required Set<int> managedDoseIds,
  }) async {
    await _prepare();

    final allDoseIds = {...managedDoseIds, ...doses.map((dose) => dose.id)};

    final existing = await pendingReminderTimes(
      allDoseIds.map(dailyReminderId).toSet(),
    );

    final plan = ReminderPlanner.createPlan(
      doses: doses,
      existingReminders: {
        for (final entry in existing.entries)
          doseIdFromReminderId(entry.key): entry.value,
      },
    );

    final results = <int, DailyReminderResult>{};

    final activeIds = {
      for (final dose in doses)
        if (dose.isActive) dose.id,
    };

    final idsToCancel = {
      ...plan.toCancel,
      ...allDoseIds.where((id) => !activeIds.contains(id)),
    };

    for (final id in idsToCancel) {
      await cancelMedication(dailyReminderId(id));
    }

    for (final dose in plan.toSchedule) {
      final notificationId = dailyReminderId(dose.id);

      await cancelSnooze(notificationId);

      results[dose.id] = await scheduleDailyMedication(
        id: notificationId,
        medicationName: '',
        hour: dose.hour,
        minute: dose.minute,
        isDemo: dose.id < _serverIdStart,
      );
    }

    return results;
  }

  Future<Map<int, String?>> pendingReminderTimes(Set<int> ids) async {
    await _prepare();
    final requests = await _plugin.pendingNotificationRequests();
    return {
      for (final request in requests)
        if (ids.contains(request.id))
          request.id: _reminderTimeFromPayload(request.payload),
    };
  }

  String? _reminderTimeFromPayload(String? payload) {
    if (payload == null) return null;
    try {
      final data = jsonDecode(payload);
      if (data is! Map<String, dynamic>) return null;
      final time = data['reminderTime'];
      if (time is String &&
          RegExp(r'^(?:[01][0-9]|2[0-3]):[0-5][0-9]$').hasMatch(time)) {
        return time;
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  Future<DailyReminderResult> scheduleDailyMedication({
    required int id,
    required String medicationName,
    required int hour,
    required int minute,
    bool isDemo = true,
  }) async {
    await _prepare();

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    if (android == null) {
      return DailyReminderResult.unsupportedPlatform;
    }

    var granted = await android.areNotificationsEnabled() ?? false;

    if (!granted) {
      granted = await android.requestNotificationsPermission() ?? false;
    }

    if (!granted) {
      return DailyReminderResult.notificationPermissionDenied;
    }

    var exact = await android.canScheduleExactNotifications() ?? false;

    if (!exact) {
      exact = await android.requestExactAlarmsPermission() ?? false;
    }

    final now = tz.TZDateTime.now(tz.local);

    var scheduledDate = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );

    if (!scheduledDate.isAfter(now)) {
      scheduledDate = scheduledDate.add(const Duration(days: 1));
    }

    await _plugin.zonedSchedule(
      id: id,
      title: isDemo ? 'DEMO - İlaç hatırlatması' : 'İlaç hatırlatması',
      body:
          '${isDemo ? 'DEMO: ' : ''}'
          'Saat ${hour.toString().padLeft(2, '0')}:'
          '${minute.toString().padLeft(2, '0')} '
          'için ilaç hatırlatma vaktiniz geldi.'
          '${isDemo ? ' Gerçek ilaç planı değildir.' : ''}',
      scheduledDate: scheduledDate,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'ilac_kanali',
          'İlaç Hatırlatmaları',
          channelDescription: 'Günlük ilaç bildirimleri',
          importance: Importance.max,
          priority: Priority.high,
          actions: [
            AndroidNotificationAction(
              'snooze_10',
              '10 dk sonra hatırlat',
              showsUserInterface: false,
              cancelNotification: true,
            ),
          ],
        ),
      ),
      androidScheduleMode: exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
      payload: jsonEncode({
        'id': id,
        'medicationName': isDemo ? medicationName : '',
        'isDemo': isDemo,
        'reminderTime':
            '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}',
      }),
    );

    return exact ? DailyReminderResult.exact : DailyReminderResult.approximate;
  }

  Future<void> snoozeMedication({
    required int id,
    required String medicationName,
    bool isDemo = true,
  }) async {
    await _prepare();
    final pending = await pendingReminderTimes({id});

    if (!pending.containsKey(id)) {
      return;
    }
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    if (android == null || await _isTakenToday(id)) return;

    final exact = await android.canScheduleExactNotifications() ?? false;

    final scheduledDate = tz.TZDateTime.now(
      tz.local,
    ).add(const Duration(minutes: 10));

    await _plugin.zonedSchedule(
      id: snoozeReminderId(id),
      title: isDemo
          ? 'DEMO - Ertelenen ilaç hatırlatması'
          : 'Ertelenen ilaç hatırlatması',
      body:
          '${isDemo ? 'DEMO: ' : ''}'
          'Saat ${scheduledDate.hour.toString().padLeft(2, '0')}:'
          '${scheduledDate.minute.toString().padLeft(2, '0')} '
          'için ertelenen hatırlatma vaktiniz geldi.'
          '${isDemo ? ' Gerçek ilaç planı değildir.' : ''}',
      scheduledDate: scheduledDate,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'ilac_kanali',
          'İlaç Hatırlatmaları',
          channelDescription: 'Günlük ilaç bildirimleri',
          importance: Importance.max,
          priority: Priority.high,
          actions: [
            AndroidNotificationAction(
              'snooze_10',
              '10 dk sonra hatırlat',
              showsUserInterface: false,
              cancelNotification: true,
            ),
          ],
        ),
      ),
      androidScheduleMode: exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      payload: jsonEncode({
        'id': id,
        'medicationName': isDemo ? medicationName : '',
        'isDemo': isDemo,
      }),
    );

    // The dose can be confirmed while the background action is scheduling.
    final pendingAfterSnooze = await pendingReminderTimes({id});

    if (!pendingAfterSnooze.containsKey(id)) {
      await cancelSnooze(id);
    }
  }

  Future<void> cancelSnooze(int id) async {
    await _prepare();
    await _plugin.cancel(id: snoozeReminderId(id));
  }

  Future<void> cancelMedication(int id) async {
    await _prepare();
    await _plugin.cancel(id: id);
    await cancelSnooze(id);
  }
}
