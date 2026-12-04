import 'package:flutter/foundation.dart';

/// Sunucudaki `check_drug_risk()` fonksiyonunun sonucu (Issue #55).
///
/// Bu dosya yalnızca **veri modelidir**: sunucuyu çağıran servis
/// (`check_drug_risk` RPC köprüsü) #54'ün kapsamındadır. Model, fonksiyonun
/// döndürdüğü JSON biçimine birebir uyar; böylece #54 aynı modeli kullanabilir.
///
/// **Tıbbi sınır:** Hiçbir durum "ilaç güvenli" veya "etkileşim yok" anlamına
/// gelmez. Kural bulunamaması [RiskStatus.notEvaluated] olarak gösterilir.
enum RiskStatus {
  /// `product_not_found`: ürün katalogda yok.
  productNotFound,

  /// `demo_only`: demo kayıtlarda etkileşim kontrolü bilerek yapılmaz.
  demoOnly,

  /// `not_evaluated`: kontrol tamamlanamadı (kural yok veya etken madde eksik).
  notEvaluated,

  /// `same_ingredient`: aynı etken madde hastanın listesinde zaten var.
  sameIngredient,

  /// `risk_found`: bilinen bir etkileşim kuralı eşleşti.
  riskFound,

  /// Sunucuya hiç sorulamadı (ağ, oturum veya beklenmeyen yanıt).
  /// [notEvaluated] ile karıştırılmaz.
  queryFailed,
}

/// Etkileşim kuralının şiddeti (`interaction_rules.severity`).
enum RiskSeverity { major, moderate, minor, unknown }

@immutable
class RiskResult {
  const RiskResult({
    required this.status,
    this.severity = RiskSeverity.unknown,
    this.explanation,
    this.source,
    this.sameIngredient = false,
    this.ingredient,
    this.existingProduct,
    this.needsReview = false,
    this.reason,
  });

  /// Sunucuya sorulamadığında kullanılacak sonuç.
  const RiskResult.queryFailed([String? reason])
      : this(status: RiskStatus.queryFailed, reason: reason);

  final RiskStatus status;
  final RiskSeverity severity;

  /// Kuralın kısa açıklaması (yalnızca [RiskStatus.riskFound]).
  final String? explanation;

  /// Kuralın kaynağı (yalnızca [RiskStatus.riskFound]).
  final String? source;

  /// Etkileşim bulunsa bile aynı etken madde uyarısı ayrıca taşınır.
  final bool sameIngredient;

  /// Listede zaten bulunan etken madde ve ürün (yalnızca [RiskStatus.sameIngredient]).
  final String? ingredient;
  final String? existingProduct;

  /// Etken madde verisinden en az biri inceleme bekliyor.
  final bool needsReview;

  /// Sunucunun veya istemcinin açıklaması.
  final String? reason;

  /// `check_drug_risk()` yanıtını modele çevirir. Bilinmeyen veya bozuk yanıt
  /// [RiskStatus.queryFailed] olur; asla "risk yok" sayılmaz.
  factory RiskResult.fromJson(Map<String, dynamic>? json) {
    if (json == null) {
      return const RiskResult.queryFailed('Sunucudan yanıt alınamadı.');
    }
    final status = switch (json['status']) {
      'product_not_found' => RiskStatus.productNotFound,
      'demo_only' => RiskStatus.demoOnly,
      'not_evaluated' => RiskStatus.notEvaluated,
      'same_ingredient' => RiskStatus.sameIngredient,
      'risk_found' => RiskStatus.riskFound,
      _ => null,
    };
    if (status == null) {
      return const RiskResult.queryFailed('Sunucudan beklenmeyen bir yanıt geldi.');
    }
    final severity = switch (json['severity']) {
      'major' => RiskSeverity.major,
      'moderate' => RiskSeverity.moderate,
      'minor' => RiskSeverity.minor,
      _ => RiskSeverity.unknown,
    };
    return RiskResult(
      status: status,
      severity: severity,
      explanation: json['explanation'] as String?,
      source: json['source'] as String?,
      sameIngredient: json['same_ingredient'] == true,
      ingredient: json['ingredient'] as String?,
      existingProduct: json['existing_product'] as String?,
      needsReview: json['needs_review'] == true,
      reason: (json['reason'] ?? json['message']) as String?,
    );
  }

  /// Kullanıcıya gösterilecek şiddet etiketi.
  String get severityLabel => switch (severity) {
        RiskSeverity.major => 'Ciddi etkileşim',
        RiskSeverity.moderate => 'Orta düzey etkileşim',
        RiskSeverity.minor => 'Hafif etkileşim',
        RiskSeverity.unknown => 'Etkileşim',
      };
}
