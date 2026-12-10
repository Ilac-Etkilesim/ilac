import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/services/auth_service.dart';
import 'package:ilac_yakinlik_takip/services/caregiver_summary_service.dart';
import 'package:ilac_yakinlik_takip/ui/caregiver_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Yakın ekranı testleri için sahte oturum.
class FakeAuthService extends AuthService {
  const FakeAuthService({this.userId = 'yakin-1'});

  final String userId;

  @override
  User? get currentUser => User(
    id: userId,
    appMetadata: const {},
    userMetadata: const {},
    aud: 'authenticated',
    createdAt: '2026-12-09T00:00:00Z',
  );
}

class FakeSource implements CaregiverSummarySource {
  FakeSource({
    this.linkRows = const [],
    this.summaryRows = const [],
    this.linkError,
    this.summaryError,
    this.summaryByPatient,
  });

  final List<Map<String, dynamic>> linkRows;
  final List<Map<String, dynamic>> summaryRows;
  final Object? linkError;
  final Object? summaryError;

  /// Hasta kimliğine göre farklı sonuç: liste ise satırlar, değilse fırlatılır.
  final Map<String, Object>? summaryByPatient;

  int listeCagrisi = 0;
  int ozetCagrisi = 0;

  @override
  Future<List<Map<String, dynamic>>> fetchLinkedPatients(
    String caregiverId,
  ) async {
    listeCagrisi++;
    if (linkError != null) throw linkError!;
    return linkRows;
  }

  @override
  Future<List<Map<String, dynamic>>> fetchDailySummary(
    String patientId, {
    DateTime? date,
  }) async {
    ozetCagrisi++;
    final ozel = summaryByPatient?[patientId];
    if (ozel != null) {
      if (ozel is List<Map<String, dynamic>>) return ozel;
      throw ozel;
    }
    if (summaryError != null) throw summaryError!;
    return summaryRows;
  }
}

/// Yanıtların ne zaman döneceğini testin belirlediği kaynak.
///
/// Yarış koruması ancak bir sorgu havadayken ikincisi istenirse sınanabilir;
/// hemen çözülen sahte kaynak o dalı hiç çalıştırmaz.
class ElleKontrolluSource implements CaregiverSummarySource {
  final List<Completer<List<Map<String, dynamic>>>> listeIstekleri = [];
  final List<Completer<List<Map<String, dynamic>>>> ozetIstekleri = [];

  @override
  Future<List<Map<String, dynamic>>> fetchLinkedPatients(
    String caregiverId,
  ) {
    final c = Completer<List<Map<String, dynamic>>>();
    listeIstekleri.add(c);
    return c.future;
  }

  @override
  Future<List<Map<String, dynamic>>> fetchDailySummary(
    String patientId, {
    DateTime? date,
  }) {
    final c = Completer<List<Map<String, dynamic>>>();
    ozetIstekleri.add(c);
    return c.future;
  }
}

Map<String, dynamic> link({
  String id = 'link-1',
  String patientId = 'hasta-1',
  String? ad = 'Ayşe Yılmaz',
}) => {
  'id': id,
  'patient_id': patientId,
  'status': 'active',
  'patient': ad == null ? null : {'display_name': ad},
};

Map<String, dynamic> doz({
  String id = 'pm-1',
  String status = 'taken',
  String label = 'Doz onaylandı',
  String ad = 'Örnek İlaç A',
  String saat = '09:00:00',
}) => {
  'patient_medication_id': id,
  'product_name': ad,
  'dose_label': '1 tablet',
  'scheduled_time': saat,
  'status': status,
  'status_label': label,
  'recorded_at': null,
};

