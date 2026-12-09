import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/services/auth_service.dart';
import 'package:ilac_yakinlik_takip/services/device_registration.dart';
import 'package:ilac_yakinlik_takip/services/device_token_service.dart';
import 'package:ilac_yakinlik_takip/services/notification_service.dart';
import 'package:ilac_yakinlik_takip/services/push_token_provider.dart';
import 'package:ilac_yakinlik_takip/ui/alert_history_page.dart';
import 'package:ilac_yakinlik_takip/ui/medication_app.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Yakın uyarısı bildirimine dokunulduğunda ekranın açılması ve bildirim
/// izni reddedildiğinde bunun kullanıcıya açıklanması (Issue #74).
void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');

  late bool bildirimIzni;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    NotificationService.instance.resetForTesting();
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    bildirimIzni = true;

    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'areNotificationsEnabled':
        case 'requestNotificationsPermission':
          return bildirimIzni;
        case 'pendingNotificationRequests':
          return <Object?>[];
        default:
          return true;
      }
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    NotificationService.instance.resetForTesting();
  });

  Future<void> ekraniAc(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: HomeShell(
          isDemoMode: false,
          authService: _FakeAuthService(),
          deviceRegistration: DeviceRegistration(
            provider: SabitPushTokenProvider('token-abc'),
            tokenService: DeviceTokenService(
              source: _FakeTokenSource(),
              platform: TargetPlatform.android,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Bildirime dokununca uyarı ekranı açılır ve Yakınım sekmesine '
      'geçilir', (tester) async {
    await ekraniAc(tester);

    expect(find.byType(AlertHistoryPage), findsNothing);

    NotificationService.instance.selectedAlertId.value = 'a-1';
    await tester.pumpAndSettle();

    expect(find.byType(AlertHistoryPage), findsOneWidget);
    NotificationService.instance.selectedAlertId.value = 'a-2';
    await tester.pumpAndSettle();
    expect(find.byType(AlertHistoryPage, skipOffstage: false), findsOneWidget);
    // Kimlik tüketilir; ekran ikinci kez açılmaz.
    expect(NotificationService.instance.selectedAlertId.value, isNull);
  });

  testWidgets('Uygulama bildirimle açıldıysa kimlik ilk karede okunur',
      (tester) async {
    // Köprü arayüzden önce yazar (main.dart).
    NotificationService.instance.selectedAlertId.value = 'a-2';

    await ekraniAc(tester);

    expect(find.byType(AlertHistoryPage), findsOneWidget);
  });

  testWidgets('Bildirim izni reddedilirse sonucu açıkça söylenir',
      (tester) async {
    bildirimIzni = false;

    await ekraniAc(tester);

    expect(find.byKey(const Key('bildirim_izni_reddedildi')), findsOneWidget);
    expect(
      find.textContaining('telefonunuzda görünmez'),
      findsOneWidget,
      reason: 'İzin kapalıyken sunucu bildirimi gönderse de telefon hiçbir '
          'şey göstermez; bunu sessizce geçmek yanıltıcı olurdu.',
    );
  });

  testWidgets('İzin reddi bir sonraki girişte tekrarlanmaz', (tester) async {
    bildirimIzni = false;
    await ekraniAc(tester);
    expect(find.byKey(const Key('bildirim_izni_reddedildi')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await ekraniAc(tester);
    expect(find.byKey(const Key('bildirim_izni_reddedildi')), findsNothing);
  });

  testWidgets('İzin açıkken uyarı gösterilmez', (tester) async {
    await ekraniAc(tester);

    expect(find.byKey(const Key('bildirim_izni_reddedildi')), findsNothing);
  });
}

class _FakeTokenSource implements DeviceTokenSource {
  @override
  Future<DeviceTokenOutcome> registerToken({
    required String token,
    required String platform,
  }) async => DeviceTokenOutcome.kaydedildi;

  @override
  Future<void> deleteToken(String token) async {}
}

class _FakeAuthService extends AuthService {
  @override
  User? get currentUser => User(
        id: 'kullanici-1',
        appMetadata: const {},
        userMetadata: const {},
        aud: 'authenticated',
        createdAt: '2026-12-09T00:00:00Z',
      );
}
