
import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/core/gs1_parser.dart';

void main() {
  const gtin = '08680881023569';

  group('GS1 son kullanma tarihi', () {
    test('Normal tarih ayrıştırılır', () {
      expect(
        parseGs1ExpiryDate('271231'),
        DateTime(2027, 12, 31),
      );
    });

    test('Gün 00 ise ayın son günü alınır', () {
      expect(
        parseGs1ExpiryDate('270400'),
        DateTime(2027, 4, 30),
      );
    });

    test('Artık yılda Şubat 29 gün', () {
      expect(
        parseGs1ExpiryDate('280200'),
        DateTime(2028, 2, 29),
      );
    });

    test('Normal yılda Şubat 28 gün', () {
      expect(
        parseGs1ExpiryDate('270200'),
        DateTime(2027, 2, 28),
      );
    });

    test('Aralık ayının son günü', () {
      expect(
        parseGs1ExpiryDate('271200'),
        DateTime(2027, 12, 31),
      );
    });

    test('Geçersiz ay reddedilir', () {
      expect(parseGs1ExpiryDate('271301'), isNull);
      expect(parseGs1ExpiryDate('270001'), isNull);
    });

    test('Geçersiz gün reddedilir', () {
      expect(parseGs1ExpiryDate('270431'), isNull);
      expect(parseGs1ExpiryDate('270229'), isNull);
    });

    test('Eksik veya hatalı tarih reddedilir', () {
      expect(parseGs1ExpiryDate('2712'), isNull);
      expect(parseGs1ExpiryDate('ABCDEF'), isNull);
      expect(parseGs1ExpiryDate(null), isNull);
    });
  });

  group('GS1 DataMatrix ayrıştırma', () {
    test('Parantezli GTIN, SKT ve lot okunur', () {
      final result = parseGs1DataMatrix(
        '(01)$gtin(17)271231(10)ABC123',
      );

      expect(result?.gtin, gtin);
      expect(result?.expiryDate, DateTime(2027, 12, 31));
      expect(result?.lotNumber, 'ABC123');
    });

    test('Parantezli veride GTIN ilk alan olmasa da SKT ve lot okunur', () {
      final result = parseGs1DataMatrix('(17)271231(10)ABC123(01)$gtin');

      expect(result?.gtin, gtin);
      expect(result?.expiryDate, DateTime(2027, 12, 31));
      expect(result?.lotNumber, 'ABC123');
    });

    test('Parantezsiz karekod okunur', () {
      final result = parseGs1DataMatrix(
        '01${gtin}1727123110ABC123',
      );

      expect(result?.gtin, gtin);
      expect(result?.expiryDate, DateTime(2027, 12, 31));
      expect(result?.lotNumber, 'ABC123');
    });

    test('GS ayırıcısı ile lot ve seri ayrılır', () {
      final result = parseGs1DataMatrix(
        '01${gtin}10ABC123\u001D21SERIAL123\u001D17271231',
      );

      expect(result?.lotNumber, 'ABC123');
      expect(result?.expiryDate, DateTime(2027, 12, 31));
    });

    test('Sembol tanımlayıcısı ve baştaki GS desteklenir', () {
      final result = parseGs1DataMatrix(
        ']d2\u001D01${gtin}1727123110LOT123',
      );

      expect(result?.gtin, gtin);
      expect(result?.lotNumber, 'LOT123');
      expect(result?.expiryDate, DateTime(2027, 12, 31));
    });

    test('Seri numarası lot ile karıştırılmaz', () {
      final result = parseGs1DataMatrix(
        '(01)$gtin(21)SERIAL123(17)271231',
      );

      expect(result?.lotNumber, isNull);
      expect(result?.expiryDate, DateTime(2027, 12, 31));
    });

    test('Elle girilen GTIN için SKT ve lot zorunlu değildir', () {
      final result = parseGs1DataMatrix('(01)$gtin');

      expect(result?.gtin, gtin);
      expect(result?.expiryDate, isNull);
      expect(result?.lotNumber, isNull);
    });

    test('20 karakterden uzun lot reddedilir', () {
      final result = parseGs1DataMatrix(
        '(01)$gtin(10)123456789012345678901',
      );

      expect(result?.lotNumber, isNull);
    });

    test('Geçersiz GTIN reddedilir', () {
      expect(
        parseGs1DataMatrix(
          '(01)08680881023568(17)271231(10)ABC123',
        ),
        isNull,
      );
    });

    test('İlgisiz QR kodu reddedilir', () {
      expect(
        parseGs1DataMatrix('https://example.com'),
        isNull,
      );
    });
  });

  group('Son kullanma tarihi kontrolü', () {
    test('Geçmiş tarih için uyarı gerekir', () {
      final result = Gs1ScanResult(
        gtin: gtin,
        expiryDate: DateTime(2026, 12, 7),
      );

      expect(
        result.isExpiredOn(DateTime(2026, 12, 8)),
        isTrue,
      );
    });

    test('Bugünkü tarih geçmiş kabul edilmez', () {
      final result = Gs1ScanResult(
        gtin: gtin,
        expiryDate: DateTime(2026, 12, 8),
      );

      expect(
        result.isExpiredOn(DateTime(2026, 12, 8, 15)),
        isFalse,
      );
    });

    test('Gelecek tarih geçmiş kabul edilmez', () {
      final result = Gs1ScanResult(
        gtin: gtin,
        expiryDate: DateTime(2027, 1, 1),
      );

      expect(
        result.isExpiredOn(DateTime(2026, 12, 8)),
        isFalse,
      );
    });

    test('SKT yoksa geçmiş tarih uyarısı verilmez', () {
      const result = Gs1ScanResult(gtin: gtin);

      expect(
        result.isExpiredOn(DateTime(2026, 12, 8)),
        isFalse,
      );
    });
  });
}
