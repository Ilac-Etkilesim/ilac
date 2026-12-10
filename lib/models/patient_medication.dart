import 'package:flutter/foundation.dart';

/// Hastanın sunucudaki ilaç listesindeki tek bir kayıt (`patient_medications`).
///
/// Ortak `MedicationService`'in döndürdüğü modeldir; S5-03 (Gizem, "Listeme
/// ekle") ve S5-06 (Merve, hatırlatma planlama) aynı modeli kullanır.
@immutable
class PatientMedication {
  const PatientMedication({
    required this.id,
    required this.productGtin,
    required this.doseLabel,
    required this.scheduledTime,
    this.productName,
    this.ingredients = const <String>[],
    this.active = true,
    this.isDemo = false,
    this.pharmacistNote,
    this.expiryDate,
    this.lotNumber,
  });

  /// `patient_medications.id` — `confirm_dose` bu değeri ister.
  final String id;

  final String productGtin;

  /// Katalogdaki ürün adı. Katalog okunamadıysa null olabilir; arayüz bu
  /// durumda GTIN göstermelidir ("ürün adı yok" demek "ilaç yok" değildir).
  final String? productName;

  /// Etken madde adları. Boş olması "etken madde yok" değil, **kayıtlı değil**
  /// demektir; etkileşim kontrolü bu durumda tamamlanamaz.
  final List<String> ingredients;

  /// Kullanıcının girdiği doz etiketi (ör. "1 tablet").
  final String doseLabel;

  /// `HH:mm` biçiminde planlanan saat. Merve'nin hatırlatma planlaması bunu
  /// kullanır.
  final String scheduledTime;

  final bool active;

  /// Katalog kaydı DEMO ise true. Arayüz bunu DEMO olarak etiketlemelidir.
  final bool isDemo;

  /// Risk değerlendirmesi tamamlanamadığında kaydedilen eczacı uyarısı.
  /// Uyarı yoksa null olabilir.
  final String? pharmacistNote;
  final DateTime? expiryDate;
  final String? lotNumber;

  /// Bildirim kimliği olarak kullanılacak **kararlı** tam sayı.
  ///
  /// Merve'nin hatırlatma katmanı (`NotificationService.dailyReminderId`,
  /// `cancelMedication`) `int` kimlik istiyor; bu modelin kimliği ise uuid
  /// metnidir. Dart'ın `String.hashCode` değeri çalıştırmalar arasında aynı
  /// kalmayı **garanti etmez**; o kullanılırsa pasife alınan bir ilacın
  /// bildirimi uygulama yeniden başladıktan sonra iptal edilemez.
  ///
  /// Bu yüzden uuid'den FNV-1a ile deterministik bir değer üretilir: aynı
  /// uuid her cihazda, her çalıştırmada aynı sayıyı verir.
  int get reminderId {
    const fnvOffset = 0x811C9DC5;
    const fnvPrime = 0x01000193;
    var hash = fnvOffset;
    for (final code in id.codeUnits) {
      hash ^= code;
      hash = (hash * fnvPrime) & 0xFFFFFFFF;
    }
    // Bildirim kimlikleri pozitif ve 32 bit sınırları içinde olmalı.
    return 0x20000000 | (hash & 0x1FFFFFFF);
  }

  /// `HH:mm` metnini saat/dakikaya çevirir. Biçim bozuksa null döner —
  /// hatırlatma kurulmaz, sessizce yanlış saate kurulmaz.
  ({int hour, int minute})? get timeOfDay {
    final parts = scheduledTime.split(':');
    if (parts.length < 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return null;
    if (h < 0 || h > 23 || m < 0 || m > 59) return null;
    return (hour: h, minute: m);
  }

  /// PostgREST'in iç içe `products(...)` biçiminde döndürdüğü satırı çevirir.
  factory PatientMedication.fromJson(Map<String, dynamic> json) {
    final product = json['products'];
    final productMap = product is Map
        ? Map<String, dynamic>.from(product)
        : null;

    final names = <String>[];
    final seen = <String>{};
    final links = productMap?['product_ingredients'];
    if (links is List) {
      for (final link in links) {
        if (link is! Map) continue;
        final ing = link['ingredients'];
        if (ing is! Map) continue;
        final display = (ing['display_name'] as String?)?.trim();
        final normalized = (ing['normalized_name'] as String?)?.trim();
        final name = (display != null && display.isNotEmpty)
            ? display
            : (normalized ?? '');
        if (name.isEmpty) continue;
        if (!seen.add(name.toLowerCase())) continue;
        names.add(name);
      }
    }

    final rawTime = (json['scheduled_time'] as String?) ?? '';
    // Sunucu "08:00:00" döndürür; arayüz ve hatırlatma için "08:00" yeterli.
    final time = rawTime.length >= 5 ? rawTime.substring(0, 5) : rawTime;

    return PatientMedication(
      id: json['id'] as String,
      productGtin: (json['product_gtin'] as String?) ?? '',
      productName: (productMap?['display_name'] as String?)?.trim(),
      ingredients: names,
      doseLabel: (json['dose_label'] as String?) ?? '',
      scheduledTime: time,
      active: json['active'] != false,
      isDemo: productMap?['is_demo'] == true,
      pharmacistNote: json['pharmacist_note'] as String?,
      expiryDate: DateTime.tryParse(json['expiry_date'] as String? ?? ''),
      lotNumber: json['lot_number'] as String?,
    );
  }
}
