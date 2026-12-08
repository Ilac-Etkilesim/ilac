import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/models/linked_patient.dart';
import 'package:ilac_yakinlik_takip/services/caregiver_summary_service.dart';

/// Testlerde Supabase yerine kullanılan sahte kaynak.
class FakeCaregiverSummarySource implements CaregiverSummarySource {
  FakeCaregiverSummarySource({
    this.linkRows = const [],
    this.summaryRows = const [],
    this.linkError,
    this.summaryError,
    this.summaryRowsByPatient,
  });

  final List<Map<String, dynamic>> linkRows;
  final List<Map<String, dynamic>> summaryRows;
  final Object? linkError;
  final Object? summaryError;

  /// Hasta kimliğine göre farklı sonuç döndürmek için.
  final Map<String, Object>? summaryRowsByPatient;

  String? sorulanCaregiverId;
  final List<String> sorulanHastalar = [];
  DateTime? sorulanTarih;

  @override
  Future<List<Map<String, dynamic>>> fetchLinkedPatients(
    String caregiverId,
  ) async {
    sorulanCaregiverId = caregiverId;
    if (linkError != null) throw linkError!;
    return linkRows;
  }

  @override
  Future<List<Map<String, dynamic>>> fetchDailySummary(
    String patientId, {
    DateTime? date,
  }) async {
    sorulanHastalar.add(patientId);
    sorulanTarih = date;

    final ozel = summaryRowsByPatient?[patientId];
    if (ozel != null) {
      if (ozel is List<Map<String, dynamic>>) return ozel;
      throw ozel;
    }

    if (summaryError != null) throw summaryError!;
    return summaryRows;
  }
}

Map<String, dynamic> linkSatiri({
  String id = 'link-1',
  String patientId = 'hasta-1',
  String? displayName = 'Ayşe Yılmaz',
}) => {
  'id': id,
  'patient_id': patientId,
  'status': 'active',
  'patient': displayName == null ? null : {'display_name': displayName},
};

Map<String, dynamic> dozSatiri({
  String id = 'pm-1',
  String status = 'taken',
  String? statusLabel = 'Doz onaylandı',
  String? productName = 'Örnek İlaç A',
  String? doseLabel = '1 tablet',
  String? scheduledTime = '09:00:00',
  String? recordedAt,
}) => {
  'patient_medication_id': id,
  'product_gtin': '08699999999999',
  'product_name': productName,
  'dose_label': doseLabel,
  'scheduled_time': scheduledTime,
  'status': status,
  'status_label': statusLabel,
  'recorded_at': recordedAt,
};

