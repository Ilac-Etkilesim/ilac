import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/services/medication_service.dart';

import 'add_medication_sheet_test.dart'
    show FakeAddSource, FakeRiskSource, sayfayiAc,
        riskKontrolunuBaslat, riskOnayla;

class FakeMultipleDoseSource extends FakeAddSource {
  int topluEklemeSayisi = 0;
  List<String> kaydedilenSaatler = [];
  String? kaydedilenEczaciNotu;

  @override
  Future<List<Map<String, dynamic>>> insertMedications({
    required String patientId,
    required String productGtin,
    required String doseLabel,
    required List<String> scheduledTimes,
    String? pharmacistNote,
  }) async {
    topluEklemeSayisi++;
    kaydedilenSaatler = List.of(scheduledTimes);
    kaydedilenEczaciNotu = pharmacistNote;

    return super.insertMedications(
      patientId: patientId,
      productGtin: productGtin,
      doseLabel: doseLabel,
      scheduledTimes: scheduledTimes,
      pharmacistNote: pharmacistNote,
    );
  }
}

Future<void> saatEkle(
  WidgetTester tester,
  int saat,
  int dakika,
) async {
  final dugme = find.byKey(
    const Key('add_medication_add_time'),
  );

  await tester.ensureVisible(dugme);
  await tester.tap(dugme);
  await tester.pumpAndSettle();

  final dialog = find.byType(TimePickerDialog);

  expect(dialog, findsOneWidget);

  // Saat seçicisini metin giriş moduna geçir.
  final klavye = find.descendant(
    of: dialog,
    matching: find.byIcon(Icons.keyboard_outlined),
  );

  await tester.tap(klavye);
  await tester.pumpAndSettle();

  final alanlar = find.descendant(
    of: dialog,
    matching: find.byType(TextField),
  );

  expect(alanlar, findsNWidgets(2));

  final context = tester.element(dialog);
  final format24 = MediaQuery.of(context).alwaysUse24HourFormat;
  final format = MaterialLocalizations.of(context).timeOfDayFormat(
    alwaysUse24HourFormat: format24,
  );

  final onIkiSaat = format == TimeOfDayFormat.h_colon_mm_space_a ||
      format == TimeOfDayFormat.a_space_h_colon_mm;

  final girilecekSaat = onIkiSaat
      ? (saat % 12 == 0 ? 12 : saat % 12)
      : saat;

  await tester.enterText(
    alanlar.at(0),
    girilecekSaat.toString().padLeft(2, '0'),
  );

  await tester.enterText(
    alanlar.at(1),
    dakika.toString().padLeft(2, '0'),
  );

  if (onIkiSaat) {
    final periyot = find.descendant(
      of: dialog,
      matching: find.text(saat >= 12 ? 'PM' : 'AM'),
    );

    await tester.tap(periyot.first);
    await tester.pumpAndSettle();
  }

  final tamam = find.descendant(
    of: dialog,
    matching: find.text(
      MaterialLocalizations.of(context).okButtonLabel,
    ),
  );

  await tester.tap(tamam);
  await tester.pumpAndSettle();
}

Future<void> formuAc(
  WidgetTester tester,
  FakeMultipleDoseSource kaynak,
  FakeRiskSource riskKaynak,
) async {
  await sayfayiAc(
    tester,
    service: MedicationService(
      source: kaynak,
      patientId: 'h-1',
    ),
    riskSource: riskKaynak,
  );
}

