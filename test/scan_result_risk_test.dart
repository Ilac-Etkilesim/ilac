import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/models/risk_result.dart';
import 'package:ilac_yakinlik_takip/services/catalog_service.dart';
import 'package:ilac_yakinlik_takip/ui/scan_result_sheet.dart';

/// #55 — Tarama sonucu ekranında risk uyarısı widget testleri.
void main() {
  const found = CatalogResult(
    status: CatalogStatus.bulundu,
    gtin: '08690000000010',
    productName: 'Örnek İlaç A',
    ingredients: [CatalogIngredient(name: 'Örnek Etken A')],
  );

  Future<void> pumpSheet(WidgetTester tester, RiskResult? risk) async {
    await tester.binding.setSurfaceSize(const Size(480, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: ScanResultSheet(result: found, risk: risk)),
    ));
  }

  /// Tıbbi sınır: hiçbir durumda bu ifadeler ekranda geçmemeli.
  void expectNoForbiddenWords(WidgetTester tester) {
    final texts = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => (t.data ?? '').toLowerCase())
        .join(' | ');
    expect(texts.contains('güvenli'), isFalse, reason: texts);
    expect(texts.contains('etkileşim yok'), isFalse, reason: texts);
    expect(texts.contains('doğrulandı'), isFalse, reason: texts);
  }

  testWidgets('risk_found (ciddi): başlık, şiddet, açıklama ve kaynak görünür',
      (tester) async {
    await pumpSheet(
      tester,
      const RiskResult(
        status: RiskStatus.riskFound,
        severity: RiskSeverity.major,
        explanation: 'Birlikte kullanımda kanama riski artabilir.',
        source: 'Örnek Kaynak 2026',
      ),
    );
    expect(find.byKey(const Key('risk_card')), findsOneWidget);
    expect(find.text('Bilinen etkileşim bulundu'), findsOneWidget);
    expect(find.text('Şiddet: Ciddi etkileşim'), findsOneWidget);
    expect(find.text('Birlikte kullanımda kanama riski artabilir.'), findsOneWidget);
    expect(find.text('Kaynak: Örnek Kaynak 2026'), findsOneWidget);
    // Renk tek başına bilgi taşımaz: ikonun da etiketi var.
    expect(find.byIcon(Icons.report_rounded), findsOneWidget);
    expectNoForbiddenWords(tester);
  });

  testWidgets('risk_found + aynı etken madde: iki uyarı birlikte görünür',
      (tester) async {
    await pumpSheet(
      tester,
      const RiskResult(
        status: RiskStatus.riskFound,
        severity: RiskSeverity.moderate,
        sameIngredient: true,
      ),
    );
    expect(find.text('Şiddet: Orta düzey etkileşim'), findsOneWidget);
    expect(find.text('Ayrıca aynı etken madde listenizde zaten var.'), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_rounded), findsWidgets);
    expectNoForbiddenWords(tester);
  });

  testWidgets('same_ingredient: "Aynı etken madde zaten listenizde" gösterilir',
      (tester) async {
    await pumpSheet(
      tester,
      const RiskResult(
        status: RiskStatus.sameIngredient,
        ingredient: 'Parasetamol',
        existingProduct: 'Örnek İlaç C',
      ),
    );
    expect(find.text('Aynı etken madde zaten listenizde'), findsOneWidget);
    expect(find.text('Etken madde: Parasetamol'), findsOneWidget);
    expect(find.text('Listenizdeki ilaç: Örnek İlaç C'), findsOneWidget);
    expectNoForbiddenWords(tester);
  });

  for (final status in [
    RiskStatus.notEvaluated,
    RiskStatus.demoOnly,
    RiskStatus.productNotFound,
    RiskStatus.queryFailed,
  ]) {
    testWidgets('${status.name}: "Kontrol tamamlanamadı" yazar, "etkileşim yok" yazmaz',
        (tester) async {
      await pumpSheet(tester, RiskResult(status: status));
      expect(find.text('Kontrol tamamlanamadı'), findsOneWidget);
      expect(find.byIcon(Icons.help_outline_rounded), findsOneWidget);
      expectNoForbiddenWords(tester);
    });
  }

  testWidgets('not_evaluated: sunucunun "güvenlik" içeren nedeni ekrana basılmaz',
      (tester) async {
    await pumpSheet(
      tester,
      RiskResult.fromJson({
        'status': 'not_evaluated',
        'reason': 'Kayıt yokluğu güvenlik kanıtı değildir',
      }),
    );
    expect(find.textContaining('etkileşim olmadığı anlamına gelmez'), findsOneWidget);
    expectNoForbiddenWords(tester);
  });

  testWidgets('needs_review: "veri inceleme bekliyor" notu ayrıca çıkar',
      (tester) async {
    await pumpSheet(
      tester,
      const RiskResult(status: RiskStatus.notEvaluated, needsReview: true),
    );
    expect(find.byKey(const Key('risk_needs_review')), findsOneWidget);
  });

  testWidgets('risk verilmezse eski bilgilendirme korunur ve kart çıkmaz',
      (tester) async {
    await pumpSheet(tester, null);
    expect(find.byKey(const Key('risk_card')), findsNothing);
    expect(
      find.textContaining('İlaç etkileşim kontrolü bu sürümde henüz bağlı değildir'),
      findsOneWidget,
    );
  });
}
