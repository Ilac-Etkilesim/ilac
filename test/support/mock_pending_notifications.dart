import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

void mockPendingNotifications(WidgetTester tester) {
  AndroidFlutterLocalNotificationsPlugin.registerWith();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  final messenger = tester.binding.defaultBinaryMessenger;

  messenger.setMockMethodCallHandler(channel, (call) async {
    return switch (call.method) {
      'initialize' => true,
      'pendingNotificationRequests' => <Map<String, Object?>>[],
      _ => throw StateError('Unexpected notification call: ${call.method}'),
    };
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
}
