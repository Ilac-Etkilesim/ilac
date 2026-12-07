import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/services/catalog_service.dart';
import 'package:ilac_yakinlik_takip/services/medication_service.dart';
import 'package:ilac_yakinlik_takip/ui/add_medication_sheet.dart';
import 'package:ilac_yakinlik_takip/ui/scan_result_sheet.dart';

/// Ekleme akışı için sahte kaynak.
class FakeAddSource implements MedicationSource {
  FakeAddSource({
    this.mevcutSatirlar = const [],
    this.insertError,
    this.insertSonucNull = false,
  });

  final List<Map<String, dynamic>> mevcutSatirlar;
  final Object? insertError;
  final bool insertSonucNull;

  Map<String, dynamic>? eklenen;

  @override
  Future<List<Map<String, dynamic>>> fetchMedications({
    required bool activeOnly,
  }) async => mevcutSatirlar;

  @override
  Future<Map<String, dynamic>?> insertMedication({
    required String patientId,
    required String productGtin,
    required String doseLabel,
    required String scheduledTime,
  }) async {
    if (insertError != null) throw insertError!;
    eklenen = {
      'patient_id': patientId,
      'product_gtin': productGtin,
      'dose_label': doseLabel,
      'scheduled_time': scheduledTime,
    };
    if (insertSonucNull) return null;
    return {
      'id': 'yeni-1',
      'product_gtin': productGtin,
      'dose_label': doseLabel,
      'scheduled_time': '$scheduledTime:00',
      'active': true,
      'products': {
        'display_name': 'Örnek Ürün A',
        'is_demo': true,
        'product_ingredients': <dynamic>[],
      },
    };
  }

  @override
  Future<void> setActive(String id, bool active) async {}
  @override
  Future<bool> setScheduledTime(String id, String scheduledTime) async {
    return true;
  }

  @override
  Future<Map<String, dynamic>?> confirmDose(
    String medicationId, {
    DateTime? date,
  }) async => null;
}

const bulunduSonuc = CatalogResult(
  status: CatalogStatus.bulundu,
  gtin: '99990000000008',
  productName: 'Örnek Ürün A',
  isDemo: true,
  ingredients: [CatalogIngredient(name: 'Parasetamol')],
);

Future<bool?> sayfayiAc(
  WidgetTester tester, {
  required MedicationService service,
  CatalogResult result = bulunduSonuc,
}) async {
  bool? sonuc;
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              sonuc = await AddMedicationSheet.show(
                context,
                result: result,
                medicationService: service,
              );
            },
            child: const Text('ac'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('ac'));
  await tester.pumpAndSettle();
  return sonuc;
}

