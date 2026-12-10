import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/services/catalog_service.dart';
import 'package:ilac_yakinlik_takip/services/medication_service.dart';
import 'package:ilac_yakinlik_takip/services/risk_service.dart';
import 'package:ilac_yakinlik_takip/ui/add_medication_sheet.dart';
import 'package:ilac_yakinlik_takip/ui/scan_result_sheet.dart';

/// Risk kontrolü için sahte kaynak.
class FakeRiskSource implements RiskSource {
  FakeRiskSource({
    this.response = const {
      'status': 'not_evaluated',
      'reason': 'Etkileşim kuralı bulunamadı.',
    },
    this.error,
  });

  final Map<String, dynamic> response;
  final Object? error;

  int sorguSayisi = 0;
  String? sorgulananGtin;

  @override
  Future<Map<String, dynamic>?> checkDrugRisk(String gtin) async {
    sorguSayisi++;
    sorgulananGtin = gtin;

    if (error != null) throw error!;

    return response;
  }
}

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
  int eklemeSayisi = 0;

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
    eklemeSayisi++;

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
  Future<List<Map<String, dynamic>>> insertMedications({
    required String patientId,
    required String productGtin,
    required String doseLabel,
    required List<String> scheduledTimes,
    String? pharmacistNote,
    DateTime? expiryDate,
    String? lotNumber,
  }) async {
    eklemeSayisi++;
    if (insertError != null) throw insertError!;

    final payload = [
      for (final time in scheduledTimes)
        <String, dynamic>{
          'patient_id': patientId,
          'product_gtin': productGtin,
          'dose_label': doseLabel,
          'scheduled_time': time,
          'pharmacist_note': pharmacistNote,
          'expiry_date': expiryDate?.toIso8601String().split('T').first,
          'lot_number': lotNumber,
        },
    ];
    eklenen = payload.isEmpty ? null : payload.first;
    if (insertSonucNull) return [];

    return [
      for (var i = 0; i < payload.length; i++)
        <String, dynamic>{
          ...payload[i],
          'id': 'yeni-${i + 1}',
          'scheduled_time': '${scheduledTimes[i]}:00',
          'active': true,
          'products': {
            'display_name': 'Örnek Ürün A',
            'is_demo': true,
            'product_ingredients': <dynamic>[],
          },
        },
    ];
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

Future<void> sayfayiAc(
  WidgetTester tester, {
  required MedicationService service,
  CatalogResult result = bulunduSonuc,
  FakeRiskSource? riskSource,
  DateTime? expiryDate,
  String? lotNumber,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              await AddMedicationSheet.show(
                context,
                result: result,
                medicationService: service,
                expiryDate: expiryDate,
                lotNumber: lotNumber,
                riskService: RiskService(
                  source: riskSource ?? FakeRiskSource(),
                ),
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
}

/// Listeme ekle düğmesine basarak risk sorgusunu başlatır.
Future<void> riskKontrolunuBaslat(WidgetTester tester) async {
  final dugme = find.byKey(const Key('add_medication_submit_button'));

  await tester.ensureVisible(dugme);
  await tester.tap(dugme);
  await tester.pumpAndSettle();
}

/// Risk uyarısını onaylar ve kayıt aşamasına geçer.
Future<void> riskOnayla(WidgetTester tester) async {
  final dugme = find.byKey(const Key('add_medication_risk_confirm'));

  expect(dugme, findsOneWidget);

  await tester.ensureVisible(dugme);
  await tester.tap(dugme);
  await tester.pumpAndSettle();
}

/// Risk kontrolü ve kullanıcı onayıyla ekleme işlemini tamamlar.
Future<void> ilaciEkle(WidgetTester tester) async {
  await riskKontrolunuBaslat(tester);
  await riskOnayla(tester);
}

class HangingRiskSource extends FakeRiskSource {
  @override
  Future<Map<String, dynamic>?> checkDrugRisk(String gtin) {
    sorguSayisi++;
    return Completer<Map<String, dynamic>?>().future;
  }
}

class HangingAddSource extends FakeAddSource {
  // Tek saatli ekleme notsuz olduğunda tekli yoldan gider (016'dan beri
  // uygulama not göndermiyor); iki yol da takılı kalmalı.
  @override
  Future<Map<String, dynamic>?> insertMedication({
    required String patientId,
    required String productGtin,
    required String doseLabel,
    required String scheduledTime,
  }) {
    eklemeSayisi++;
    return Completer<Map<String, dynamic>?>().future;
  }

  @override
  Future<List<Map<String, dynamic>>> insertMedications({
    required String patientId,
    required String productGtin,
    required String doseLabel,
    required List<String> scheduledTimes,
    String? pharmacistNote,
    DateTime? expiryDate,
    String? lotNumber,
  }) {
    eklemeSayisi++;
    return Completer<List<Map<String, dynamic>>>().future;
  }
}

void main() {
  group('Listeme ekle - timeout', () {
    testWidgets('Risk timeout unlocks form', (tester) async {
      final kaynak = FakeAddSource();
      final riskKaynak = HangingRiskSource();

      await sayfayiAc(
        tester,
        service: MedicationService(
          source: kaynak,
          patientId: 'h-1',
        ),
        riskSource: riskKaynak,
      );

      await riskKontrolunuBaslat(tester);
      await tester.pump(const Duration(seconds: 16));
      await tester.pumpAndSettle();

      final dugme = tester.widget<ElevatedButton>(
        find.byKey(const Key('add_medication_submit_button')),
      );

      expect(dugme.onPressed, isNotNull);
      expect(riskKaynak.sorguSayisi, 1);
      expect(kaynak.eklemeSayisi, 0);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('Insert timeout closes form without success',
        (tester) async {
      final kaynak = HangingAddSource();

      await sayfayiAc(
        tester,
        service: MedicationService(
          source: kaynak,
          patientId: 'h-1',
        ),
      );

      await riskKontrolunuBaslat(tester);
      await riskOnayla(tester);
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();

      expect(kaynak.eklemeSayisi, 1);
      expect(
        find.byKey(const Key('add_medication_submit_button')),
        findsNothing,
      );
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('Ilac listenize eklendi.'), findsNothing);
    });
  });


    group('Issue #76 - SKT ve lot kayit testleri', () {
    testWidgets('SKT ve lot birlikte kaydedilir', (tester) async {
      final kaynak = FakeAddSource();

      await sayfayiAc(
        tester,
        service: MedicationService(
          source: kaynak,
          patientId: 'h-1',
        ),
        expiryDate: DateTime(2099, 6, 30),
        lotNumber: 'LOT12345',
      );

      await ilaciEkle(tester);

      expect(kaynak.eklemeSayisi, 1);
      expect(kaynak.eklenen, isNotNull);
      expect(kaynak.eklenen!['expiry_date'], '2099-06-30');
      expect(kaynak.eklenen!['lot_number'], 'LOT12345');
    });

    testWidgets('Yalnizca SKT kaydedilebilir', (tester) async {
      final kaynak = FakeAddSource();

      await sayfayiAc(
        tester,
        service: MedicationService(
          source: kaynak,
          patientId: 'h-1',
        ),
        expiryDate: DateTime(2099, 12, 31),
      );

      await ilaciEkle(tester);

      expect(kaynak.eklemeSayisi, 1);
      expect(kaynak.eklenen, isNotNull);
      expect(kaynak.eklenen!['expiry_date'], '2099-12-31');
      expect(kaynak.eklenen!['lot_number'], isNull);
    });

    testWidgets('Yalnizca lot kaydedilebilir', (tester) async {
      final kaynak = FakeAddSource();

      await sayfayiAc(
        tester,
        service: MedicationService(
          source: kaynak,
          patientId: 'h-1',
        ),
        lotNumber: 'PARTI456',
      );

      await ilaciEkle(tester);

      expect(kaynak.eklemeSayisi, 1);
      expect(kaynak.eklenen, isNotNull);
      expect(kaynak.eklenen!['expiry_date'], isNull);
      expect(kaynak.eklenen!['lot_number'], 'PARTI456');
    });

    testWidgets('SKT ve lot olmadan ilac kaydedilebilir', (tester) async {
      final kaynak = FakeAddSource();

      await sayfayiAc(
        tester,
        service: MedicationService(
          source: kaynak,
          patientId: 'h-1',
        ),
      );

      await ilaciEkle(tester);

      expect(kaynak.eklemeSayisi, 1);
      expect(kaynak.eklenen, isNotNull);
      expect(kaynak.eklenen!['expiry_date'], isNull);
      expect(kaynak.eklenen!['lot_number'], isNull);
    });
  });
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
      final riskKaynak = FakeRiskSource();

      await sayfayiAc(
        tester,
        service: MedicationService(source: kaynak, patientId: 'h-1'),
        riskSource: riskKaynak,
      );

      await tester.enterText(
        find.byKey(const Key('add_medication_dose_field')),
        '   ',
      );

      await riskKontrolunuBaslat(tester);

      expect(find.textContaining('Doz bilgisini yazınız'), findsOneWidget);
      expect(kaynak.eklenen, isNull);
      expect(kaynak.eklemeSayisi, 0);
      expect(riskKaynak.sorguSayisi, 0);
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

      await ilaciEkle(tester);

      expect(kaynak.eklenen, isNotNull);
      expect(kaynak.eklenen!['patient_id'], 'hasta-9');
      expect(kaynak.eklenen!['product_gtin'], '99990000000008');
      expect(kaynak.eklenen!['dose_label'], '2 tablet');
      expect(kaynak.eklenen!['scheduled_time'], '08:00');
      expect(kaynak.eklemeSayisi, 1);

      expect(
        find.byKey(const Key('add_medication_submit_button')),
        findsNothing,
      );
    });

    testWidgets('Aynı ürün ve saat zaten ekliyse ikinci kayıt oluşturulmaz', (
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

      await ilaciEkle(tester);

      expect(kaynak.eklenen, isNull);
      expect(kaynak.eklemeSayisi, 0);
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

      await ilaciEkle(tester);

      expect(find.textContaining('Sunucuya bağlanılamadı'), findsOneWidget);
      expect(find.textContaining('işlem tamamlanmadı'), findsOneWidget);
      expect(
        find.byKey(const Key('add_medication_submit_button')),
        findsOneWidget,
      );
      expect(kaynak.eklenen, isNull);
    });

    testWidgets('Sunucu kaydı doğrulamazsa eklendi denmez', (tester) async {
      final kaynak = FakeAddSource(insertSonucNull: true);

      await sayfayiAc(
        tester,
        service: MedicationService(source: kaynak, patientId: 'h-1'),
      );

      await ilaciEkle(tester);

      expect(
        find.textContaining('Sunucu tüm kayıtları doğrulamadı'),
        findsOneWidget,
      );

      expect(
        find.byKey(const Key('add_medication_submit_button')),
        findsOneWidget,
      );
    });
  });

  // S5-03 - Issue #62 için yeni risk kontrolü testleri.
  group('Listeme ekle — risk kontrolü ve kullanıcı onayı', () {
    testWidgets('Kayıttan önce güncel GTIN risk sorgusu yapılır', (
      tester,
    ) async {
      final kaynak = FakeAddSource();
      final riskKaynak = FakeRiskSource();

      await sayfayiAc(
        tester,
        service: MedicationService(source: kaynak, patientId: 'h-1'),
        riskSource: riskKaynak,
      );

      await riskKontrolunuBaslat(tester);

      expect(riskKaynak.sorguSayisi, 1);
      expect(riskKaynak.sorgulananGtin, '99990000000008');

      // Onay verilmeden kayıt yapılmamalı.
      expect(kaynak.eklemeSayisi, 0);

      expect(find.text('Bilgilendirildim, listeme ekle'), findsOneWidget);

      await riskOnayla(tester);

      expect(kaynak.eklemeSayisi, 1);
      expect(kaynak.eklenen, isNotNull);
    });

    testWidgets('Etkileşim bulunduğunda açıklama gösterilir', (tester) async {
      final kaynak = FakeAddSource();

      final riskKaynak = FakeRiskSource(
        response: {
          'status': 'risk_found',
          'severity': 'major',
          'explanation': 'Örnek etkileşim uyarısı.',
          'source': 'Test kaynağı',
        },
      );

      await sayfayiAc(
        tester,
        service: MedicationService(source: kaynak, patientId: 'h-1'),
        riskSource: riskKaynak,
      );

      await riskKontrolunuBaslat(tester);

      expect(find.textContaining('Örnek etkileşim uyarısı'), findsOneWidget);
      expect(find.textContaining('Test kaynağı'), findsOneWidget);

      expect(kaynak.eklemeSayisi, 0);

      await riskOnayla(tester);

      expect(kaynak.eklemeSayisi, 1);
    });

    testWidgets('Aynı etken madde bulunduğunda ayrı uyarı gösterilir', (
      tester,
    ) async {
      final kaynak = FakeAddSource();

      final riskKaynak = FakeRiskSource(
        response: {
          'status': 'same_ingredient',
          'same_ingredient': true,
          'ingredient': 'Parasetamol',
          'existing_product': 'Örnek Ürün B',
        },
      );

      await sayfayiAc(
        tester,
        service: MedicationService(source: kaynak, patientId: 'h-1'),
        riskSource: riskKaynak,
      );

      await riskKontrolunuBaslat(tester);

      expect(find.textContaining('Aynı etken madde uyarısı'), findsOneWidget);

      expect(find.textContaining('Parasetamol'), findsOneWidget);

      expect(kaynak.eklemeSayisi, 0);

      await riskOnayla(tester);

      expect(kaynak.eklemeSayisi, 1);
    });

    testWidgets('Etkileşim ve aynı etken madde birlikte gösterilir', (
      tester,
    ) async {
      final kaynak = FakeAddSource();

      final riskKaynak = FakeRiskSource(
        response: {
          'status': 'risk_found',
          'severity': 'major',
          'explanation': 'Örnek etkileşim uyarısı.',
          'same_ingredient': true,
          'ingredient': 'Parasetamol',
          'existing_product': 'Örnek Ürün B',
        },
      );

      await sayfayiAc(
        tester,
        service: MedicationService(source: kaynak, patientId: 'h-1'),
        riskSource: riskKaynak,
      );

      await riskKontrolunuBaslat(tester);

      expect(find.textContaining('Örnek etkileşim uyarısı'), findsOneWidget);
      expect(find.textContaining('Aynı etken madde uyarısı'), findsOneWidget);
      expect(kaynak.eklemeSayisi, 0);
    });

    testWidgets('Kontrol tamamlanamazsa eczacı uyarısıyla eklenebilir', (
      tester,
    ) async {
      final kaynak = FakeAddSource();

      final riskKaynak = FakeRiskSource(
        response: {
          'status': 'not_evaluated',
          'reason': 'Etkileşim kuralı bulunamadı.',
        },
      );

      await sayfayiAc(
        tester,
        service: MedicationService(source: kaynak, patientId: 'h-1'),
        riskSource: riskKaynak,
      );

      await riskKontrolunuBaslat(tester);

      expect(find.textContaining('Kontrol tamamlanamadı'), findsOneWidget);
      expect(find.textContaining('Eczacınıza danışın'), findsOneWidget);

      expect(kaynak.eklemeSayisi, 0);

      await riskOnayla(tester);

      expect(kaynak.eklemeSayisi, 1);
    });

    testWidgets('Risk sorgusunda ağ hatası olursa uyarı gösterilir', (
      tester,
    ) async {
      final kaynak = FakeAddSource();

      final riskKaynak = FakeRiskSource(
        error: Exception('SocketException: Failed host lookup'),
      );

      await sayfayiAc(
        tester,
        service: MedicationService(source: kaynak, patientId: 'h-1'),
        riskSource: riskKaynak,
      );

      await riskKontrolunuBaslat(tester);

      expect(find.textContaining('Kontrol tamamlanamadı'), findsOneWidget);
      expect(find.textContaining('Eczacınıza danışın'), findsOneWidget);

      expect(kaynak.eklemeSayisi, 0);

      await riskOnayla(tester);

      expect(kaynak.eklemeSayisi, 1);
    });

    testWidgets('Kullanıcı risk onayından vazgeçerse kayıt yapılmaz', (
      tester,
    ) async {
      final kaynak = FakeAddSource();

      await sayfayiAc(
        tester,
        service: MedicationService(source: kaynak, patientId: 'h-1'),
      );

      await riskKontrolunuBaslat(tester);

      final vazgec = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Vazgeç'),
      );

      await tester.tap(vazgec);
      await tester.pumpAndSettle();

      expect(kaynak.eklenen, isNull);
      expect(kaynak.eklemeSayisi, 0);

      expect(
        find.byKey(const Key('add_medication_submit_button')),
        findsOneWidget,
      );

      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('Ürün risk sorgusunda bulunamazsa kayıt yapılmaz', (
      tester,
    ) async {
      final kaynak = FakeAddSource();

      final riskKaynak = FakeRiskSource(
        response: {'status': 'product_not_found'},
      );

      await sayfayiAc(
        tester,
        service: MedicationService(source: kaynak, patientId: 'h-1'),
        riskSource: riskKaynak,
      );

      await riskKontrolunuBaslat(tester);

      expect(find.textContaining('Ürün katalogda bulunamadı'), findsOneWidget);
      expect(kaynak.eklemeSayisi, 0);

      expect(
        find.byKey(const Key('add_medication_risk_confirm')),
        findsNothing,
      );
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
