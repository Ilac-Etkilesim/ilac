import 'package:flutter/foundation.dart';

import 'alert_event.dart';

/// Sunucudan FCM ile gelen yakın uyarısı bildirimi (Issue #74 / S7-05).
///
/// Sözleşme docs/37 "FCM mesajı ve uygulamadan beklenen" bölümündedir:
/// mesajın `data` alanı yalnızca **yön gösterir**; uyarının içeriği
/// uygulamada RLS ile yeniden okunur. Bu yüzden burada ilaç adı ya da
/// hasta bilgisi taşınmaz.
@immutable
class PushAlert {
  const PushAlert({
    required this.alertId,
    required this.patientId,
    required this.kind,
  });

  /// `alerts.id`. Bildirimi tekilleştirmek (Android `tag`) ve dokunulduğunda
  /// hangi uyarının açılacağını bilmek için kullanılır.
  final String alertId;

  /// Uyarının ait olduğu hasta; boş olabilir.
  final String patientId;

  final AlertKind kind;

  /// `data` alanından güvenli ayrıştırma; sözleşmeye uymayan mesaj için null.
  ///
  /// `tur` denetimi bilinçlidir: ileride başka türde veri mesajları gelirse
  /// bu köprü onları yakın uyarısı sanıp bildirim göstermemelidir.
  static PushAlert? fromData(Map<String, dynamic>? data) {
    if (data == null) return null;

    String oku(String anahtar) {
      final deger = data[anahtar];
      return deger is String ? deger.trim() : '';
    }

    if (oku('tur') != 'yakin_uyarisi') return null;

    final alertId = oku('alert_id');
    if (alertId.isEmpty) return null;

    return PushAlert(
      alertId: alertId,
      patientId: oku('patient_id'),
      kind: alertKindFromServer(oku('kind')),
    );
  }

  /// Kilit ekranında görünecek başlık.
  ///
  /// Uygulama arka plandayken bildirimi Android, sunucunun gönderdiği
  /// `notification` alanıyla kendisi gösterir; bu metinler yalnızca
  /// uygulama ön plandayken kullanılır ve docs/37'deki metinlerle
  /// birebir aynıdır ki kullanıcı iki farklı metin görmesin.
  String get title => 'Yakın uyarısı (DEMO)';

  /// Bildirim metni.
  ///
  /// `alerts.safe_message` ilaç adı içerdiği için bildirimde **kullanılmaz**
  /// (docs/28 §4). Ayrıntıyı kullanıcı uygulamayı açınca görür.
  String get body => switch (kind) {
        AlertKind.majorInteraction =>
          'DEMO · Takip ettiğiniz kişi için yeni bir etkileşim kaydı var. '
              'Ayrıntı için uygulamayı açın.',
        AlertKind.unconfirmedDose =>
          'DEMO · Takip ettiğiniz kişinin bir doz onayı kaydedilmedi. '
              'Ayrıntı için uygulamayı açın.',
        AlertKind.unknown =>
          'DEMO · Yeni bir yakın uyarınız var. Ayrıntı için uygulamayı açın.',
      };

  @override
  bool operator ==(Object other) =>
      other is PushAlert &&
      other.alertId == alertId &&
      other.patientId == patientId &&
      other.kind == kind;

  @override
  int get hashCode => Object.hash(alertId, patientId, kind);

  @override
  String toString() => 'PushAlert($alertId, $kind)';
}