void main() {
  group('Listeme ekle — form', () {
    testWidgets('Ürün adı, doz ve saat alanları gösterilir', (tester) async {
      await sayfayiAc(
        tester,
        service: MedicationService(source: FakeAddSource(), patientId: 'h-1'),
      );

      expect(find.text('Listeme ekle'), findsWidgets);
      expect(find.text('Örnek Ürün A'), findsOneWidget);
      expect(find.text('DEMO katalog kaydı'), findsOneWidget);
      expect(
        find.byKey(const Key('add_medication_dose_field')),
        findsOneWidget,
      );
      expect(find.text('08:00'), findsOneWidget);
    });

    testWidgets('Doz boş bırakılırsa sunucuya gidilmez', (tester) async {
      final kaynak = FakeAddSource();
      await sayfayiAc(
        tester,
        service: MedicationService(source: kaynak, patientId: 'h-1'),
      );

      await tester.enterText(
        find.byKey(const Key('add_medication_dose_field')),
        '   ',
      );
      await tester.tap(find.byKey(const Key('add_medication_submit_button')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Doz bilgisini yazınız'), findsOneWidget);
      expect(kaynak.eklenen, isNull);
    });

    testWidgets('Etken madde kayıtlı değilse uyarı gösterilir', (tester) async {
      await sayfayiAc(
        tester,
        service: MedicationService(source: FakeAddSource(), patientId: 'h-1'),
        result: const CatalogResult(
          status: CatalogStatus.degerlendirilmedi,
          gtin: '99990000000008',
          productName: 'Örnek Ürün A',
        ),
      );

      expect(
        find.textContaining('etkileşim kontrolü tamamlanamaz'),
        findsOneWidget,
      );
      // Uyarı eklemeyi engellemiyor.
      expect(
        find.byKey(const Key('add_medication_submit_button')),
        findsOneWidget,
      );
    });
  });

  group('Listeme ekle — sonuç', () {
    testWidgets('Başarılı eklemede sunucuya doğru veri gider', (tester) async {
      final kaynak = FakeAddSource();
      await sayfayiAc(
        tester,
        service: MedicationService(source: kaynak, patientId: 'hasta-9'),
      );

      await tester.enterText(
        find.byKey(const Key('add_medication_dose_field')),
        '2 tablet',
      );
      await tester.tap(find.byKey(const Key('add_medication_submit_button')));
      await tester.pumpAndSettle();

      expect(kaynak.eklenen, isNotNull);
      expect(kaynak.eklenen!['patient_id'], 'hasta-9');
      expect(kaynak.eklenen!['product_gtin'], '99990000000008');
      expect(kaynak.eklenen!['dose_label'], '2 tablet');
      expect(kaynak.eklenen!['scheduled_time'], '08:00');
      // Form kapanmış olmalı.
      expect(
        find.byKey(const Key('add_medication_submit_button')),
        findsNothing,
      );
    });

    testWidgets('Aynı ürün zaten ekliyse ikinci kayıt oluşturulmaz', (
      tester,
    ) async {
      final kaynak = FakeAddSource(
        mevcutSatirlar: [
          {
            'id': 'var-1',
            'product_gtin': '99990000000008',
            'dose_label': '1 tablet',
            'scheduled_time': '08:00:00',
            'active': true,
          },
        ],
      );
      await sayfayiAc(
        tester,
        service: MedicationService(source: kaynak, patientId: 'h-1'),
      );

      await tester.tap(find.byKey(const Key('add_medication_submit_button')));
      await tester.pumpAndSettle();

      expect(kaynak.eklenen, isNull);
      expect(find.textContaining('listenizde zaten var'), findsOneWidget);
    });

    testWidgets('Ağ hatasında eklendi denmez, form açık kalır', (tester) async {
      final kaynak = FakeAddSource(
        insertError: Exception('SocketException: Failed host lookup'),
      );
      await sayfayiAc(
        tester,
        service: MedicationService(source: kaynak, patientId: 'h-1'),
      );

      await tester.tap(find.byKey(const Key('add_medication_submit_button')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Sunucuya bağlanılamadı'), findsOneWidget);
      expect(find.textContaining('işlem tamamlanmadı'), findsOneWidget);
      expect(
        find.byKey(const Key('add_medication_submit_button')),
        findsOneWidget,
      );
    });

    testWidgets('Sunucu kaydı doğrulamazsa eklendi denmez', (tester) async {
      final kaynak = FakeAddSource(insertSonucNull: true);
      await sayfayiAc(
        tester,
        service: MedicationService(source: kaynak, patientId: 'h-1'),
      );

      await tester.tap(find.byKey(const Key('add_medication_submit_button')));
      await tester.pumpAndSettle();

      expect(find.textContaining('eklenmemiş olabilir'), findsOneWidget);
    });
  });

  group('Tarama sonucu — ekleme düğmesi', () {
    testWidgets('Ürün bulunduysa ve geri çağrı verildiyse düğme çıkar', (
      tester,
    ) async {
      var basildi = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ScanResultSheet(
              result: bulunduSonuc,
              onAddToList: () => basildi = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final dugme = find.byKey(const Key('scan_result_add_button'));
      expect(dugme, findsOneWidget);
      await tester.tap(dugme);
      expect(basildi, isTrue);
    });

    testWidgets('DEMO modunda (geri çağrı yok) düğme gösterilmez', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: ScanResultSheet(result: bulunduSonuc)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('scan_result_add_button')), findsNothing);
    });

    testWidgets('Katalogda olmayan GTIN için düğme gösterilmez', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ScanResultSheet(
              result: const CatalogResult(
                status: CatalogStatus.katalogdaYok,
                gtin: '99990000000008',
              ),
              onAddToList: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('scan_result_add_button')), findsNothing);
    });
  });
}
