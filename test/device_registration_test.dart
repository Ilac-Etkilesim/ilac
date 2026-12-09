import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/services/auth_service.dart';
import 'package:ilac_yakinlik_takip/services/device_registration.dart';
import 'package:ilac_yakinlik_takip/services/device_token_service.dart';
import 'package:ilac_yakinlik_takip/services/push_token_provider.dart';
import 'package:ilac_yakinlik_takip/ui/medication_app.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/mock_pending_notifications.dart';

/// Sunucuya giden çağrıları kaydeden sahte kaynak.
class FakeTokenSource implements DeviceTokenSource {
  FakeTokenSource({this.registerError, this.deleteError});

  final Object? registerError;
  final Object? deleteError;

  final List<String> kaydedilenler = [];
  final List<String> silinenler = [];

  /// Çağrı sırasını izlemek için ortak günlük.
  List<String>? gunluk;

  @override
  Future<DeviceTokenOutcome> registerToken({
    required String token,
    required String platform,
  }) async {
    kaydedilenler.add('$token|$platform');
    gunluk?.add('kayit');
    if (registerError != null) throw registerError!;
    return DeviceTokenOutcome.kaydedildi;
  }

  @override
  Future<void> deleteToken(String token) async {
    silinenler.add(token);
    gunluk?.add('silme');
    if (deleteError != null) throw deleteError!;
  }
}

DeviceRegistration kayitKatmani({
  required PushTokenProvider provider,
  required FakeTokenSource source,
}) => DeviceRegistration(
  provider: provider,
  tokenService: DeviceTokenService(
    source: source,
    platform: TargetPlatform.android,
  ),
);

class FakeAuthService extends AuthService {
  FakeAuthService({this.gunluk});

  final List<String>? gunluk;
  bool cikisYapildi = false;

  @override
  User? get currentUser => cikisYapildi
      ? null
      : User(
          id: 'kullanici-1',
          appMetadata: const {},
          userMetadata: const {},
          aud: 'authenticated',
          createdAt: '2026-12-09T00:00:00Z',
        );

  @override
  Future<void> signOut() async {
    gunluk?.add('signOut');
    cikisYapildi = true;
  }
}

