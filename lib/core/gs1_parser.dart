class Gs1ScanResult {
  const Gs1ScanResult({required this.gtin, this.expiryDate, this.lotNumber});

  final String gtin;
  final DateTime? expiryDate;
  final String? lotNumber;

  bool get isExpired => isExpiredOn(DateTime.now());

  bool isExpiredOn(DateTime date) {
    final expiry = expiryDate;
    if (expiry == null) return false;

    final today = DateTime(date.year, date.month, date.day);
    return expiry.isBefore(today);
  }
}

/// GS1 karekodundan GTIN-14 ayrıştırılır (AI 01).
/// Bu işlem ilaç kimliğini veya tıbbi güvenliği doğrulamaz.
String? extractGtin(String? raw) {
  if (raw == null || raw.isEmpty) return null;

  // GS1 sembol tanımlayıcısını kaldır.
  var value = raw.startsWith(']d2') ? raw.substring(3) : raw;

  // Gerçek cihazdan gelen baştaki FNC1/GS karakterlerini temizle.
  // Veri içerisindeki GS ayırıcılarını koru.
  while (value.startsWith('\u001D')) {
    value = value.substring(1);
  }

  if (value.isEmpty) return null;

  // 14 haneden sonra fazladan rakam varsa
  // sessizce yanlış bir GTIN üretmeyelim.
  final labelled = RegExp(r'\(01\)(\d{14})(?!\d)').firstMatch(value);

  if (labelled != null) {
    final gtin = labelled.group(1)!;
    return isValidGtin14(gtin) ? gtin : null;
  }

  if (value.startsWith('01') && value.length >= 16) {
    final gtin = value.substring(2, 16);
    return isValidGtin14(gtin) ? gtin : null;
  }

  return null;
}

/// GS1 AI(17) tarihini YYMMDD biçiminden ayrıştırır.
/// Gün 00 ise ilgili ayın son günü kullanılır.
DateTime? parseGs1ExpiryDate(String? value) {
  if (value == null || !RegExp(r'^\d{6}$').hasMatch(value)) {
    return null;
  }

  final year = 2000 + int.parse(value.substring(0, 2));
  final month = int.parse(value.substring(2, 4));
  final day = int.parse(value.substring(4, 6));

  if (month < 1 || month > 12) return null;

  final lastDay = DateTime(year, month + 1, 0).day;

  if (day > lastDay) return null;

  return DateTime(year, month, day == 0 ? lastDay : day);
}

/// GS1 DataMatrix içerisindeki GTIN, SKT ve lot bilgilerini okur.
/// AI(21) seri numarası ayrıştırma sırasında atlanır.
Gs1ScanResult? parseGs1DataMatrix(String? raw) {
  final gtin = extractGtin(raw);
  if (gtin == null || raw == null) return null;

  // GS1 sembol tanımlayıcısını kaldır.
  var value = raw.startsWith(']d2') ? raw.substring(3) : raw;

  // Baştaki FNC1/GS karakterlerini temizle; veri içindeki GS ayırıcıları
  // değişken uzunluklu alanları (AI 10, 21) bitirdiği için korunur.
  while (value.startsWith('\u001D')) {
    value = value.substring(1);
  }

  String? expiry;
  String? lot;

  // Parantezli GS1 gösterimi.
  if (value.startsWith('(01)')) {
    final matches = RegExp(r'\((\d{2,4})\)([^(\x1D]*)').allMatches(value);

    for (final match in matches) {
      final ai = match.group(1);
      final data = match.group(2)!;

      if (ai == '17') {
        expiry = data;
      } else if (ai == '10') {
        if (data.isNotEmpty && data.length <= 20) {
          lot = data;
        }
      }
    }
  } else {
    // Gerçek cihazdan gelen parantezsiz GS1 verisi.
    var index = 0;

    while (index < value.length) {
      if (value[index] == '\u001D') {
        index++;
        continue;
      }

      if (index + 2 > value.length) break;

      final ai = value.substring(index, index + 2);
      index += 2;

      if (ai == '01') {
        if (index + 14 > value.length) break;
        index += 14;
      } else if (ai == '17' || ai == '11') {
        if (index + 6 > value.length) break;

        final data = value.substring(index, index + 6);

        if (ai == '17') {
          expiry = data;
        }

        index += 6;
      } else if (ai == '10' || ai == '21') {
        final separator = value.indexOf('\u001D', index);
        final end = separator == -1 ? value.length : separator;
        final data = value.substring(index, end);

        if (data.isEmpty || data.length > 20) break;

        if (ai == '10') {
          lot = data;
        }

        index = end;
      } else {
        // Bilinmeyen AI alanında tahmin yürütülmez.
        break;
      }
    }
  }

  return Gs1ScanResult(
    gtin: gtin,
    expiryDate: parseGs1ExpiryDate(expiry),
    lotNumber: lot,
  );
}

/// Elle girilen GTIN'i normalize eder (Issue #7, Öncelik B).
///
/// Boşluk ve tireleri temizler; tam 14 rakam değilse veya kontrol basamağı
/// tutmuyorsa `null` döner. Geçerliyse `'(01)' + gtin` döner ki [extractGtin]
/// onu kamera çıktısıyla aynı yoldan okusun. Elle giriş "doğrulanmış ilaç"
/// anlamına gelmez; yalnızca katalog eşleştirme denemesi içindir.
String? normalizeManualGtin(String input) {
  final cleaned = input.replaceAll(RegExp(r'[\s\-]'), '');

  if (!RegExp(r'^\d{14}$').hasMatch(cleaned)) return null;
  if (!isValidGtin14(cleaned)) return null;

  return '(01)$cleaned';
}

/// GTIN-14 kontrol rakamı denetimi (GS1).
/// Ürün kataloğunda kayıt olduğunu kanıtlamaz.
bool isValidGtin14(String value) {
  if (!RegExp(r'^\d{14}$').hasMatch(value)) return false;

  final digits = value.split('').map(int.parse).toList();
  var sum = 0;

  for (var i = 0; i < 13; i++) {
    sum += digits[i] * (i.isEven ? 3 : 1);
  }

  final expected = (10 - sum % 10) % 10;
  return digits[13] == expected;
}