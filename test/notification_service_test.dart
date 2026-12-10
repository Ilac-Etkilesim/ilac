import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/services/dose_storage.dart';
import 'package:ilac_yakinlik_takip/services/notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ilac_yakinlik_takip/services/reminder_planner.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  final service = NotificationService.instance;

  final reminderId = NotificationService.dailyReminderId(1);
  final scheduled = <int, Map<Object?, Object?>>{};
  late bool notificationsEnabled;
  late bool exactAlarmEnabled;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    notificationsEnabled = true;
    exactAlarmEnabled = true;
    scheduled.clear();
    SharedPreferences.setMockInitialValues({});

    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'initialize':
          return true;
        case 'areNotificationsEnabled':
        case 'requestNotificationsPermission':
          return notificationsEnabled;
        case 'canScheduleExactNotifications':
        case 'requestExactAlarmsPermission':
          return exactAlarmEnabled;
        case 'pendingNotificationRequests':
          return scheduled.entries.map((entry) {
            return <String, Object?>{
              'id': entry.key,
              'title': entry.value['title'],
              'body': entry.value['body'],
              'payload': entry.value['payload'],
            };
          }).toList();
        case 'zonedSchedule':
          final args = call.arguments as Map<Object?, Object?>;
          scheduled[args['id'] as int] = args;
          return null;
        case 'cancel':
          final args = call.arguments as Map<Object?, Object?>;
          scheduled.remove(args['id']);
          return null;
        default:
          throw StateError('Unexpected notification call: ${call.method}');
      }
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  Future<DailyReminderResult> scheduleDaily() =>
      service.scheduleDailyMedication(
        id: reminderId,
        medicationName: 'Örnek İlaç A',
        hour: 8,
        minute: 15,
      );

  test('kesin izinle seçilen saatte günlük hatırlatma planlar', () async {
    expect(await scheduleDaily(), DailyReminderResult.exact);

    final request = scheduled[reminderId]!;
    final details = request['platformSpecifics'] as Map;
    expect(details['scheduleMode'], 'exactAllowWhileIdle');
    expect(request['matchDateTimeComponents'], DateTimeComponents.time.index);
    final payload = jsonDecode(request['payload'] as String) as Map;
    expect(payload['reminderTime'], '08:15');
  });

  test('kesin izin yoksa yaklaşık zamanlama kullanır', () async {
    exactAlarmEnabled = false;

    expect(await scheduleDaily(), DailyReminderResult.approximate);

    final details = scheduled[reminderId]!['platformSpecifics'] as Map;
    expect(details['scheduleMode'], 'inexactAllowWhileIdle');
  });

  test('bildirim izni reddedilirse hatırlatma planlamaz', () async {
    notificationsEnabled = false;

    expect(
      await scheduleDaily(),
      DailyReminderResult.notificationPermissionDenied,
    );
    expect(scheduled, isEmpty);
  });

  test('alındı olarak işaretlenen doz tekrar ertelenmez', () async {
    await scheduleDaily();
    await DoseStorage.instance.saveTaken(DateTime.now(), {1});

    await service.snoozeMedication(
      id: reminderId,
      medicationName: 'Örnek İlaç A',
    );

    expect(scheduled.keys, [reminderId]);
  });

  test('yalnızca erteleme iptal edilince günlük hatırlatma kalır', () async {
    await scheduleDaily();
    await service.snoozeMedication(
      id: reminderId,
      medicationName: 'Örnek İlaç A',
    );

    await service.cancelSnooze(reminderId);

    expect(scheduled.keys, [reminderId]);
  });

  test('iptal, günlük ve ertelenen hatırlatmayı kaldırır', () async {
    await scheduleDaily();
    await service.snoozeMedication(
      id: reminderId,
      medicationName: 'Örnek İlaç A',
    );
    expect(scheduled.keys, unorderedEquals([reminderId, reminderId + 10000]));

    await service.cancelMedication(reminderId);

    expect(scheduled, isEmpty);
  });
  test('Erteleme doz alim onayini degistirmez', () async {
    await scheduleDaily();

    await service.snoozeMedication(
      id: reminderId,
      medicationName: 'Örnek İlaç A',
    );

    final taken = await DoseStorage.instance.loadTaken(
      DateTime.now(),
      refresh: true,
    );

    expect(taken.contains(1), isFalse);

    expect(
      scheduled.containsKey(NotificationService.snoozeReminderId(reminderId)),
      isTrue,
    );
  });

  test('Ayni doz birden fazla ertelenen bildirim olusturmaz', () async {
    await scheduleDaily();

    for (var i = 0; i < 3; i++) {
      await service.snoozeMedication(
        id: reminderId,
        medicationName: 'Örnek İlaç A',
      );
    }

    expect(
      scheduled.keys,
      unorderedEquals([
        reminderId,
        NotificationService.snoozeReminderId(reminderId),
      ]),
    );
  });

  test('Iptal edilen hatirlatma tekrar ertelenemez', () async {
    await scheduleDaily();
    await service.cancelMedication(reminderId);

    await service.snoozeMedication(
      id: reminderId,
      medicationName: 'Örnek İlaç A',
    );

    expect(scheduled, isEmpty);
  });

  test('Gercek ilac adi bildirimde ve payload icinde bulunmaz', () async {
    const medicationName = 'Gizli Ilac Adi';

    await service.scheduleDailyMedication(
      id: reminderId,
      medicationName: medicationName,
      hour: 8,
      minute: 15,
      isDemo: false,
    );

    await service.snoozeMedication(
      id: reminderId,
      medicationName: medicationName,
      isDemo: false,
    );

    expect(scheduled.length, 2);

    for (final request in scheduled.values) {
      expect(request['title'], isNot(contains(medicationName)));
      expect(request['body'], isNot(contains(medicationName)));
      expect(request['payload'], isNot(contains(medicationName)));
    }
  });
  test('Kapali hatirlatma otomatik olarak yeniden kurulmaz', () async {
    final doses = [ReminderDose(id: 1, hour: 8, minute: 15, isActive: true)];

    await service.syncUserReminders(userId: 'user1', doses: doses);

    expect(scheduled.containsKey(reminderId), isTrue);

    await service.setUserReminderEnabled(
      userId: 'user1',
      doseId: 1,
      enabled: false,
    );

    await service.syncUserReminders(userId: 'user1', doses: doses);

    expect(scheduled, isEmpty);
  });

  test('Yeniden acilan hatirlatma planlanir', () async {
    final doses = [ReminderDose(id: 1, hour: 8, minute: 15, isActive: true)];

    await service.setUserReminderEnabled(
      userId: 'user1',
      doseId: 1,
      enabled: false,
    );

    await service.syncUserReminders(userId: 'user1', doses: doses);

    expect(scheduled, isEmpty);

    await service.setUserReminderEnabled(
      userId: 'user1',
      doseId: 1,
      enabled: true,
    );

    await service.syncUserReminders(userId: 'user1', doses: doses);

    expect(scheduled.keys, [reminderId]);
  });
}
