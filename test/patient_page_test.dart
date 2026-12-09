import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/services/medication_service.dart';
import 'package:ilac_yakinlik_takip/ui/patient_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ilac_yakinlik_takip/services/auth_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'support/mock_pending_notifications.dart';
import 'package:ilac_yakinlik_takip/services/notification_service.dart';

/// Hasta ekranı testleri için sahte sunucu kaynağı.
class FakeAuthService extends AuthService {
  const FakeAuthService();

  @override
  User? get currentUser => User(
    id: 'test-user-1',
    appMetadata: const {},
    userMetadata: const {},
    aud: 'authenticated',
    createdAt: '2026-12-07T00:00:00Z',
  );
}

class FakePatientSource implements MedicationSource {
  FakePatientSource({
    this.rows = const [],
    this.listError,
    this.confirmError,
  });

  final List<Map<String, dynamic>> rows;
  final Object? listError;
  final Object? confirmError;

  int confirmCagrisi = 0;
  String? onaylananId;
  int saatDegistirmeCagrisi = 0;
  String? saatiDegisenId;
  String? yeniSaat;

  @override
  Future<List<Map<String, dynamic>>> fetchMedications({
    required bool activeOnly,
  }) async {
    if (listError != null) throw listError!;
    return rows;
  }

  @override
  Future<Map<String, dynamic>?> insertMedication({
    required String patientId,
    required String productGtin,
    required String doseLabel,
    required String scheduledTime,
  }) async => null;

  @override
  Future<List<Map<String, dynamic>>> insertMedications({
    required String patientId,
    required String productGtin,
    required String doseLabel,
    required List<String> scheduledTimes,
    String? pharmacistNote,
  }) async => [];

  @override
  Future<void> setActive(String id, bool active) async {}

  @override
  Future<bool> setScheduledTime(
    String id,
    String scheduledTime,
  ) async {
    saatDegistirmeCagrisi++;
    saatiDegisenId = id;
    yeniSaat = scheduledTime;

    for (final row in rows) {
      if (row['id'] == id) {
        row['scheduled_time'] = scheduledTime;
        return true;
      }
    }

    return false;
  }

  @override
  Future<Map<String, dynamic>?> confirmDose(
    String medicationId, {
    DateTime? date,
  }) async {
    confirmCagrisi++;
    onaylananId = medicationId;

    if (confirmError != null) throw confirmError!;

    return <String, dynamic>{'ok': true};
  }
}

Map<String, dynamic> satir({
  String id = 'med-1',
  String gtin = '08699546000018',
  String? ad = 'Örnek İlaç A',
  String doz = '1 tablet',
  String saat = '08:00:00',
}) => {
  'id': id,
  'product_gtin': gtin,
  'dose_label': doz,
  'scheduled_time': saat,
  'active': true,
  'products': {
    'display_name': ad,
    'is_demo': false,
    'product_ingredients': <dynamic>[],
  },
};

