import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/services/caregiver_invite_service.dart';

void main() {
  const service = CaregiverInviteService();

  group('CaregiverInviteService', () {
    test('Boş davet kodu reddedilir', () async {
      final result = await service.acceptInvite('');

      expect(result.isOk, isFalse);
      expect(result.message, 'Geçersiz davet kodu.');
    });

    test('Eksik davet kodu reddedilir', () async {
      final result = await service.acceptInvite('ABCD');

      expect(result.isOk, isFalse);
      expect(result.message, 'Geçersiz davet kodu.');
    });

    test('İlaç GTIN kodu davet olarak kabul edilmez', () async {
      final result = await service.acceptInvite('08680881023569');

      expect(result.isOk, isFalse);
    });

    test('Geçersiz karakter içeren kod reddedilir', () async {
      final result = await service.acceptInvite('ABCD-IO01');

      expect(result.isOk, isFalse);
    });

    test('İlgisiz QR içeriği reddedilir', () async {
      final result = await service.acceptInvite(
        'https://example.com',
      );

      expect(result.isOk, isFalse);
    });

    test('Supabase hazır değilse sahte başarı dönmez', () async {
      final result = await service.acceptInvite('ABCD-2345');

      expect(result.isOk, isFalse);
    });
  });
}