Future<void> ekraniAc(
  WidgetTester tester, {
  CaregiverSummaryService? service,
  AuthService? authService,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: CaregiverPage(
          summaryService: service ?? const CaregiverSummaryService(),
          authService: authService ?? const FakeAuthService(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('Yakın ekranı — DEMO modu', () {
    testWidgets('Sunucu hazır değilse temsili içerik ve DEMO etiketi çıkar',
        (tester) async {
      await ekraniAc(tester);

      expect(find.textContaining('TEMSİLİ EKRAN'), findsOneWidget);
      expect(find.text('Örnek Profil 1'), findsOneWidget);
      expect(find.text('DEMO'), findsOneWidget);
      expect(find.byKey(const Key('scan_caregiver_invite_button')), findsNothing);
      expect(find.textContaining('Örnek İlaç A'), findsOneWidget);
    });
  });

  group('Yakın ekranı — sunucu modu', () {
    testWidgets('Hasta ve bugünün dozları sunucudan gelir', (tester) async {
      final fake = FakeSource(
        linkRows: [link()],
        summaryRows: [
          doz(),
          doz(
            id: 'pm-2',
            status: 'not_confirmed',
            label: 'Alımı onaylanmadı',
            ad: 'Örnek İlaç B',
            saat: '13:00:00',
          ),
        ],
      );

      await ekraniAc(tester, service: CaregiverSummaryService(source: fake));

      expect(find.text('Ayşe Yılmaz'), findsOneWidget);
      expect(find.text('Bugün 1 / 2 doz onaylandı'), findsOneWidget);
      expect(find.textContaining('09:00'), findsOneWidget);
      // Doz satırının alt bilgisi: "13:00 · 1 tablet · Alımı onaylanmadı".
      expect(find.textContaining('· Alımı onaylanmadı'), findsOneWidget);
      expect(find.textContaining('TEMSİLİ EKRAN'), findsNothing);
    });

    testWidgets('Bağlı hasta yoksa yönlendirme kartı gösterilir',
        (tester) async {
      final fake = FakeSource(linkRows: const []);

      await ekraniAc(tester, service: CaregiverSummaryService(source: fake));

      expect(
        find.textContaining('Henüz bağlı olduğunuz bir hasta yok'),
        findsOneWidget,
      );
      expect(find.text('Örnek Profil 1'), findsNothing);
      expect(find.byKey(const Key('scan_caregiver_invite_button')), findsOneWidget);
    });

    testWidgets('Hastanın o gün dozu yoksa ayrı metin çıkar', (tester) async {
      final fake = FakeSource(linkRows: [link()], summaryRows: const []);

      await ekraniAc(tester, service: CaregiverSummaryService(source: fake));

      expect(find.text('Ayşe Yılmaz'), findsOneWidget);
      expect(
        find.text('Bugün için planlanmış doz yok.'),
        findsOneWidget,
      );
    });
  });

  group('Yakın ekranı — hata durumları', () {
    testWidgets('Liste alınamazsa DEMO listesine düşülmez', (tester) async {
      final fake = FakeSource(
        linkError: Exception('SocketException: Failed host lookup'),
      );

      await ekraniAc(tester, service: CaregiverSummaryService(source: fake));

      expect(find.textContaining('Sunucuya bağlanılamadı'), findsOneWidget);
      expect(find.text('Tekrar dene'), findsOneWidget);
      expect(find.text('Örnek Profil 1'), findsNothing);
      expect(find.textContaining('TEMSİLİ EKRAN'), findsNothing);
    });

    testWidgets('İzin kaldırıldıysa "Tekrar dene" gösterilmez',
        (tester) async {
      final fake = FakeSource(
        linkError: Exception('42501 hasta_verisine_erisim_yok'),
      );

      await ekraniAc(tester, service: CaregiverSummaryService(source: fake));

      expect(
        find.textContaining('izniniz kaldırıldı'),
        findsOneWidget,
      );
      expect(find.text('Tekrar dene'), findsNothing);
    });

    testWidgets('Bir hastanın izni kalkınca diğerinin verisi görünmeye '
        'devam eder', (tester) async {
      final fake = FakeSource(
        linkRows: [
          link(),
          link(id: 'link-2', patientId: 'hasta-2', ad: 'Mehmet Demir'),
        ],
        summaryByPatient: {
          'hasta-1': <Map<String, dynamic>>[doz()],
          'hasta-2': Exception('42501 hasta_verisine_erisim_yok'),
        },
      );

      await ekraniAc(tester, service: CaregiverSummaryService(source: fake));

      expect(find.text('Ayşe Yılmaz'), findsOneWidget);
      expect(find.text('Bugün 1 / 1 doz onaylandı'), findsOneWidget);
      expect(find.text('Mehmet Demir'), findsOneWidget);
      expect(find.textContaining('izniniz kaldırıldı'), findsOneWidget);
    });

    testWidgets('Sunucu fonksiyonu yoksa veri uydurulmaz', (tester) async {
      final fake = FakeSource(
        linkRows: [link()],
        summaryError: Exception(
          'PGRST202: Could not find the function public.patient_daily_summary',
        ),
      );

      await ekraniAc(tester, service: CaregiverSummaryService(source: fake));

      expect(find.textContaining('henüz hazır değil'), findsOneWidget);
      expect(find.textContaining('doz onaylandı'), findsNothing);
    });
  });

  group('Yakın ekranı — tıbbi/veri dili', () {
    testWidgets('Hiçbir ekranda "alınmadı" ifadesi geçmez', (tester) async {
      final fake = FakeSource(
        linkRows: [link()],
        summaryRows: [
          doz(status: 'not_confirmed', label: 'Alımı onaylanmadı'),
          doz(id: 'pm-2', status: 'upcoming', label: 'Henüz saati gelmedi'),
        ],
      );

      await ekraniAc(tester, service: CaregiverSummaryService(source: fake));

      final tumMetinler = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => (t.data ?? '').trim())
          .toList();

      // Sayfa sonundaki açıklama notu kapsam dışı: kural doz DURUM
      // etiketleri içindir, "alınmadığı anlamına gelmez" gibi açıklayıcı
      // cümleler bilinçli olarak bu kelimeyi olumsuzlayarak kullanır.
      final durumMetinleri = tumMetinler
          .where((m) => !m.startsWith('Not:'))
          .join(' ')
          .toLowerCase();

      expect(durumMetinleri.contains('alımı onaylanmadı'), isTrue);
      expect(
        RegExp(r'(^|[^ı])alınmadı').hasMatch(durumMetinleri),
        isFalse,
        reason: 'Doz durumu "alınmadı" olarak sunulamaz: $durumMetinleri',
      );
      expect(
        tumMetinler.join(' ').toLowerCase().contains('güvenli'),
        isFalse,
      );
    });
  });

  group('Yakın ekranı — yarış koruması', () {
    testWidgets('Önce başlayıp geç dönen yanıt yeni veriyi ezmez',
        (tester) async {
      final fake = ElleKontrolluSource();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CaregiverPage(
              summaryService: CaregiverSummaryService(source: fake),
              authService: const FakeAuthService(),
            ),
          ),
        ),
      );
      await tester.pump();

      // 1. yükleme havada: henüz tamamlanmadı.
      expect(fake.listeIstekleri.length, 1);

      // Havadayken aşağı çekerek yenileme iste: kuyruğa alınmalı,
      // ikinci bir sorgu hemen başlatılmamalı.
      await tester.fling(find.byType(ListView), const Offset(0, 300), 1000);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 1));
      expect(
        fake.listeIstekleri.length,
        1,
        reason: 'Yükleme sürerken ikinci sorgu başlatılmamalı.',
      );

      // Şimdi 1. yükleme ESKİ veriyle dönsün. Özet isteği ancak liste
      // yanıtı geldikten sonra oluşur, o yüzden arada pump gerekiyor.
      fake.listeIstekleri[0].complete([link(ad: 'Eski Ad')]);
      await tester.pump();
      fake.ozetIstekleri[0].complete([doz()]);
      await tester.pump();

      // Kuyruktaki istek şimdi çalışmalı ve YENİ veriyi getirmeli.
      expect(
        fake.listeIstekleri.length,
        2,
        reason: 'Kuyruğa alınan yenileme çalışmalı.',
      );
      fake.listeIstekleri[1].complete([link(ad: 'Yeni Ad')]);
      await tester.pump();
      fake.ozetIstekleri[1].complete([doz()]);
      await tester.pumpAndSettle();

      // Geç dönen ilk yanıt ekranda kalmamalı.
      expect(find.text('Yeni Ad'), findsOneWidget);
      expect(find.text('Eski Ad'), findsNothing);
    });
  });
}