void main() {
  group('S5-03 — Çoklu doz saatleri', () {
    testWidgets(
      'Başlangıçta bir doz saati seçilidir',
      (tester) async {
        await formuAc(
          tester,
          FakeMultipleDoseSource(),
          FakeRiskSource(),
        );

        expect(find.text('08:00'), findsOneWidget);
        expect(
          find.text('1 / 3 doz saati seçildi'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Üç farklı doz saati seçilebilir',
      (tester) async {
        await formuAc(
          tester,
          FakeMultipleDoseSource(),
          FakeRiskSource(),
        );

        await saatEkle(tester, 14, 0);
        await saatEkle(tester, 20, 0);

        expect(find.text('08:00'), findsOneWidget);
        expect(find.text('14:00'), findsOneWidget);
        expect(find.text('20:00'), findsOneWidget);

        expect(
          find.text('3 / 3 doz saati seçildi'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Dördüncü doz saati eklenemez',
      (tester) async {
        await formuAc(
          tester,
          FakeMultipleDoseSource(),
          FakeRiskSource(),
        );

        await saatEkle(tester, 14, 0);
        await saatEkle(tester, 20, 0);

        expect(
          find.byKey(
            const Key('add_medication_add_time'),
          ),
          findsNothing,
        );
      },
    );

    testWidgets(
      'Aynı doz saati tekrar seçilemez',
      (tester) async {
        final kaynak = FakeMultipleDoseSource();
        final riskKaynak = FakeRiskSource();

        await formuAc(tester, kaynak, riskKaynak);

        await saatEkle(tester, 8, 0);

        expect(
          find.text(
            'Aynı doz saati birden fazla seçilemez.',
          ),
          findsOneWidget,
        );

        expect(
          find.text('1 / 3 doz saati seçildi'),
          findsOneWidget,
        );

        expect(kaynak.eklemeSayisi, 0);
        expect(riskKaynak.sorguSayisi, 0);
      },
    );

    testWidgets(
      'Eklenen doz saati kaldırılabilir',
      (tester) async {
        await formuAc(
          tester,
          FakeMultipleDoseSource(),
          FakeRiskSource(),
        );

        await saatEkle(tester, 14, 0);

        final sil = find.byKey(
          const Key('add_medication_remove_time_1'),
        );

        await tester.ensureVisible(sil);
        await tester.tap(sil);
        await tester.pumpAndSettle();

        expect(find.text('14:00'), findsNothing);
        expect(find.text('08:00'), findsOneWidget);

        expect(
          find.text('1 / 3 doz saati seçildi'),
          findsOneWidget,
        );

        // Son kalan saat kaldırılamaz.
        expect(
          find.byKey(
            const Key('add_medication_remove_time_0'),
          ),
          findsNothing,
        );
      },
    );

    testWidgets(
      'Üç doz için tek risk sorgusu ve tek toplu kayıt yapılır',
      (tester) async {
        final kaynak = FakeMultipleDoseSource();
        final riskKaynak = FakeRiskSource();

        await formuAc(tester, kaynak, riskKaynak);

        await saatEkle(tester, 14, 0);
        await saatEkle(tester, 20, 0);

        await riskKontrolunuBaslat(tester);

        expect(riskKaynak.sorguSayisi, 1);
        expect(kaynak.eklemeSayisi, 0);

        await riskOnayla(tester);

        expect(riskKaynak.sorguSayisi, 1);
        expect(kaynak.eklemeSayisi, 1);
        expect(kaynak.topluEklemeSayisi, 1);

        expect(
          kaynak.kaydedilenSaatler,
          ['08:00', '14:00', '20:00'],
        );

        expect(
          find.byKey(
            const Key('add_medication_submit_button'),
          ),
          findsNothing,
        );
      },
    );

    testWidgets(
      'Değerlendirilemeyen ilaç için eczacı notu kaydedilir',
      (tester) async {
        final kaynak = FakeMultipleDoseSource();

        final riskKaynak = FakeRiskSource(
          response: {
            'status': 'not_evaluated',
            'reason': 'Etkileşim kuralı bulunamadı.',
          },
        );

        await formuAc(tester, kaynak, riskKaynak);

        await saatEkle(tester, 14, 0);

        await riskKontrolunuBaslat(tester);
        await riskOnayla(tester);

        expect(kaynak.topluEklemeSayisi, 1);

        expect(
          kaynak.kaydedilenEczaciNotu,
          contains('Eczacınıza danışın'),
        );

        expect(
          kaynak.kaydedilenEczaciNotu,
          contains('değerlendirmesi tamamlanamadı'),
        );

        expect(
          kaynak.kaydedilenSaatler,
          ['08:00', '14:00'],
        );
      },
    );

    testWidgets(
      'Risk onayı iptal edilirse hiçbir doz kaydedilmez',
      (tester) async {
        final kaynak = FakeMultipleDoseSource();
        final riskKaynak = FakeRiskSource();

        await formuAc(tester, kaynak, riskKaynak);

        await saatEkle(tester, 14, 0);
        await saatEkle(tester, 20, 0);

        await riskKontrolunuBaslat(tester);

        final vazgec = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Vazgeç'),
        );

        await tester.tap(vazgec);
        await tester.pumpAndSettle();

        expect(riskKaynak.sorguSayisi, 1);
        expect(kaynak.eklemeSayisi, 0);
        expect(kaynak.topluEklemeSayisi, 0);
        expect(kaynak.kaydedilenSaatler, isEmpty);

        expect(
          find.byKey(
            const Key('add_medication_submit_button'),
          ),
          findsOneWidget,
        );
      },
    );
  });
}