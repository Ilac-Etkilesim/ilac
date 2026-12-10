import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/risk_result.dart';

/// `check_drug_risk()` sunucu fonksiyonunu çağıran kaynak (Issue #54).
///
/// Testlerde sahte uygulama verilebilsin, üretimde Supabase kullanılsın diye
/// ayrıştırılmıştır — `CatalogSource` ile aynı kalıp.
abstract class RiskSource {
  /// Ham `jsonb` yanıtı döndürür. Yanıt yoksa null.
  Future<Map<String, dynamic>?> checkDrugRisk(String gtin);
}

/// Supabase RPC üzerinden `check_drug_risk(p_gtin)` çağıran kaynak.
class SupabaseRiskSource implements RiskSource {
  const SupabaseRiskSource(this._client);

  final SupabaseClient _client;

  @override
  Future<Map<String, dynamic>?> checkDrugRisk(String gtin) async {
    final response = await _client.rpc<dynamic>(
      'check_drug_risk',
      params: {'p_gtin': gtin},
    );
    if (response == null) return null;
    if (response is Map) return Map<String, dynamic>.from(response);
    // Beklenmeyen biçim (liste, skaler vb.) — modele null gider,
    // oradan queryFailed olur. "Risk yok" sayılmaz.
    debugPrint('check_drug_risk beklenmeyen yanıt biçimi: ${response.runtimeType}');
    return null;
  }
}

/// Okutulan ürün için etkileşim/aynı etken madde kontrolünü yapan servis
/// (Issue #54).
///
/// Sunucudaki `check_drug_risk()` beş durum döndürür:
/// `product_not_found` · `demo_only` · `not_evaluated` · `same_ingredient` ·
/// `risk_found`. Bunlara ek olarak **sunucuya hiç sorulamama** durumu vardır
/// ve [RiskStatus.queryFailed] ile ayrı tutulur.
///
/// **Tıbbi sınır:** Hiçbir dönüş değeri "ilaç güvenli" veya "etkileşim yok"
/// anlamına gelmez. Kural bulunamaması `not_evaluated`'dır; sorgunun
/// yapılamaması ise bambaşka bir şeydir ve asla "değerlendirildi" sayılmaz.
class RiskService {
  const RiskService({RiskSource? source}) : _sourceOverride = source;

  final RiskSource? _sourceOverride;

  /// Supabase istemcisi başlatılmış mı?
  static bool get isConfigured {
    try {
      Supabase.instance;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Kullanılacak kaynak; Supabase başlatılmamışsa null.
  RiskSource? get source {
    if (_sourceOverride != null) return _sourceOverride;
    try {
      return SupabaseRiskSource(Supabase.instance.client);
    } catch (_) {
      return null;
    }
  }

  /// GTIN için risk kontrolü yapar.
  ///
  /// Hiçbir koşulda istisna fırlatmaz; her hata [RiskStatus.queryFailed]
  /// olarak döner. Supabase yapılandırılmamışsa (DEMO modu) uygulama çalışmaya
  /// devam eder.
  Future<RiskResult> checkGtin(String rawGtin) async {
    final gtin = rawGtin.trim();
    if (gtin.isEmpty) {
      return const RiskResult.queryFailed(
        'Ürün numarası okunamadı; etkileşim kontrolü yapılmadı.',
      );
    }

    final riskSource = source;
    if (riskSource == null) {
      return const RiskResult.queryFailed(
        'Sunucu bağlantısı yapılandırılmadı (DEMO modu). '
        'Etkileşim kontrolü yapılamadı.',
      );
    }

    try {
      final json = await riskSource.checkDrugRisk(gtin);
      return RiskResult.fromJson(json);
    } catch (e) {
      debugPrint('check_drug_risk çağrısı başarısız: $e');
      return RiskResult.queryFailed(mapRiskError(e));
    }
  }

  /// Ağ/oturum hatalarını kullanıcıya gösterilebilir Türkçe metne çevirir.
  ///
  /// Hiçbiri "etkileşim bulunamadı" anlamına gelmez — sorgu yapılamamıştır.
  /// (`auth_service.mapAuthError` ve `catalog_service.mapCatalogError` ile
  /// aynı kalıp.)
  @visibleForTesting
  static String mapRiskError(Object error) {
    final lower = error.toString().toLowerCase();

    if (lower.contains('socketexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('network') ||
        lower.contains('connection refused') ||
        lower.contains('timeout')) {
      return 'Sunucuya bağlanılamadı; etkileşim kontrolü tamamlanamadı. '
          'İnternet bağlantınızı kontrol ediniz.';
    }
    if (lower.contains('authentication required') ||
        lower.contains('jwt') ||
        lower.contains('unauthorized') ||
        lower.contains('permission denied')) {
      return 'Etkileşim kontrolü için oturum gerekiyor; kontrol tamamlanamadı.';
    }
    return 'Etkileşim kontrolü yapılamadı.';
  }
}