void main() {
  group('Cihaz kaydı — altyapı kurulu değilken', () {
    test('Sunucuya hiç gidilmez ve hata üretilmez', () async {
      final source = FakeTokenSource();
      final kayit = kayitKatmani(
        provider: const PushTokenYok(),
        source: source,
      );

      final sonuc = await kayit.registerCurrentDevice();

      expect(
        sonuc,
        isNull,
        reason: 'Altyapı yokken sonuç null olmalı; bu bir hata değil.',
      );
      expect(source.kaydedilenler, isEmpty);
      expect(kayit.isConfigured, isFalse);
    });

    test('Token yenileme dinlenmez', () async {
      final source = FakeTokenSource();
      final kayit = kayitKatmani(
        provider: const PushTokenYok(),
        source: source,
      );

      var cagrildi = false;
      kayit.listenTokenRefresh((_) => cagrildi = true);
      await Future<void>.delayed(Duration.zero);

      expect(cagrildi, isFalse);
      expect(source.kaydedilenler, isEmpty);
      await kayit.dispose();
    });
  });

  group('Cihaz kaydı — altyapı kuruluyken', () {
    test('Token sunucuya platformuyla birlikte gider', () async {
      final source = FakeTokenSource();
      final provider = SabitPushTokenProvider('token-abc');
      final kayit = kayitKatmani(provider: provider, source: source);

      final sonuc = await kayit.registerCurrentDevice();

      expect(sonuc, isNotNull);
      expect(sonuc!.basarili, isTrue);
      expect(source.kaydedilenler, ['token-abc|android']);
      expect(kayit.sonToken, 'token-abc');
      await provider.kapat();
    });

    test('Token alınamazsa sunucuya gidilmez', () async {
      final source = FakeTokenSource();
      final provider = SabitPushTokenProvider(null);
      final kayit = kayitKatmani(provider: provider, source: source);

      final sonuc = await kayit.registerCurrentDevice();

      expect(sonuc, isNull);
      expect(source.kaydedilenler, isEmpty);
      await provider.kapat();
    });

    test('Kayıt başarısızsa neden söylenir, başarılı gösterilmez', () async {
      final source = FakeTokenSource(
        registerError: Exception('SocketException: Failed host lookup'),
      );
      final provider = SabitPushTokenProvider('token-abc');
      final kayit = kayitKatmani(provider: provider, source: source);

      final sonuc = await kayit.registerCurrentDevice();

      expect(sonuc, isNotNull);
      expect(sonuc!.basarili, isFalse);
      expect(sonuc.message, isNotNull);
      expect(sonuc.message!.toLowerCase(), isNot(contains('kaydedildi')));
      expect(
        kayit.sonToken,
        isNull,
        reason: 'Başarısız kayıt sonrası token hatırlanmamalı.',
      );
      await provider.kapat();
    });

    test('Token yenilenince yeniden kaydedilir', () async {
      final source = FakeTokenSource();
      final provider = SabitPushTokenProvider('token-abc');
      final kayit = kayitKatmani(provider: provider, source: source);

      await kayit.registerCurrentDevice();

      final sonuclar = <DeviceTokenResult>[];
      kayit.listenTokenRefresh(sonuclar.add);
      provider.yenile('token-yeni');
      await Future<void>.delayed(Duration.zero);

      expect(source.kaydedilenler, [
        'token-abc|android',
        'token-yeni|android',
      ]);
      expect(kayit.sonToken, 'token-yeni');
      expect(sonuclar.single.basarili, isTrue);
      await kayit.dispose();
      await provider.kapat();
    });
  });

  group('Çıkışta kayıt silme', () {
    test('En son kaydedilen token silinir', () async {
      final source = FakeTokenSource();
      final provider = SabitPushTokenProvider('token-abc');
      final kayit = kayitKatmani(provider: provider, source: source);

      await kayit.registerCurrentDevice();
      final sonuc = await kayit.removeCurrentDevice();

      expect(sonuc!.basarili, isTrue);
      expect(source.silinenler, ['token-abc']);
      expect(kayit.sonToken, isNull);
      await provider.kapat();
    });

    test('Hiç kayıt yapılmadıysa silme denenmez', () async {
      final source = FakeTokenSource();
      final provider = SabitPushTokenProvider('token-abc');
      final kayit = kayitKatmani(provider: provider, source: source);

      final sonuc = await kayit.removeCurrentDevice();

      expect(sonuc, isNull);
      expect(source.silinenler, isEmpty);
      await provider.kapat();
    });

    test('Silme başarısızsa sonuç başarısız döner', () async {
      final source = FakeTokenSource(
        deleteError: Exception('SocketException: Failed host lookup'),
      );
      final provider = SabitPushTokenProvider('token-abc');
      final kayit = kayitKatmani(provider: provider, source: source);

      await kayit.registerCurrentDevice();
      final sonuc = await kayit.removeCurrentDevice();

      expect(sonuc!.basarili, isFalse);
      expect(sonuc.message, isNotNull);
      await provider.kapat();
    });
  });

  group('HomeShell bağlantısı', () {
    testWidgets('Çıkışta kayıt silme signOut çağrısından ÖNCE yapılır',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      mockPendingNotifications(tester);

      final gunluk = <String>[];
      final source = FakeTokenSource()..gunluk = gunluk;
      final provider = SabitPushTokenProvider('token-abc');
      final kayit = kayitKatmani(provider: provider, source: source);
      final auth = FakeAuthService(gunluk: gunluk);

      await tester.pumpWidget(
        MaterialApp(
          home: HomeShell(
            isDemoMode: false,
            authService: auth,
            deviceRegistration: kayit,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Giriş sırasında kayıt yapılmış olmalı.
      expect(source.kaydedilenler, ['token-abc|android']);

      await tester.tap(find.byTooltip('Çıkış Yap'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Çıkış Yap'));
      await tester.pumpAndSettle();

      expect(
        gunluk,
        ['kayit', 'silme', 'signOut'],
        reason: 'Silme signOut sonrasına kalırsa JWT düşer, RLS silmeyi '
            'reddeder ve cihaza bildirim gitmeye devam eder.',
      );
      await provider.kapat();
    });

    testWidgets('DEMO modunda cihaz kaydı hiç denenmez', (tester) async {
      SharedPreferences.setMockInitialValues({});
      mockPendingNotifications(tester);

      final source = FakeTokenSource();
      final provider = SabitPushTokenProvider('token-abc');
      final kayit = kayitKatmani(provider: provider, source: source);

      await tester.pumpWidget(
        MaterialApp(
          home: HomeShell(isDemoMode: true, deviceRegistration: kayit),
        ),
      );
      await tester.pumpAndSettle();

      expect(source.kaydedilenler, isEmpty);
      await provider.kapat();
    });
  });
}
