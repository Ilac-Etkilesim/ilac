import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/services/device_token_service.dart';

/// Testlerde Supabase yerine kullanılan sahte kaynak.
class FakeDeviceTokenSource implements DeviceTokenSource {
  FakeDeviceTokenSource({
    this.registerError,
    this.deleteError,
    this.outcome = DeviceTokenOutcome.kaydedildi,
  });

  final Object? registerError;
  final Object? deleteError;
  final DeviceTokenOutcome outcome;

  String? yazilanToken;
  String? yazilanPlatform;
  String? silinenToken;
  int registerSayisi = 0;
  int deleteSayisi = 0;

  @override
  Future<DeviceTokenOutcome> registerToken({
    required String token,
    required String platform,
  }) async {
    registerSayisi++;
    if (registerError != null) throw registerError!;
    yazilanToken = token;
    yazilanPlatform = platform;
    return outcome;
  }

  @override
  Future<void> deleteToken(String token) async {
    deleteSayisi++;
    if (deleteError != null) throw deleteError!;
    silinenToken = token;
  }
}

void main() {
  group('Cihaz kaydı — başarılı yol', () {
    test('Token ve platform sunucuya yazılır; hesap kimliği istemciden gitmez', () async {
      final kaynak = FakeDeviceTokenSource();
      final servis = DeviceTokenService(
        source: kaynak,
        platform: TargetPlatform.android,
      );

      final sonuc = await servis.registerToken('abc123');

      expect(sonuc.basarili, isTrue);
      expect(sonuc.outcome, DeviceTokenOutcome.kaydedildi);
      expect(kaynak.yazilanToken, 'abc123');
      expect(kaynak.yazilanPlatform, 'android');
    });

    test('Token başka hesaptan taşındıysa sonuç tasindi olur', () async {
      final kaynak = FakeDeviceTokenSource(outcome: DeviceTokenOutcome.tasindi);
      final servis = DeviceTokenService(source: kaynak);

      final sonuc = await servis.registerToken('abc123');

      expect(sonuc.basarili, isTrue);
      expect(sonuc.outcome, DeviceTokenOutcome.tasindi);
    });

    test('Token boşluklardan temizlenerek yazılır', () async {
      final kaynak = FakeDeviceTokenSource();
      final servis = DeviceTokenService(source: kaynak);

      await servis.registerToken('  abc123  ');

      expect(kaynak.yazilanToken, 'abc123');
    });

    test('Platform adı iOS için ios döner', () async {
      final kaynak = FakeDeviceTokenSource();
      final servis = DeviceTokenService(
        source: kaynak,
        platform: TargetPlatform.iOS,
      );

      await servis.registerToken('abc');

      expect(kaynak.yazilanPlatform, 'ios');
    });

    test('Çıkışta bu cihazın kaydı siliniyor', () async {
      final kaynak = FakeDeviceTokenSource();
      final servis = DeviceTokenService(source: kaynak);

      final sonuc = await servis.removeToken('abc123');

      expect(sonuc.basarili, isTrue);
      expect(kaynak.silinenToken, 'abc123');
    });
  });

  group('Cihaz kaydı — sunucuya gidilmeyen durumlar', () {
    test('Boş token sunucuya gönderilmez, izinYok döner', () async {
      final kaynak = FakeDeviceTokenSource();
      final servis = DeviceTokenService(source: kaynak);

      final sonuc = await servis.registerToken('   ');

      expect(sonuc.status, DeviceTokenStatus.izinYok);
      expect(sonuc.basarili, isFalse);
      expect(kaynak.registerSayisi, 0);
      expect(sonuc.message, contains('bildirim gönderilemez'));
    });

    test('Kaynak yokken yapilandirilmamis döner', () async {
      const servis = DeviceTokenService();

      final sonuc = await servis.registerToken('abc');

      expect(sonuc.status, DeviceTokenStatus.yapilandirilmamis);
      expect(sonuc.message, contains('yapılandırılmadı'));
    });

    test('Boş token silinmeye çalışılırsa sunucuya gidilmez', () async {
      final kaynak = FakeDeviceTokenSource();
      final servis = DeviceTokenService(source: kaynak);

      final sonuc = await servis.removeToken('');

      expect(sonuc.basarili, isTrue);
      expect(kaynak.deleteSayisi, 0);
    });
  });

  group('Cihaz kaydı — hata yolları', () {
    test('Tablo yoksa sunucuHazirDegil döner, kaydedildi denmez', () async {
      final kaynak = FakeDeviceTokenSource(
        registerError: Exception(
          'PGRST205: Could not find the table public.device_tokens',
        ),
      );
      final servis = DeviceTokenService(source: kaynak);

      final sonuc = await servis.registerToken('abc');

      expect(sonuc.status, DeviceTokenStatus.sunucuHazirDegil);
      expect(sonuc.basarili, isFalse);
      expect(sonuc.message, contains('henüz hazır'));
      expect(sonuc.message, contains('bildirim gönderilemeyebilir'));
    });

    test('Fonksiyon sunucuda yoksa (PGRST202) sunucuHazirDegil döner', () async {
      final kaynak = FakeDeviceTokenSource(
        registerError: Exception(
          'PGRST202: Could not find the function public.register_device_token',
        ),
      );
      final servis = DeviceTokenService(source: kaynak);

      final sonuc = await servis.registerToken('abc');

      expect(sonuc.status, DeviceTokenStatus.sunucuHazirDegil);
      expect(sonuc.basarili, isFalse);
    });

    test('Ağ hatasında kaydedildi denmez', () async {
      final kaynak = FakeDeviceTokenSource(
        registerError: Exception('SocketException: Failed host lookup'),
      );
      final servis = DeviceTokenService(source: kaynak);

      final sonuc = await servis.registerToken('abc');

      expect(sonuc.status, DeviceTokenStatus.sunucuHatasi);
      expect(sonuc.message, contains('tamamlanmadı'));
    });

    test('Yetki hatasında oturumGerekli döner', () async {
      final kaynak = FakeDeviceTokenSource(
        registerError: Exception('42501 permission denied for table'),
      );
      final servis = DeviceTokenService(source: kaynak);

      final sonuc = await servis.registerToken('abc');

      expect(sonuc.status, DeviceTokenStatus.oturumGerekli);
    });

    test('Silme hatası da yutulmuyor', () async {
      final kaynak = FakeDeviceTokenSource(
        deleteError: Exception('SocketException: Failed host lookup'),
      );
      final servis = DeviceTokenService(source: kaynak);

      final sonuc = await servis.removeToken('abc');

      expect(sonuc.basarili, isFalse);
      expect(sonuc.message, contains('tamamlanmadı'));
    });
  });

  group('Hata metinleri', () {
    test('Her durum ayrı metin veriyor, hiçbiri başarı ima etmiyor', () {
      final metinler = [
        DeviceTokenService.mapTokenError(Exception('PGRST205 table')),
        DeviceTokenService.mapTokenError(Exception('SocketException')),
        DeviceTokenService.mapTokenError(Exception('42501 permission denied')),
        DeviceTokenService.mapTokenError(Exception('bilinmeyen')),
      ];

      expect(metinler.toSet().length, 4);
      for (final m in metinler) {
        expect(m.toLowerCase(), isNot(contains('kaydedildi')));
        expect(m.toLowerCase(), isNot(contains('başarılı')));
      }
    });
  });
}
