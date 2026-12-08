import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/core/invite_parser.dart';

void main() {
  group('Davet kodu normalizasyonu', () {
    test('Geçerli davet kodu kabul edilir', () {
      expect(normalizeInviteCode('ABCD-EFGH'), 'ABCD-EFGH');
    });

    test('Küçük harfler büyük harfe dönüştürülür', () {
      expect(normalizeInviteCode('abcd-efgh'), 'ABCD-EFGH');
    });

    test('Tiresiz kod kabul edilir', () {
      expect(normalizeInviteCode('ABCDEFGH'), 'ABCD-EFGH');
    });

    test('Boşluk içeren kod kabul edilir', () {
      expect(normalizeInviteCode(' abcd efgh '), 'ABCD-EFGH');
    });

    test('Eksik karakterli kod reddedilir', () {
      expect(normalizeInviteCode('ABC-DEFG'), isNull);
    });

    test('Fazla karakterli kod reddedilir', () {
      expect(normalizeInviteCode('ABCD-EFGHJ'), isNull);
    });

    test('Yasaklı karakterler reddedilir', () {
      for (final character in ['I', 'L', 'O', '0', '1']) {
        expect(
          normalizeInviteCode('ABCD-EFG$character'),
          isNull,
        );
      }
    });

    test('Boş kod reddedilir', () {
      expect(normalizeInviteCode(''), isNull);
    });

    test('Geçerli harf ve rakam kombinasyonu kabul edilir', () {
      expect(normalizeInviteCode('AB23-CD89'), 'AB23-CD89');
    });
  });

  group('Davet QR kodu oluşturma', () {
    test('Geçerli koddan QR içeriği oluşturulur', () {
      expect(
        buildInviteQrPayload('ABCD-EFGH'),
        'ILAC-INVITE:ABCD-EFGH',
      );
    });

    test('Geçersiz koddan QR içeriği oluşturulmaz', () {
      expect(buildInviteQrPayload('123'), isNull);
    });
  });

  group('Davet QR kodu ayrıştırma', () {
    test('Geçerli davet QR kodu ayrıştırılır', () {
      expect(
        parseInviteQr('ILAC-INVITE:ABCD-EFGH'),
        'ABCD-EFGH',
      );
    });

    test('QR içindeki küçük harfler normalleştirilir', () {
      expect(
        parseInviteQr('ILAC-INVITE:abcd-efgh'),
        'ABCD-EFGH',
      );
    });

    test('İlaç DataMatrix içeriği reddedilir', () {
      expect(
        parseInviteQr('(01)08680881023569'),
        isNull,
      );
    });

    test('GTIN numarası reddedilir', () {
      expect(parseInviteQr('08680881023569'), isNull);
    });

    test('Yabancı QR kodu reddedilir', () {
      expect(
        parseInviteQr('https://example.com'),
        isNull,
      );
    });

    test('Öneksiz davet kodu QR olarak kabul edilmez', () {
      expect(parseInviteQr('ABCD-EFGH'), isNull);
    });

    test('Geçersiz davet içeren QR reddedilir', () {
      expect(parseInviteQr('ILAC-INVITE:123'), isNull);
    });

    test('Boş davet içeren QR reddedilir', () {
      expect(parseInviteQr('ILAC-INVITE:'), isNull);
    });

    test('Oluşturulan QR içeriği tekrar ayrıştırılabilir', () {
      final payload = buildInviteQrPayload('ab23 cd89');

      expect(payload, isNotNull);
      expect(parseInviteQr(payload!), 'AB23-CD89');
    });
  });
}