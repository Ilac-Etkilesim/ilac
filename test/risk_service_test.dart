import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/models/risk_result.dart';
import 'package:ilac_yakinlik_takip/services/risk_service.dart';

/// Testlerde Supabase yerine kullanılan sahte risk kaynağı.
class FakeRiskSource implements RiskSource {
  FakeRiskSource({this.response, this.error});

  final Map<String, dynamic>? response;
  final Object? error;

  String? sorulanGtin;

  @override
  Future<Map<String, dynamic>?> checkDrugRisk(String gtin) async {
    sorulanGtin = gtin;
    if (error != null) throw error!;
    return response;
  }
}

const gtin = '99990000000008';

void main() {
  group('RiskService — sunucunun beş durumu', () {
    test('product_not_found', () async {
      final service = RiskService(
        source: FakeRiskSource(response: {'status': 'product_not_found'}),
      );
      final r = await service.checkGtin(gtin);
      expect(r.status, RiskStatus.productNotFound);
    });

    test('demo_only', () async {
      final service = RiskService(
        source: FakeRiskSource(response: {'status': 'demo_only', 'gtin': gtin}),
      );
      final r = await service.checkGtin(gtin);
      expect(r.status, RiskStatus.demoOnly);
    });

    test('not_evaluated — gerekçe modele taşınır', () async {
      final service = RiskService(
        source: FakeRiskSource(response: {
          'status': 'not_evaluated',
          'reason': 'Kayıt yokluğu güvenlik kanıtı değildir',
          'same_ingredient': false,
          'needs_review': true,
        }),
      );
      final r = await service.checkGtin(gtin);

      expect(r.status, RiskStatus.notEvaluated);
      expect(r.reason, contains('güvenlik kanıtı değildir'));
      expect(r.needsReview, isTrue);
    });

    test('same_ingredient — etken madde ve mevcut ürün taşınır', () async {
      final service = RiskService(
        source: FakeRiskSource(response: {
          'status': 'same_ingredient',
          'ingredient': 'Parasetamol',
          'existing_product': 'Örnek İlaç A',
          'same_ingredient': true,
          'needs_review': false,
        }),
      );
      final r = await service.checkGtin(gtin);

      expect(r.status, RiskStatus.sameIngredient);
      expect(r.ingredient, 'Parasetamol');
      expect(r.existingProduct, 'Örnek İlaç A');
      expect(r.sameIngredient, isTrue);
    });

    test('risk_found — şiddet, açıklama ve kaynak taşınır', () async {
      final service = RiskService(
        source: FakeRiskSource(response: {
          'status': 'risk_found',
          'severity': 'major',
          'explanation': 'Birlikte kullanımda kanama riski artar.',
          'source': 'ONC High Priority DDI',
          'same_ingredient': false,
          'needs_review': false,
        }),
      );
      final r = await service.checkGtin(gtin);

      expect(r.status, RiskStatus.riskFound);
      expect(r.severity, RiskSeverity.major);
      expect(r.severityLabel, 'Ciddi etkileşim');
      expect(r.source, 'ONC High Priority DDI');
    });

    test('risk_found olsa da same_ingredient bayrağı kaybolmaz', () async {
      final service = RiskService(
        source: FakeRiskSource(response: {
          'status': 'risk_found',
          'severity': 'moderate',
          'same_ingredient': true,
          'needs_review': true,
        }),
      );
      final r = await service.checkGtin(gtin);

      expect(r.status, RiskStatus.riskFound);
      expect(r.sameIngredient, isTrue);
      expect(r.needsReview, isTrue);
    });
  });

  group('RiskService — sorulamama durumu not_evaluated ile karışmaz', () {
    test('ağ hatası queryFailed döner', () async {
      final service = RiskService(
        source: FakeRiskSource(
          error: Exception('SocketException: Failed host lookup'),
        ),
      );
      final r = await service.checkGtin(gtin);

      expect(r.status, RiskStatus.queryFailed);
      expect(r.status, isNot(RiskStatus.notEvaluated));
      expect(r.reason, contains('bağlanılamadı'));
    });

    test('oturum hatası queryFailed döner', () async {
      final service = RiskService(
        source: FakeRiskSource(error: Exception('Authentication required')),
      );
      final r = await service.checkGtin(gtin);

      expect(r.status, RiskStatus.queryFailed);
      expect(r.reason, contains('oturum'));
    });

    test('boş yanıt queryFailed döner, risk yok sayılmaz', () async {
      final service = RiskService(source: FakeRiskSource(response: null));
      final r = await service.checkGtin(gtin);

      expect(r.status, RiskStatus.queryFailed);
    });

    test('bilinmeyen durum adı queryFailed döner', () async {
      final service = RiskService(
        source: FakeRiskSource(response: {'status': 'beklenmeyen_durum'}),
      );
      final r = await service.checkGtin(gtin);

      expect(r.status, RiskStatus.queryFailed);
    });

    test('Supabase yapılandırılmamışsa istisna değil queryFailed döner',
        () async {
      const service = RiskService();
      final r = await service.checkGtin(gtin);

      expect(r.status, RiskStatus.queryFailed);
      expect(r.reason, contains('DEMO'));
    });

    test('boş GTIN sunucuya hiç sorulmaz', () async {
      final fake = FakeRiskSource(response: {'status': 'risk_found'});
      final service = RiskService(source: fake);
      final r = await service.checkGtin('   ');

      expect(r.status, RiskStatus.queryFailed);
      expect(fake.sorulanGtin, isNull, reason: 'sunucuya istek gitmemeli');
    });

    test('GTIN kırpılarak gönderilir', () async {
      final fake = FakeRiskSource(response: {'status': 'demo_only'});
      final service = RiskService(source: fake);
      await service.checkGtin('  $gtin  ');

      expect(fake.sorulanGtin, gtin);
    });
  });

  group('RiskService — tıbbi dil sınırları', () {
    test('hata metinlerinde "güvenli" veya "etkileşim yok" geçmez', () {
      final mesajlar = [
        RiskService.mapRiskError(Exception('SocketException')),
        RiskService.mapRiskError(Exception('permission denied')),
        RiskService.mapRiskError(Exception('bilinmeyen')),
      ];

      for (final m in mesajlar) {
        final lower = m.toLowerCase();
        expect(lower, isNot(contains('güvenli')));
        expect(lower, isNot(contains('etkileşim yok')));
        expect(lower, isNot(contains('risk yok')));
      }
    });

    test('ağ hatası mesajı kontrolün tamamlanmadığını söyler', () {
      final m = RiskService.mapRiskError(Exception('SocketException'));
      expect(m, contains('tamamlanamadı'));
    });
  });
}