Future<void> ekraniAc(
  WidgetTester tester, {
  MedicationService? service,
  AuthService? authService,
}) async {
  SharedPreferences.setMockInitialValues({});
  mockPendingNotifications(tester);

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: PatientPage(
          medicationService: service ?? const MedicationService(),
          authService: authService ?? const AuthService(),
        ),
      ),
    ),
  );

  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'DEMO hatirlatma saati degisince eski erteleme iptal edilir',
    (tester) async {
      await ekraniAc(tester);

      final service = NotificationService.instance;
      final menu = find.byType(PopupMenuButton<String>).first;

      // Ilk gunluk hatirlatmayi olustur.
      await tester.tap(menu);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Hatırlatma kur'));
      await tester.pumpAndSettle();

      Navigator.of(
        tester.element(find.byType(TimePickerDialog)),
      ).pop(const TimeOfDay(hour: 14, minute: 15));

      await tester.pumpAndSettle();

      // Planlanan bildirimin kimligini bul.
      final ids = {
        for (int i = 0; i <= 100; i++)
          NotificationService.dailyReminderId(i),
      };

      final pending = await service.pendingReminderTimes(ids);

      final dailyId = pending.entries
          .singleWhere((entry) => entry.value == '14:15')
          .key;

      final snoozeId =
          NotificationService.snoozeReminderId(dailyId);

      // Bildirimi ertele.
      await service.snoozeMedication(
        id: dailyId,
        medicationName: 'Örnek İlaç A',
      );

      final before = await service.pendingReminderTimes({
        dailyId,
        snoozeId,
      });

      expect(before.containsKey(dailyId), isTrue);
      expect(before.containsKey(snoozeId), isTrue);

      // Gunluk hatirlatma saatini degistir.
      await tester.tap(menu);
      await tester.pumpAndSettle();

      await tester.tap(
        find.text('Hatırlatma saatini değiştir'),
      );
      await tester.pumpAndSettle();

      Navigator.of(
        tester.element(find.byType(TimePickerDialog)),
      ).pop(const TimeOfDay(hour: 14, minute: 20));

      await tester.pumpAndSettle();

      final after = await service.pendingReminderTimes({
        dailyId,
        snoozeId,
      });

      // Yeni bildirim korunmali.
      expect(after[dailyId], '14:20');

      // Eski ertelenmis bildirim silinmeli.
      expect(after.containsKey(snoozeId), isFalse);

      // Doz onayi degismemeli.
      expect(
        find.text('Bugün 0 / 4 doz onaylandı'),
        findsOneWidget,
      );
    },
  );

  group('Hasta ekranı — DEMO modu', () {
    testWidgets(
      'Oturum yokken temsili liste ve DEMO notu gösterilir',
      (tester) async {
        await ekraniAc(tester);

        expect(find.text('Bugünün ilaçları'), findsOneWidget);
        expect(find.text('Örnek İlaç A'), findsWidgets);

        expect(
          find.textContaining('Aşağıdaki kayıtlar örnektir'),
          findsOneWidget,
        );

        // DEMO satırında onay sunucuya gitmediği için
        // "Geri al" seçeneği kalır.
        expect(find.text('İçtim'), findsWidgets);
      },
    );
  });

  group('Hasta ekranı — sunucu modu', () {
    testWidgets(
      'Liste sunucudaki kayıttan gelir',
      (tester) async {
        final kaynak = FakePatientSource(
          rows: [
            satir(
              id: 'med-1',
              ad: 'Parol',
              saat: '08:00:00',
            ),
            satir(
              id: 'med-2',
              ad: 'Aspirin',
              doz: '2 tablet',
              saat: '20:00:00',
            ),
          ],
        );

        await ekraniAc(
          tester,
          service: MedicationService(source: kaynak),
        );

        expect(find.text('Parol'), findsOneWidget);
        expect(find.text('Aspirin'), findsOneWidget);

        expect(
          find.textContaining('sunucudaki kaydınızdan geldi'),
          findsOneWidget,
        );

        // Saatten gün bölümü türetilir.
        expect(find.text('Sabah'), findsOneWidget);
        expect(find.text('Akşam'), findsOneWidget);

        // Temsili kayıtlar artık görünmemeli.
        expect(find.text('Örnek İlaç A'), findsNothing);
      },
    );

    testWidgets(
      'Ürün adı yoksa GTIN gösterilir, satır gizlenmez',
      (tester) async {
        final kaynak = FakePatientSource(
          rows: [satir(ad: null)],
        );

        await ekraniAc(
          tester,
          service: MedicationService(source: kaynak),
        );

        expect(
          find.text('GTIN 08699546000018'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Liste boşsa boş durum kartı gösterilir',
      (tester) async {
        final kaynak = FakePatientSource(rows: const []);

        await ekraniAc(
          tester,
          service: MedicationService(source: kaynak),
        );

        expect(
          find.textContaining('İlaç listeniz boş'),
          findsOneWidget,
        );

        expect(find.text('Örnek İlaç A'), findsNothing);
      },
    );

    testWidgets(
      'Liste alınamazsa DEMO listesine düşülmez, hata gösterilir',
      (tester) async {
        final kaynak = FakePatientSource(
          listError: Exception(
            'SocketException: Failed host lookup',
          ),
        );

        await ekraniAc(
          tester,
          service: MedicationService(source: kaynak),
        );

        expect(find.text('Tekrar dene'), findsOneWidget);

        expect(
          find.textContaining('Sunucuya bağlanılamadı'),
          findsOneWidget,
        );

        // En kritik kural: hata DEMO verisiyle gizlenmemeli.
        expect(find.text('Örnek İlaç A'), findsNothing);
        expect(find.text('İçtim'), findsNothing);
      },
    );
  });

  group('Hasta ekranı — hatırlatma ayarları', () {
    testWidgets(
      'Saat değişikliği onaylanmış dozun durumunu bozmaz',
      (tester) async {
        final kaynak = FakePatientSource(
          rows: [
            satir(
              id: 'med-1',
              ad: 'Parol',
              saat: '08:00:00',
            ),
          ],
        );

        await ekraniAc(
          tester,
          service: MedicationService(source: kaynak),
          authService: const FakeAuthService(),
        );

        await tester.tap(find.text('İçtim'));
        await tester.pumpAndSettle();

        expect(find.text('Onaylandı'), findsOneWidget);
        expect(kaynak.confirmCagrisi, 1);

        await tester.tap(
          find.byType(PopupMenuButton<String>),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.text('Hatırlatma saatini değiştir'),
        );
        await tester.pumpAndSettle();

        Navigator.of(
          tester.element(find.byType(TimePickerDialog)),
        ).pop(const TimeOfDay(hour: 12, minute: 30));

        await tester.pumpAndSettle();

        expect(kaynak.yeniSaat, '12:30');
        expect(find.text('Onaylandı'), findsOneWidget);
        expect(find.text('İçtim'), findsNothing);
        expect(kaynak.confirmCagrisi, 1);
      },
    );

    testWidgets(
      'Kapatılan hatırlatma yeniden açılabilir',
      (tester) async {
        final kaynak = FakePatientSource(
          rows: [
            satir(
              id: 'med-1',
              ad: 'Parol',
              saat: '08:00:00',
            ),
          ],
        );

        await ekraniAc(
          tester,
          service: MedicationService(source: kaynak),
          authService: const FakeAuthService(),
        );

        await tester.tap(
          find.byType(PopupMenuButton<String>),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.text('Hatırlatmayı iptal et'),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Hatırlatma: 08:00'),
          findsNothing,
        );

        await tester.tap(
          find.byType(PopupMenuButton<String>),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Hatırlatma kur'));
        await tester.pumpAndSettle();

        expect(
          find.byType(TimePickerDialog),
          findsOneWidget,
        );

        Navigator.of(
          tester.element(find.byType(TimePickerDialog)),
        ).pop(const TimeOfDay(hour: 11, minute: 15));

        await tester.pumpAndSettle();

        expect(kaynak.yeniSaat, '11:15');

        expect(
          find.text('Hatırlatma: 11:15'),
          findsOneWidget,
        );

        expect(find.text('Parol'), findsOneWidget);
        expect(find.text('İçtim'), findsOneWidget);
        expect(kaynak.rows.first['active'], isTrue);
        expect(kaynak.confirmCagrisi, 0);
      },
    );

    testWidgets(
      'Hatırlatma kapatılınca ilaç listede ve onaysız kalır',
      (tester) async {
        final kaynak = FakePatientSource(
          rows: [
            satir(
              id: 'med-1',
              ad: 'Parol',
              saat: '08:00:00',
            ),
          ],
        );

        await ekraniAc(
          tester,
          service: MedicationService(source: kaynak),
          authService: const FakeAuthService(),
        );

        expect(
          find.text('Hatırlatma: 08:00'),
          findsOneWidget,
        );

        await tester.tap(
          find.byType(PopupMenuButton<String>),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.text('Hatırlatmayı iptal et'),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Hatırlatma: 08:00'),
          findsNothing,
        );

        expect(find.text('Parol'), findsOneWidget);
        expect(find.text('İçtim'), findsOneWidget);

        expect(
          find.textContaining('Alımı onaylanmadı'),
          findsOneWidget,
        );

        expect(kaynak.rows.first['active'], isTrue);
        expect(kaynak.confirmCagrisi, 0);

        await tester.tap(
          find.byType(PopupMenuButton<String>),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Hatırlatma kur'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Hatırlatma saati değiştirilince yeni saat kaydedilir',
      (tester) async {
        final kaynak = FakePatientSource(
          rows: [
            satir(
              id: 'med-1',
              ad: 'Parol',
              saat: '08:00:00',
            ),
          ],
        );

        await ekraniAc(
          tester,
          service: MedicationService(source: kaynak),
          authService: const FakeAuthService(),
        );

        expect(find.text('Parol'), findsOneWidget);
        expect(find.text('İçtim'), findsOneWidget);

        expect(
          find.byType(PopupMenuButton<String>),
          findsOneWidget,
        );

        await tester.tap(
          find.byType(PopupMenuButton<String>),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.textContaining('Hatırlatma saatini değiştir'),
        );
        await tester.pumpAndSettle();

        expect(
          find.byType(TimePickerDialog),
          findsOneWidget,
        );

        final dialog = tester.widget<TimePickerDialog>(
          find.byType(TimePickerDialog),
        );

        expect(dialog.initialTime.hour, 8);
        expect(dialog.initialTime.minute, 0);

        Navigator.of(
          tester.element(find.byType(TimePickerDialog)),
        ).pop(const TimeOfDay(hour: 10, minute: 30));

        await tester.pumpAndSettle();

        expect(kaynak.saatDegistirmeCagrisi, 1);
        expect(kaynak.saatiDegisenId, 'med-1');
        expect(kaynak.yeniSaat, '10:30');
        expect(
          kaynak.rows.first['scheduled_time'],
          '10:30',
        );

        expect(find.textContaining('10:30'), findsWidgets);
        expect(find.text('İçtim'), findsOneWidget);
        expect(kaynak.confirmCagrisi, 0);
      },
    );
  });

  group('Hasta ekranı — doz onayı', () {
    testWidgets(
      'Onay başarılıysa satır "Onaylandı" olur ve düğme kapanır',
      (tester) async {
        final kaynak = FakePatientSource(
          rows: [satir(id: 'med-7', ad: 'Parol')],
        );

        await ekraniAc(
          tester,
          service: MedicationService(source: kaynak),
        );

        await tester.tap(find.text('İçtim'));
        await tester.pumpAndSettle();

        expect(kaynak.confirmCagrisi, 1);
        expect(kaynak.onaylananId, 'med-7');
        expect(find.text('Onaylandı'), findsOneWidget);

        expect(
          find.textContaining('sunucuya kaydedildi'),
          findsWidgets,
        );

        final dugme = tester.widget<FilledButton>(
          find.ancestor(
            of: find.text('Onaylandı'),
            matching: find.byType(FilledButton),
          ),
        );

        expect(dugme.onPressed, isNull);
      },
    );

    testWidgets(
      'Sunucu fonksiyonu yoksa onaylandı denmez, satır onaysız kalır',
      (tester) async {
        final kaynak = FakePatientSource(
          rows: [satir(id: 'med-7', ad: 'Parol')],
          confirmError: Exception(
            'PGRST202: Could not find the function public.confirm_dose',
          ),
        );

        await ekraniAc(
          tester,
          service: MedicationService(source: kaynak),
        );

        await tester.tap(find.text('İçtim'));
        await tester.pumpAndSettle();

        expect(kaynak.confirmCagrisi, 1);
        expect(find.text('Onaylandı'), findsNothing);
        expect(find.text('İçtim'), findsOneWidget);

        // Satırın durumu ve bildirim metni;
        // ikisi de "onaylandı" demiyor.
        expect(
          find.textContaining('Alımı onaylanmadı'),
          findsWidgets,
        );

        expect(
          find.textContaining('sunucu tarafı henüz hazır'),
          findsWidgets,
        );
      },
    );

    testWidgets(
      'Ağ hatasında da onaylandı denmez',
      (tester) async {
        final kaynak = FakePatientSource(
          rows: [satir(id: 'med-9', ad: 'Parol')],
          confirmError: Exception(
            'SocketException: Failed host lookup',
          ),
        );

        await ekraniAc(
          tester,
          service: MedicationService(source: kaynak),
        );

        await tester.tap(find.text('İçtim'));
        await tester.pumpAndSettle();

        expect(find.text('Onaylandı'), findsNothing);

        expect(
          find.textContaining('Alımı onaylanmadı'),
          findsOneWidget,
        );

        expect(
          find.textContaining('işlem tamamlanmadı'),
          findsWidgets,
        );
      },
    );
  });
}