void main() {
  group('Hasta listesi', () {
    test('Yalnızca oturumdaki yakının kimliği sunucuya gider', () async {
      final fake = FakeCaregiverSummarySource(linkRows: [linkSatiri()]);
      final service = CaregiverSummaryService(source: fake);

      final sonuc = await service.loadLinkedPatients(caregiverId: 'yakin-1');

      expect(sonuc.basarili, isTrue);
      expect(fake.sorulanCaregiverId, 'yakin-1');
      expect(sonuc.patients.single.patientId, 'hasta-1');
      expect(sonuc.patients.single.gosterilecekAd, 'Ayşe Yılmaz');
    });

    test('Adı olmayan hasta kimlikle gösterilmez, nötr metin kullanılır',
        () async {
      final fake = FakeCaregiverSummarySource(
        linkRows: [linkSatiri(displayName: null)],
      );
      final service = CaregiverSummaryService(source: fake);

      final sonuc = await service.loadLinkedPatients(caregiverId: 'yakin-1');

      final ad = sonuc.patients.single.gosterilecekAd;
      expect(ad, 'Adı girilmemiş hasta');
      expect(ad.contains('hasta-1'), isFalse);
    });

    test('Bozuk satır listeyi düşürmez, yalnızca kendisi atlanır', () async {
      final fake = FakeCaregiverSummarySource(
        linkRows: [
          linkSatiri(),
          {'id': 'link-2'}, // patient_id yok
          linkSatiri(id: 'link-3', patientId: 'hasta-3'),
        ],
      );
      final service = CaregiverSummaryService(source: fake);

      final sonuc = await service.loadLinkedPatients(caregiverId: 'yakin-1');

      expect(sonuc.basarili, isTrue);
      expect(sonuc.patients.map((p) => p.patientId), ['hasta-1', 'hasta-3']);
    });

    test('Ağ hatasında liste boş döner ve hata bildirilir', () async {
      final fake = FakeCaregiverSummarySource(
        linkError: Exception('SocketException: Failed host lookup'),
      );
      final service = CaregiverSummaryService(source: fake);

      final sonuc = await service.loadLinkedPatients(caregiverId: 'yakin-1');

      expect(sonuc.basarili, isFalse);
      expect(sonuc.status, CaregiverSummaryStatus.sunucuHatasi);
      expect(sonuc.patients, isEmpty);
      expect(sonuc.message, contains('Sunucuya bağlanılamadı'));
    });
  });

  group('Günlük doz özeti', () {
    test('Satırlar modele çevrilir, saat HH:mm olarak kırpılır', () async {
      final fake = FakeCaregiverSummarySource(
        summaryRows: [dozSatiri(scheduledTime: '08:30:00')],
      );
      final service = CaregiverSummaryService(source: fake);

      final sonuc = await service.loadDailySummary('hasta-1');

      expect(sonuc.basarili, isTrue);
      expect(fake.sorulanHastalar, ['hasta-1']);
      final doz = sonuc.doses.single;
      expect(doz.scheduledTime, '08:30');
      expect(doz.status, DoseSummaryStatus.taken);
      expect(doz.statusLabel, 'Doz onaylandı');
    });

    test('Sunucunun gönderdiği status_label aynen kullanılır', () async {
      final fake = FakeCaregiverSummarySource(
        summaryRows: [
          dozSatiri(
            status: 'not_confirmed',
            statusLabel: 'Alımı onaylanmadı',
          ),
        ],
      );
      final service = CaregiverSummaryService(source: fake);

      final sonuc = await service.loadDailySummary('hasta-1');

      expect(sonuc.doses.single.statusLabel, 'Alımı onaylanmadı');
    });

    test('Tanınmayan durum gizlenmez, sunucu etiketiyle gösterilir', () async {
      final fake = FakeCaregiverSummarySource(
        summaryRows: [
          dozSatiri(status: 'yeni_bir_durum', statusLabel: 'Sunucu metni'),
        ],
      );
      final service = CaregiverSummaryService(source: fake);

      final sonuc = await service.loadDailySummary('hasta-1');

      expect(sonuc.doses.single.status, DoseSummaryStatus.unknown);
      expect(sonuc.doses.single.statusLabel, 'Sunucu metni');
    });

    test('Etiket boşsa yedek metin kullanılır ve "alınmadı" demez', () async {
      final fake = FakeCaregiverSummarySource(
        summaryRows: [dozSatiri(status: 'not_confirmed', statusLabel: null)],
      );
      final service = CaregiverSummaryService(source: fake);

      final sonuc = await service.loadDailySummary('hasta-1');

      expect(sonuc.doses.single.statusLabel, 'Alımı onaylanmadı');
    });

    test('Tarih verilirse kaynağa aktarılır', () async {
      final fake = FakeCaregiverSummarySource(summaryRows: const []);
      final service = CaregiverSummaryService(source: fake);
      final gun = DateTime(2026, 12, 6);

      await service.loadDailySummary('hasta-1', date: gun);

      expect(fake.sorulanTarih, gun);
    });
  });

  group('Hata sınıflandırma', () {
    test('42501 / hasta_verisine_erisim_yok izin kaldırıldı demektir', () {
      final hata = Exception(
        'PostgrestException(message: hasta_verisine_erisim_yok, code: 42501)',
      );

      expect(
        CaregiverSummaryService.hataDurumu(hata),
        CaregiverSummaryStatus.izinKaldirildi,
      );
      expect(
        CaregiverSummaryService.mapSummaryError(hata, sonuc: 'Alınmadı.'),
        CaregiverSummaryService.izinKaldirildiMesaji,
      );
    });

    test('İzin kaldırıldı mesajı oturum mesajıyla karışmaz', () {
      final izin = Exception('42501 hasta_verisine_erisim_yok');
      final oturum = Exception('JWT expired');

      final izinMetni = CaregiverSummaryService.mapSummaryError(
        izin,
        sonuc: 'Doz özeti alınamadı.',
      );
      final oturumMetni = CaregiverSummaryService.mapSummaryError(
        oturum,
        sonuc: 'Doz özeti alınamadı.',
      );

      expect(izinMetni, contains('izniniz kaldırıldı'));
      expect(izinMetni.toLowerCase(), isNot(contains('oturum')));
      expect(
        CaregiverSummaryService.hataDurumu(oturum),
        CaregiverSummaryStatus.oturumGerekli,
      );
      expect(oturumMetni, contains('oturum'));
    });

    test('PGRST202 sunucu tarafı hazır değil demektir', () {
      final hata = Exception(
        'PGRST202: Could not find the function public.patient_daily_summary',
      );

      expect(
        CaregiverSummaryService.hataDurumu(hata),
        CaregiverSummaryStatus.sunucuHazirDegil,
      );
      expect(
        CaregiverSummaryService.mapSummaryError(hata, sonuc: 'Alınamadı.'),
        contains('henüz hazır değil'),
      );
    });

    test('hasta_belirtilmedi ayrı metin verir', () {
      final hata = Exception('hasta_belirtilmedi (22023)');

      expect(
        CaregiverSummaryService.mapSummaryError(hata, sonuc: 'Alınamadı.'),
        contains('Hasta belirtilmedi'),
      );
    });
  });

  group('Tıbbi/veri dili', () {
    test('Hiçbir hata metni "alınmadı" demez', () {
      final hatalar = <Object>[
        Exception('SocketException: Failed host lookup'),
        Exception('JWT expired'),
        Exception('42501 hasta_verisine_erisim_yok'),
        Exception('PGRST202: Could not find the function'),
        Exception('beklenmeyen'),
      ];

      for (final hata in hatalar) {
        final metin = CaregiverSummaryService.mapSummaryError(
          hata,
          sonuc: 'Doz özeti alınamadı.',
        );
        expect(
          metin.toLowerCase(),
          isNot(contains('alınmadı')),
          reason: 'Hata metni "alınmadı" içeremez: $metin',
        );
        expect(metin.toLowerCase(), isNot(contains('güvenli')));
      }
    });

    test('DEMO veri açıkça temsili olarak işaretlenir', () {
      expect(CaregiverSummaryService.demoPatient().isDemo, isTrue);
      final etiketler = CaregiverSummaryService.demoDoses()
          .map((d) => d.statusLabel)
          .toList();
      expect(etiketler, isNot(contains('alınmadı')));
    });
  });

  group('Oturum kapısı', () {
    test('Kaynak yokken servis patlamaz, DEMO durumu döner', () async {
      const service = CaregiverSummaryService();

      final liste = await service.loadLinkedPatients();
      final ozet = await service.loadDailySummary('hasta-1');

      expect(liste.basarili, isFalse);
      expect(liste.status, CaregiverSummaryStatus.yapilandirilmamis);
      expect(liste.message, contains('DEMO'));
      expect(ozet.basarili, isFalse);
      expect(ozet.message, contains('DEMO'));
    });

    test('sunucuyaHazir kaynak verilince true olur', () {
      final service = CaregiverSummaryService(
        source: FakeCaregiverSummarySource(),
      );

      expect(service.sunucuyaHazir, isTrue);
      expect(const CaregiverSummaryService().sunucuyaHazir, isFalse);
    });
  });
}
