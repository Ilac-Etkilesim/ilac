import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/services/notification_service.dart';

void mockPendingNotifications(WidgetTester tester) {
  NotificationService.instance.resetForTesting();
  AndroidFlutterLocalNotificationsPlugin.registerWith();

  const channel = MethodChannel('dexterous.com/flutter/local_notifications');

  final messenger = tester.binding.defaultBinaryMessenger;

  final scheduled = <int, Map<String, Object?>>{};

  messenger.setMockMethodCallHandler(channel, (call) async {
    switch (call.method) {
      case 'initialize':
        return true;

      case 'requestNotificationsPermission':
      case 'requestExactAlarmsPermission':
      case 'canScheduleExactNotifications':
      case 'areNotificationsEnabled':
        return true;

      case 'zonedSchedule':
        final args = Map<String, Object?>.from(call.arguments as Map);

        final id = args['id'] as int;

        scheduled[id] = {
          'id': id,
          'title': args['title'],
          'body': args['body'],
          'payload': args['payload'],
        };

        return null;

      case 'pendingNotificationRequests':
        return scheduled.values.toList();

      case 'cancel':
        final args = call.arguments as Map;
        scheduled.remove(args['id']);
        return null;

      case 'cancelAll':
        scheduled.clear();
        return null;

      default:
        throw StateError('Unexpected notification call: ${call.method}');
    }
  });

  addTearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });
}
