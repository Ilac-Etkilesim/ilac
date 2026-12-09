import 'package:flutter/foundation.dart';

/// Yakının görebildiği bir hasta bağlantısı (Issue #101).
///
/// Kimin hangi hastayı göreceğine istemci karar vermez: `caregiver_links_read`
/// RLS politikası yalnızca `caregiver_id = auth.uid()` satırlarını döndürür ve
/// `profiles_read_own_or_linked` hastanın adını yalnızca `can_view_patient()`
/// doğru dönen (aktif bağlantılı) yakına açar. İzin geri alınınca hem satır
/// aktiflikten çıkar hem de ad okunamaz; bu yüzden liste önbelleğe alınmaz.
@immutable
class LinkedPatient {
  const LinkedPatient({
    required this.linkId,
    required this.patientId,
    this.displayName,
    this.isDemo = false,
  });

  final String linkId;
  final String patientId;

  /// `profiles.display_name`. Hasta adını girmemişse null olabilir.
  final String? displayName;

  /// Örnek kayıtlar için true; arayüz DEMO etiketi gösterir.
  final bool isDemo;

  /// Ekranda gösterilecek ad. Ad yoksa hastayı kimliğiyle anmak yerine
  /// nötr bir metin kullanılır — kısmi kimlik göstermek gizlilik sızdırır.
  String get gosterilecekAd {
    final ad = displayName?.trim();
    return (ad == null || ad.isEmpty) ? 'Adı girilmemiş hasta' : ad;
  }

  /// Satırı modele çevirir. Zorunlu alanı eksik satır için null döner;
  /// tek bozuk satır tüm listeyi düşürmez.
  static LinkedPatient? tryFromJson(Map<String, dynamic> json) {
    final linkId = json['id'];
    final patientId = json['patient_id'];
    if (linkId is! String || patientId is! String) return null;

    final patient = json['patient'];
    final name = patient is Map ? patient['display_name'] as String? : null;

    return LinkedPatient(
      linkId: linkId,
      patientId: patientId,
      displayName: (name == null || name.trim().isEmpty) ? null : name.trim(),
    );
  }
}

/// `patient_daily_summary()` satırının doz durumu (sözleşme: docs/36).
///
/// `notConfirmed` ilacın alınmadığı anlamına **gelmez**; yalnızca uygulamada
/// o doz için onay kaydı olmadığını söyler.
enum DoseSummaryStatus {
  /// `taken` — o gün için "İçtim" kaydı var.
  taken,

  /// `skipped` — o gün için "atla" kaydı var.
  skipped,

  /// `not_confirmed` — saati geçti, kayıt yok.
  notConfirmed,

  /// `upcoming` — saati gelmedi, kayıt yok.
  upcoming,

  /// Bu sürümün tanımadığı yeni bir durum. Gizlenmez; sunucunun gönderdiği
  /// etiketle gösterilir.
  unknown,
}

/// Yakının gördüğü tek bir doz satırı (Issue #101).
///
/// Alanlar `patient_daily_summary(p_patient_id, p_date)` sözleşmesinden gelir.
@immutable
class PatientDoseSummary {
  const PatientDoseSummary({
    required this.patientMedicationId,
    required this.status,
    required this.statusLabel,
    this.productGtin,
    this.productName,
    this.doseLabel,
    this.scheduledTime,
    this.recordedAt,
  });

  final String patientMedicationId;
  final DoseSummaryStatus status;

  /// Ekranda gösterilecek Türkçe metin. **Sunucudan geldiği gibi kullanılır**;
  /// istemci bu metni yeniden yazmaz (docs/36).
  final String statusLabel;

  final String? productGtin;
  final String? productName;
  final String? doseLabel;

  /// `HH:mm` biçiminde planlanan saat. Sunucu `time` tipinden `"08:00:00"`
  /// gönderir; saniye kırpılır.
  final String? scheduledTime;

  /// Doz kaydının zamanı (`taken`/`skipped` ise), yoksa null.
  final DateTime? recordedAt;

  /// Ürün adı boşsa nötr metin; hiçbir koşulda boş satır gösterilmez.
  String get gosterilecekAd {
    final ad = productName?.trim();
    return (ad == null || ad.isEmpty) ? 'Adı bilinmeyen ilaç' : ad;
  }

  static PatientDoseSummary? tryFromJson(Map<String, dynamic> json) {
    final id = json['patient_medication_id'];
    if (id is! String) return null;

    final rawStatus = '${json['status']}'.trim().toLowerCase();
    final status = switch (rawStatus) {
      'taken' => DoseSummaryStatus.taken,
      'skipped' => DoseSummaryStatus.skipped,
      'not_confirmed' => DoseSummaryStatus.notConfirmed,
      'upcoming' => DoseSummaryStatus.upcoming,
      _ => DoseSummaryStatus.unknown,
    };

    final label = (json['status_label'] as String?)?.trim();

    return PatientDoseSummary(
      patientMedicationId: id,
      status: status,
      statusLabel: (label == null || label.isEmpty)
          ? _yedekEtiket(status)
          : label,
      productGtin: _metin(json['product_gtin']),
      productName: _metin(json['product_name']),
      doseLabel: _metin(json['dose_label']),
      scheduledTime: _saat(json['scheduled_time']),
      recordedAt: DateTime.tryParse('${json['recorded_at']}')?.toLocal(),
    );
  }

  /// Sunucu etiketi boş gelirse kullanılacak yedek metin.
  ///
  /// "alınmadı" bilinçli olarak kullanılmaz (CLAUDE.md); onay olmaması ilacın
  /// alınmadığını göstermez.
  static String _yedekEtiket(DoseSummaryStatus status) => switch (status) {
    DoseSummaryStatus.taken => 'Doz onaylandı',
    DoseSummaryStatus.skipped => 'Atlandı olarak işaretlendi',
    DoseSummaryStatus.notConfirmed => 'Alımı onaylanmadı',
    DoseSummaryStatus.upcoming => 'Henüz saati gelmedi',
    DoseSummaryStatus.unknown => 'Durum bilgisi alınamadı',
  };

  static String? _metin(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// `"08:00:00"` → `"08:00"`. Beklenmeyen biçim olduğu gibi bırakılır.
  static String? _saat(Object? value) {
    final metin = _metin(value);
    if (metin == null) return null;
    final parcalar = metin.split(':');
    if (parcalar.length < 2) return metin;
    return '${parcalar[0].padLeft(2, '0')}:${parcalar[1].padLeft(2, '0')}';
  }
}
