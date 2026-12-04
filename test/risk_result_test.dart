import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/models/risk_result.dart';

void main() {
  group('RiskResult.fromJson (#55)', () {
    test('risk_found: şiddet, açıklama, kaynak ve bayraklar okunur', () {
      final r = RiskResult.fromJson({
        'status': 'risk_found',
        'severity': 'major',
        'explanation': 'Kanama riski artabilir.',
        'source': 'Örnek Kaynak',
        'same_ingredient': true,
        'needs_review': false,
      });
      expect(r.status, RiskStatus.riskFound);
      expect(r.severity, RiskSeverity.major);
      expect(r.explanation, 'Kanama riski artabilir.');
      expect(r.source, 'Örnek Kaynak');
      expect(r.sameIngredient, isTrue);
      expect(r.severityLabel, 'Ciddi etkileşim');
    });

    test('same_ingredient: etken madde ve mevcut ürün okunur', () {
      final r = RiskResult.fromJson({
        'status': 'same_ingredient',
        'ingredient': 'Parasetamol',
        'existing_product': 'Örnek İlaç C',
        'message': 'Aynı etken madde zaten listenizde. Eczacınıza danışın.',
        'same_ingredient': true,
        'needs_review': true,
      });
      expect(r.status, RiskStatus.sameIngredient);
      expect(r.ingredient, 'Parasetamol');
      expect(r.existingProduct, 'Örnek İlaç C');
      expect(r.needsReview, isTrue);
    });

    test('diğer sunucu durumları ayrı ayrı eşlenir', () {
      expect(RiskResult.fromJson({'status': 'product_not_found'}).status,
          RiskStatus.productNotFound);
      expect(RiskResult.fromJson({'status': 'demo_only'}).status,
          RiskStatus.demoOnly);
      expect(RiskResult.fromJson({'status': 'not_evaluated'}).status,
          RiskStatus.notEvaluated);
    });

    test('boş veya bilinmeyen yanıt "sorgulanamadı" olur, asla risk yok sayılmaz', () {
      expect(RiskResult.fromJson(null).status, RiskStatus.queryFailed);
      expect(RiskResult.fromJson({'status': 'safe'}).status,
          RiskStatus.queryFailed);
      expect(RiskResult.fromJson({}).status, RiskStatus.queryFailed);
    });

    test('bilinmeyen şiddet "unknown" olur', () {
      final r = RiskResult.fromJson({'status': 'risk_found', 'severity': 'x'});
      expect(r.severity, RiskSeverity.unknown);
    });
  });
}
