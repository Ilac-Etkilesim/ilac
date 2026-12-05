import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/services/device_token_service.dart';

/// Testlerde Supabase yerine kullanılan sahte kaynak.
class FakeDeviceTokenSource implements DeviceTokenSource {
  FakeDeviceTokenSource({this.upsertError, this.deleteError});

  final Object? upsertError;
  final Object? deleteError;

  String? yazilanUserId;
  String? yazilanToken;
  String? yazilanPlatform;
  String? silinenToken;
  int upsertSayisi = 0;
  int deleteSayisi = 0;

  @override
  Future<void> upsertToken({
    required String userId,
    required String token,
    required String platform,
  }) async {
    upsertSayisi++;
    if (upsertError != null) throw upsertError!;
    yazilanUserId = userId;
    yazilanToken = token;
    yazilanPlatform = platform;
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
    test('Token, hesap kimliği ve platform sunucuya yazılır', () async {
      final kaynak = FakeDeviceTokenSource();
      final servis = DeviceTokenService(
        source: kaynak,
        userId: 'hasta-1',
        platform: TargetPlatform.android,
      );

      final sonuc = await servis.registerToken('abc123');

      expect(sonuc.basarili, isTrue);
      expect(kaynak.yazilanUserId, 'hasta-1');
      expect(kaynak.yazilanToken, 'abc123');
      expect(kaynak.yazilanPlatform, 'android');
    });

    test('Token boşluklardan temizlenerek yazılır', () async {
      final kaynak = FakeDeviceTokenSource();
      final servis = DeviceTokenService(source: kaynak, userId: 'h-1');

      await servis.registerToken('  abc123  ');

      expect(kaynak.yazilanToken, 'abc123');
    });

    test('Platform adı iOS için ios döner', () async {
      final kaynak = FakeDeviceTokenSource();
      final servis = DeviceTokenService(
        source: kaynak,
        userId: 'h-1',
        platform: TargetPlatform.iOS,
      );

      await servis.registerToken('abc');

      expect(kaynak.yazilanPlatform, 'ios');
    });

    test('Çıkışta bu cihazın kaydı siliniyor', () async {
      final kaynak = FakeDeviceTokenSource();
      final servis = DeviceTokenService(source: kaynak, userId: 'h-1');

      final sonuc = await servis.removeToken('abc123');

      expect(sonuc.basarili, isTrue);
      expect(kaynak.silinenToken, 'abc123');
    });
  });

  group('Cihaz kaydı — sunucuya gidilmeyen durumlar', () {
    test('Boş token sunucuya gönderilmez, izinYok döner', () async {
      final kaynak = FakeDeviceTokenSource();
      final servis = DeviceTokenService(source: kaynak, userId: 'h-1');

      final sonuc = await servis.registerToken('   ');

      expect(sonuc.status, DeviceTokenStatus.izinYok);
      expect(sonuc.basarili, isFalse);
      expect(kaynak.upsertSayisi, 0);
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
      final servis = DeviceTokenService(source: kaynak, userId: 'h-1');

      final sonuc = await servis.removeToken('');

      expect(sonuc.basarili, isTrue);
      expect(kaynak.deleteSayisi, 0);
    });
  });

  group('Cihaz kaydı — hata yolları', () {
    test('Tablo yoksa sunucuHazirDegil döner, kaydedildi denmez', () async {
      final kaynak = FakeDeviceTokenSource(
        upsertError: Exception(
          'PGRST205: Could not find the table public.device_tokens',
        ),
      );
      final servis = DeviceTokenService(source: kaynak, userId: 'h-1');

      final sonuc = await servis.registerToken('abc');

      expect(sonuc.status, DeviceTokenStatus.sunucuHazirDegil);
      expect(sonuc.basarili, isFalse);
      expect(sonuc.message, contains('henüz hazır'));
      expect(sonuc.message, contains('bildirim gönderilemeyebilir'));
    });

    test('Ağ hatasında kaydedildi denmez', () async {
      final kaynak = FakeDeviceTokenSource(
        upsertError: Exception('SocketException: Failed host lookup'),
      );
      final servis = DeviceTokenService(source: kaynak, userId: 'h-1');

      final sonuc = await servis.registerToken('abc');

      expect(sonuc.status, DeviceTokenStatus.sunucuHatasi);
      expect(sonuc.message, contains('tamamlanmadı'));
    });

    test('Yetki hatasında oturumGerekli döner', () async {
      final kaynak = FakeDeviceTokenSource(
        upsertError: Exception('42501 permission denied for table'),
      );
      final servis = DeviceTokenService(source: kaynak, userId: 'h-1');

      final sonuc = await servis.registerToken('abc');

      expect(sonuc.status, DeviceTokenStatus.oturumGerekli);
    });

    test('Silme hatası da yutulmuyor', () async {
      final kaynak = FakeDeviceTokenSource(
        deleteError: Exception('SocketException: Failed host lookup'),
      );
      final servis = DeviceTokenService(source: kaynak, userId: 'h-1');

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
