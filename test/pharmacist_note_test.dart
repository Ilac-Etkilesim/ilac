import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/services/medication_service.dart';

import 'patient_page_test.dart'
    show FakePatientSource, satir, ekraniAc;

void main() {
  group('Hasta ekranı — eczacı notu', () {
    testWidgets(
      'Sunucudan gelen eczacı notu ilaç kartında gösterilir',
      (tester) async {
        const not =
            'Etkileşim değerlendirmesi tamamlanamadı. '
            'Eczacınıza danışın. Bu kayıt, ilacın güvenli '
            'olduğu anlamına gelmez.';

        final kaynak = FakePatientSource(
          rows: [
            {
              ...satir(
                id: 'med-1',
                ad: 'Parol',
                saat: '08:00:00',
              ),
              'pharmacist_note': not,
            },
          ],
        );

        await ekraniAc(
          tester,
          service: MedicationService(source: kaynak),
        );

        expect(find.text('Parol'), findsOneWidget);

        expect(
          find.text('Etkileşim kontrolü notu:\n$not'),
          findsOneWidget,
        );

        expect(
          find.textContaining('Doz saati: 08:00'),
          findsOneWidget,
        );

        expect(find.text('İçtim'), findsOneWidget);
        expect(kaynak.confirmCagrisi, 0);
      },
    );

    testWidgets(
      'Eczacı notu null ise uyarı gösterilmez',
      (tester) async {
        final kaynak = FakePatientSource(
          rows: [
            {
              ...satir(
                id: 'med-2',
                ad: 'Parol',
              ),
              'pharmacist_note': null,
            },
          ],
        );

        await ekraniAc(
          tester,
          service: MedicationService(source: kaynak),
        );

        expect(find.text('Parol'), findsOneWidget);

        expect(
          find.textContaining('Etkileşim kontrolü notu:'),
          findsNothing,
        );

        expect(find.text('İçtim'), findsOneWidget);
      },
    );

    testWidgets(
      'Eczacı notu boş ise uyarı gösterilmez',
      (tester) async {
        final kaynak = FakePatientSource(
          rows: [
            {
              ...satir(
                id: 'med-3',
                ad: 'Parol',
              ),
              'pharmacist_note': '   ',
            },
          ],
        );

        await ekraniAc(
          tester,
          service: MedicationService(source: kaynak),
        );

        expect(find.text('Parol'), findsOneWidget);

        expect(
          find.textContaining('Etkileşim kontrolü notu:'),
          findsNothing,
        );

        expect(find.text('İçtim'), findsOneWidget);
      },
    );
  });
}