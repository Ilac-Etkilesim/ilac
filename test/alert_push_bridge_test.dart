import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/services/alert_push_bridge.dart';
import 'package:ilac_yakinlik_takip/services/notification_service.dart';
import 'package:ilac_yakinlik_takip/services/push_message_source.dart';

/// Issue #74'ün üç senaryosu: ön plan, arka plan ve kapalı uygulama.
/// Bildirimi kimin gösterdiği her durumda ayrı denetlenir (docs/37).
void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');

  final gosterilen = <Map<Object?, Object?>>[];
  final kurulanKanallar = <Map<Object?, Object?>>[];

  const yakinUyarisi = {
    'tur': 'yakin_uyarisi',
    'alert_id': 'a-1',
    'patient_id': 'p-1',
    'kind': 'major_interaction',
  };

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    NotificationService.instance.resetForTesting();
    gosterilen.clear();
    kurulanKanallar.clear();

    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'initialize':
          return true;
        case 'getNotificationAppLaunchDetails':
          return <String, Object?>{'notificationLaunchedApp': false};
        case 'createNotificationChannel':
          kurulanKanallar.add(call.arguments as Map<Object?, Object?>);
          return null;
        case 'show':
          gosterilen.add(call.arguments as Map<Object?, Object?>);
          return null;
        case 'areNotificationsEnabled':
        case 'requestNotificationsPermission':
          return true;
        default:
          throw StateError('Beklenmeyen çağrı: ${call.method}');
      }
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
    NotificationService.instance.resetForTesting();
  });

  test('ön planda gelen uyarı bildirimi uygulama gösterir', () async {
    final kaynak = SahtePushMessageSource();
    final kopru = AlertPushBridge(source: kaynak, hasSession: () => true);
    await kopru.start();

    kaynak.onPlandaGeldi(yakinUyarisi);
    await Future<void>.delayed(Duration.zero);

    expect(gosterilen, hasLength(1));
    final bildirim = gosterilen.single;
    expect(bildirim['title'], 'Yakın uyarısı (DEMO)');
    expect(bildirim['body'], contains('etkileşim kaydı'));
    expect(bildirim['id'], NotificationService.alertNotificationId('a-1'));

    // Aynı uyarı ikinci kez gelirse bildirim yerine geçsin diye tag = alert_id.
    final android = bildirim['platformSpecifics'] as Map<Object?, Object?>;
    expect(android['tag'], 'a-1');
    expect(android['channelId'], NotificationService.yakinUyariKanaliId);

    await kopru.dispose();
    await kaynak.kapat();
  });

  test('oturum kapalıyken mesaj ve dokunuş atlanır', () async {
    final kaynak = SahtePushMessageSource();
    final kopru = AlertPushBridge(source: kaynak, hasSession: () => false);
    await kopru.start();
    kaynak.onPlandaGeldi(yakinUyarisi);
    kaynak.bildirimeDokunuldu(yakinUyarisi);
    await Future<void>.delayed(Duration.zero);
    expect(gosterilen, isEmpty);
    expect(NotificationService.instance.selectedAlertId.value, isNull);
    await kopru.dispose();
    await kaynak.kapat();
  });

  test('kanal açılışta oluşturulur; yoksa Android varsayılana düşürür',
      () async {
    final kaynak = SahtePushMessageSource();
    final kopru = AlertPushBridge(source: kaynak, hasSession: () => true);
    await kopru.start();

    expect(kurulanKanallar, hasLength(1));
    expect(
      kurulanKanallar.single['id'],
      NotificationService.yakinUyariKanaliId,
    );

    await kopru.dispose();
    await kaynak.kapat();
  });

  test('arka plandaki bildirime dokunulunca İKİNCİ bildirim gösterilmez',
      () async {
    final kaynak = SahtePushMessageSource();
    final kopru = AlertPushBridge(source: kaynak, hasSession: () => true);
    await kopru.start();

    kaynak.bildirimeDokunuldu(yakinUyarisi);
    await Future<void>.delayed(Duration.zero);

    // Bildirimi Android zaten gösterdi; burada yalnızca yön belirlenir.
    expect(gosterilen, isEmpty);
    expect(NotificationService.instance.selectedAlertId.value, 'a-1');

    await kopru.dispose();
    await kaynak.kapat();
  });

  test('uygulama kapalıyken dokunulan bildirim açılışta okunur', () async {
    final kaynak = SahtePushMessageSource(baslangicMesaji: yakinUyarisi);
    final kopru = AlertPushBridge(source: kaynak, hasSession: () => true);

    await kopru.start();

    expect(gosterilen, isEmpty);
    expect(NotificationService.instance.selectedAlertId.value, 'a-1');

    await kopru.dispose();
    await kaynak.kapat();
  });

  test('altyapı kurulu değilse köprü hiç kurulmaz', () async {
    final kaynak = SahtePushMessageSource(
      configured: false,
      baslangicMesaji: yakinUyarisi,
    );
    final kopru = AlertPushBridge(source: kaynak, hasSession: () => true);

    await kopru.start();

    expect(kurulanKanallar, isEmpty);
    expect(gosterilen, isEmpty);
    expect(NotificationService.instance.selectedAlertId.value, isNull);

    await kopru.dispose();
    await kaynak.kapat();
  });

  test('yakın uyarısı olmayan veri mesajı bildirim göstermez', () async {
    final kaynak = SahtePushMessageSource();
    final kopru = AlertPushBridge(source: kaynak, hasSession: () => true);
    await kopru.start();

    kaynak.onPlandaGeldi({'tur': 'baska_sey', 'alert_id': 'a-9'});
    kaynak.bildirimeDokunuldu(const {});
    await Future<void>.delayed(Duration.zero);

    expect(gosterilen, isEmpty);
    expect(NotificationService.instance.selectedAlertId.value, isNull);

    await kopru.dispose();
    await kaynak.kapat();
  });

  test('köprü iki kez kurulsa da tek bildirim gösterilir', () async {
    final kaynak = SahtePushMessageSource();
    final kopru = AlertPushBridge(source: kaynak, hasSession: () => true);
    await kopru.start();
    await kopru.start();

    kaynak.onPlandaGeldi(yakinUyarisi);
    await Future<void>.delayed(Duration.zero);

    expect(gosterilen, hasLength(1));

    await kopru.dispose();
    await kaynak.kapat();
  });

  test('ön planda gösterilen bildirime dokunmak uyarı ekranına yönlendirir',
      () async {
    final kaynak = SahtePushMessageSource();
    final kopru = AlertPushBridge(source: kaynak, hasSession: () => true);
    await kopru.start();

    kaynak.onPlandaGeldi(yakinUyarisi);
    await Future<void>.delayed(Duration.zero);

    final payload = jsonDecode(gosterilen.single['payload'] as String);
    expect(payload['tur'], 'yakin_uyarisi');
    expect(payload['alert_id'], 'a-1');

    await kopru.dispose();
    await kaynak.kapat();
  });

  test('bildirim kimliği hatırlatma aralıklarıyla çakışmaz ve sabittir', () {
    final id = NotificationService.alertNotificationId('a-1');

    expect(id, NotificationService.alertNotificationId('a-1'));
    expect(id, isNot(NotificationService.alertNotificationId('a-2')));
    final sonErteleme = NotificationService.snoozeReminderId(0x3FFFFFFF);
    expect(id, greaterThan(sonErteleme));
    expect(id, inInclusiveRange(0x60000000, 0x6FFFFFFF));
  });
}
