import 'package:flutter/foundation.dart';

/// `alerts` tablosundaki bir olay (Issue #75).
///
/// Olaylar sunucuda üretilir (S7-02, S7-03); istemci yalnızca okur.
enum AlertKind {
  /// `major_interaction`: ciddi şiddetli bilinen etkileşim.
  majorInteraction,

  /// `unconfirmed_dose`: belirlenen sürede doz onayı gelmedi.
  /// Bu, ilacın alınmadığı anlamına gelmez.
  unconfirmedDose,

  /// Bu sürümün tanımadığı yeni bir tür. Gizlenmez, genel olay olarak gösterilir.
  unknown,
}

/// Sunucunun `kind` değerini modele çevirir.
///
/// Hem `alerts` satırları hem de FCM bildiriminin `data.kind` alanı aynı
/// değerleri kullanır (docs/37), bu yüzden eşleme tek yerde tutulur.
AlertKind alertKindFromServer(Object? kind) => switch (kind) {
      'major_interaction' => AlertKind.majorInteraction,
      'unconfirmed_dose' => AlertKind.unconfirmedDose,
      _ => AlertKind.unknown,
    };

@immutable
class AlertEvent {
  const AlertEvent({
    required this.id,
    required this.patientId,
    required this.kind,
    required this.message,
    required this.createdAt,
    this.patientName,
    this.eventKey,
    this.isDemo = false,
  });

  final String id;
  final String patientId;
  final AlertKind kind;

  /// Sunucunun ürettiği `safe_message`.
  final String message;
  final DateTime createdAt;

  /// Yakın görünümünde hangi hastaya ait olduğunu göstermek için.
  final String? patientName;

  /// Sunucudaki olay kimliği (`alerts.event_key`, migration 007).
  ///
  /// Aynı olay hastanın her aktif yakını için ayrı satır olarak yazılır ve
  /// bu satırların hepsi aynı anahtarı taşır. Hasta görünümünde olayı bir kez
  /// göstermek için kullanılır. Sütun yoksa veya boşsa null.
  final String? eventKey;

  /// Tekilleştirme anahtarı: aynı hastanın aynı olayı tek kayıt sayılır.
  /// [eventKey] yoksa satır kimliği kullanılır, yani satır tekilleştirmeye
  /// girmez ve hiçbir olay gizlenmez.
  String get dedupKey => '$patientId|${eventKey ?? id}';

  /// Örnek olaylar için true; arayüz DEMO etiketi gösterir.
  final bool isDemo;

  /// Satırı modele çevirir. Zorunlu alanı eksik satır için null döner;
  /// tek bozuk satır tüm listeyi düşürmez.
  static AlertEvent? tryFromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final patientId = json['patient_id'];
    final created = DateTime.tryParse('${json['created_at']}');
    if (id is! String || patientId is! String || created == null) return null;

    final kind = alertKindFromServer(json['kind']);
    final rawKey = json['event_key'];
    final eventKey =
        rawKey is String && rawKey.trim().isNotEmpty ? rawKey.trim() : null;
    final patient = json['patient'];
    final name = patient is Map ? patient['display_name'] as String? : null;

    return AlertEvent(
      id: id,
      patientId: patientId,
      kind: kind,
      message: (json['safe_message'] as String?)?.trim() ?? '',
      createdAt: created.toLocal(),
      patientName: (name == null || name.trim().isEmpty) ? null : name.trim(),
      eventKey: eventKey,
    );
  }

  /// Kullanıcıya gösterilecek başlık.
  String get title => switch (kind) {
        AlertKind.majorInteraction => 'Ciddi etkileşim uyarısı',
        AlertKind.unconfirmedDose => 'Doz alımı onaylanmadı',
        AlertKind.unknown => 'Bildirim',
      };
}
