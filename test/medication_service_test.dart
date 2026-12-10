import 'package:flutter_test/flutter_test.dart';
import 'package:ilac_yakinlik_takip/models/patient_medication.dart';
import 'package:ilac_yakinlik_takip/services/medication_service.dart';

/// Testlerde Supabase yerine kullanılan sahte kaynak.
class FakeMedicationSource implements MedicationSource {
  FakeMedicationSource({
    this.rows = const [],
    this.insertResult,
    this.listError,
    this.insertError,
    this.setActiveError,
    this.confirmError,
    this.setScheduledTimeError,
    this.setScheduledTimeResult = true,
  });

  final List<Map<String, dynamic>> rows;
  final Map<String, dynamic>? insertResult;
  final Object? listError;
  final Object? insertError;
  final Object? setActiveError;
  final Object? confirmError;
  final Object? setScheduledTimeError;
  final bool setScheduledTimeResult;

  bool insertCagrildi = false;
  int tekliInsertSayisi = 0;
  int topluInsertSayisi = 0;

  List<String> eklenenSaatler = [];
  String? eklenenEczaciNotu;

  String? pasifeAlinan;
  String? onaylanan;
  String? saatiDegisenIlac;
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
  }) async {
    insertCagrildi = true;
    tekliInsertSayisi++;

    if (insertError != null) throw insertError!;

    return insertResult;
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
    insertCagrildi = true;
    topluInsertSayisi++;

    eklenenSaatler = List<String>.of(scheduledTimes);
    eklenenEczaciNotu = pharmacistNote;

    if (insertError != null) throw insertError!;

    return [
      for (var i = 0; i < scheduledTimes.length; i++)
        {
          ...satir(
            id: 'yeni-${i + 1}',
            gtin: productGtin,
            saat: scheduledTimes[i],
          ),
          'dose_label': doseLabel,
          'pharmacist_note': pharmacistNote,
          'expiry_date': expiryDate?.toIso8601String().split('T').first,
          'lot_number': lotNumber,
        },
    ];
  }

  @override
  Future<void> setActive(String id, bool active) async {
    if (setActiveError != null) throw setActiveError!;
    pasifeAlinan = id;
  }

  @override
  Future<bool> setScheduledTime(String id, String scheduledTime) async {
    saatiDegisenIlac = id;
    yeniSaat = scheduledTime;

    if (setScheduledTimeError != null) {
      throw setScheduledTimeError!;
    }

    return setScheduledTimeResult;
  }

  @override
  Future<Map<String, dynamic>?> confirmDose(
    String medicationId, {
    DateTime? date,
  }) async {
    if (confirmError != null) throw confirmError!;

    onaylanan = medicationId;

    return {'status': 'ok'};
  }
}

Map<String, dynamic> satir({
  String id = 'a1',
  String gtin = '99990000000008',
  String saat = '08:00:00',
  bool aktif = true,
  bool demo = true,
  String urunAdi = 'Örnek Ürün A',
  List<String> etkenler = const ['demo_etken_a'],
  String? eczaciNotu,
}) => {
  'id': id,
  'product_gtin': gtin,
  'dose_label': '1 tablet',
  'scheduled_time': saat,
  'active': aktif,
  'pharmacist_note': eczaciNotu,
  'products': {
    'display_name': urunAdi,
    'is_demo': demo,
    'product_ingredients': [
      for (final e in etkenler)
        {
          'ingredients': {'display_name': null, 'normalized_name': e},
        },
    ],
  },
};

void main() {
  test('Tek dozda SKT ve lot bilgileri kaydedilir', () async {
    final fake = FakeMedicationSource();
    final service = MedicationService(source: fake, patientId: 'hasta-1');

    final r = await service.addMedication(
      productGtin: '99990000000008',
      doseLabel: '1 tablet',
      scheduledTime: '08:00',
      expiryDate: DateTime(2027, 6, 30),
      lotNumber: 'LOT12345',
    );

    expect(r.basarili, isTrue);
    expect(fake.topluInsertSayisi, 1);
    expect(fake.eklenenSaatler, ['08:00']);
    expect(r.medication?.expiryDate, DateTime(2027, 6, 30));
    expect(r.medication?.lotNumber, 'LOT12345');
  });

  test('Coklu dozda SKT ve lot bilgileri aktarilir', () async {
    final fake = FakeMedicationSource();
    final service = MedicationService(source: fake, patientId: 'hasta-1');

    final r = await service.addMedication(
      productGtin: '99990000000008',
      doseLabel: '1 tablet',
      scheduledTimes: ['08:00', '14:00', '20:00'],
      expiryDate: DateTime(2027, 12, 31),
      lotNumber: 'PARTI456',
    );

    expect(r.basarili, isTrue);
    expect(fake.topluInsertSayisi, 1);
    expect(fake.eklenenSaatler, ['08:00', '14:00', '20:00']);
    expect(r.medication?.expiryDate, DateTime(2027, 12, 31));
    expect(r.medication?.lotNumber, 'PARTI456');
  });
  test('SKT ve lot bilgileri modelde doğru okunur', () {
    final row = satir()
      ..addAll({'expiry_date': '2027-06-30', 'lot_number': 'LOT12345'});

    final medication = PatientMedication.fromJson(row);

    expect(medication.expiryDate, DateTime(2027, 6, 30));
    expect(medication.lotNumber, 'LOT12345');
  });

  test('Eski kayıtlarda SKT ve lot boş olabilir', () {
    final medication = PatientMedication.fromJson(satir());

    expect(medication.expiryDate, isNull);
    expect(medication.lotNumber, isNull);
  });
  oturumKapisiTestleri();

  group('PatientMedication modeli', () {
    test('iç içe ürün ve etken maddeler ayrıştırılır', () {
      final m = PatientMedication.fromJson(
        satir(etkenler: ['parasetamol', 'kafein']),
      );

      expect(m.productName, 'Örnek Ürün A');
      expect(m.ingredients, ['parasetamol', 'kafein']);
      expect(m.isDemo, isTrue);
    });

    test('saat HH:mm biçimine kırpılır ve ayrıştırılır', () {
      final m = PatientMedication.fromJson(satir(saat: '08:30:00'));

      expect(m.scheduledTime, '08:30');
      expect(m.timeOfDay?.hour, 8);
      expect(m.timeOfDay?.minute, 30);
    });

    test('bozuk saat null döner — yanlış saate hatırlatma kurulmaz', () {
      final m = PatientMedication.fromJson(satir(saat: 'abc'));

      expect(m.timeOfDay, isNull);
    });

    test('aynı etken madde iki kez listelenmez', () {
      final m = PatientMedication.fromJson(
        satir(etkenler: ['parasetamol', 'Parasetamol']),
      );

      expect(m.ingredients, hasLength(1));
    });

    test('reminderId aynı uuid için her zaman aynı sayıyı verir', () {
      final a = PatientMedication.fromJson(
        satir(id: 'f47ac10b-58cc-4372-a567-0e02b2c3d479'),
      );

      final b = PatientMedication.fromJson(
        satir(id: 'f47ac10b-58cc-4372-a567-0e02b2c3d479'),
      );

      expect(a.reminderId, b.reminderId);
      expect(a.reminderId, greaterThan(0));
    });

    test('farklı uuid farklı reminderId verir', () {
      final a = PatientMedication.fromJson(
        satir(id: 'f47ac10b-58cc-4372-a567-0e02b2c3d479'),
      );

      final b = PatientMedication.fromJson(
        satir(id: '550e8400-e29b-41d4-a716-446655440000'),
      );

      expect(a.reminderId, isNot(b.reminderId));
    });

    test('reminderId bildirim kimliği sınırları içinde kalır', () {
      for (final id in [
        'a',
        'f47ac10b-58cc-4372-a567-0e02b2c3d479',
        'zzzz-9999',
      ]) {
        final m = PatientMedication.fromJson(satir(id: id));

        expect(m.reminderId, inInclusiveRange(0, 0x3FFFFFFF));
      }
    });

    test('etken madde yoksa boş liste döner (yok değil, kayıtlı değil)', () {
      final m = PatientMedication.fromJson(satir(etkenler: []));

      expect(m.ingredients, isEmpty);
    });

    test('eczacı notu modelde doğru ayrıştırılır', () {
      final m = PatientMedication.fromJson(
        satir(eczaciNotu: 'Eczacınıza danışınız.'),
      );

      expect(m.pharmacistNote, 'Eczacınıza danışınız.');
    });

    test('eczacı notu yoksa null döner', () {
      final m = PatientMedication.fromJson(satir());

      expect(m.pharmacistNote, isNull);
    });

    test('eski kayıtlarda eczacı notu alanı bulunmasa da model çalışır', () {
      final row = satir()..remove('pharmacist_note');

      final m = PatientMedication.fromJson(row);

      expect(m.pharmacistNote, isNull);
    });
  });

  group('MedicationService — listeleme', () {
    test('satırlar modele çevrilir', () async {
      final service = MedicationService(
        source: FakeMedicationSource(
          rows: [
            satir(),
            satir(id: 'a2', saat: '20:00:00'),
          ],
        ),
      );

      final r = await service.listMedications();

      expect(r.basarili, isTrue);
      expect(r.items, hasLength(2));
      expect(r.items.last.scheduledTime, '20:00');
    });

    test('ağ hatası sunucuHatasi döner, boş liste gibi davranmaz', () async {
      final service = MedicationService(
        source: FakeMedicationSource(
          listError: Exception('SocketException: Failed host lookup'),
        ),
      );

      final r = await service.listMedications();

      expect(r.status, MedicationOpStatus.sunucuHatasi);
      expect(r.basarili, isFalse);
      expect(r.message, contains('bağlanılamadı'));
    });

    test('yetki hatası oturumGerekli döner', () async {
      final service = MedicationService(
        source: FakeMedicationSource(listError: Exception('permission denied')),
      );

      final r = await service.listMedications();

      expect(r.status, MedicationOpStatus.oturumGerekli);
    });

    test('Supabase yapılandırılmamışsa istisna fırlatmaz', () async {
      const service = MedicationService();

      final r = await service.listMedications();

      expect(r.status, MedicationOpStatus.yapilandirilmamis);

      expect(r.message, contains('DEMO'));
    });
  });

  group('MedicationService — ekleme', () {
    test('aynı ürün ve saat tekrar eklenmez', () async {
      final fake = FakeMedicationSource(rows: [satir()]);

      final service = MedicationService(source: fake, patientId: 'hasta-1');

      final r = await service.addMedication(
        productGtin: '99990000000008',
        doseLabel: '1 tablet',
        scheduledTime: '08:00',
      );

      expect(r.status, MedicationOpStatus.zatenEkli);
      expect(fake.insertCagrildi, isFalse);
      expect(r.message, contains('zaten var'));
    });

    test('aynı ürün farklı saatte eklenebilir', () async {
      final fake = FakeMedicationSource(
        rows: [satir()],
        insertResult: satir(id: 'a2', saat: '14:00:00'),
      );

      final service = MedicationService(source: fake, patientId: 'hasta-1');

      final r = await service.addMedication(
        productGtin: '99990000000008',
        doseLabel: '1 tablet',
        scheduledTime: '14:00',
      );

      expect(r.basarili, isTrue);
      expect(fake.insertCagrildi, isTrue);
      expect(fake.tekliInsertSayisi, 1);
      expect(r.medication?.scheduledTime, '14:00');
    });

    test('pasif ürün aynı saatte yeniden eklenebilir', () async {
      final fake = FakeMedicationSource(
        rows: [satir(aktif: false)],
        insertResult: satir(id: 'a2'),
      );

      final service = MedicationService(source: fake, patientId: 'hasta-1');

      final r = await service.addMedication(
        productGtin: '99990000000008',
        doseLabel: '1 tablet',
        scheduledTime: '08:00',
      );

      expect(r.basarili, isTrue);
      expect(fake.tekliInsertSayisi, 1);
    });

    test('üç doz saati tek toplu istekte gönderilir', () async {
      final fake = FakeMedicationSource();

      final service = MedicationService(source: fake, patientId: 'hasta-1');

      final onceki = MedicationService.medicationsChanged.value;

      final r = await service.addMedication(
        productGtin: '99990000000008',
        doseLabel: '1 tablet',
        scheduledTimes: ['08:00', '14:00', '20:00'],
      );

      expect(r.basarili, isTrue);
      expect(fake.topluInsertSayisi, 1);
      expect(fake.tekliInsertSayisi, 0);

      expect(fake.eklenenSaatler, ['08:00', '14:00', '20:00']);

      expect(MedicationService.medicationsChanged.value, onceki + 1);
    });

    test('eczacı notu kaydedilir ve modelde okunur', () async {
      final fake = FakeMedicationSource();

      final service = MedicationService(source: fake, patientId: 'hasta-1');

      const note =
          'Risk değerlendirmesi tamamlanamadı. '
          'Eczacınıza danışınız.';

      final r = await service.addMedication(
        productGtin: '99990000000008',
        doseLabel: '1 tablet',
        scheduledTimes: ['08:00', '20:00'],
        pharmacistNote: note,
      );

      expect(r.basarili, isTrue);
      expect(fake.eklenenEczaciNotu, note);
      expect(r.medication?.pharmacistNote, note);
      expect(fake.topluInsertSayisi, 1);
    });

    test('tek doz ve eczacı notu birlikte kaydedilir', () async {
      final fake = FakeMedicationSource();

      final service = MedicationService(source: fake, patientId: 'hasta-1');

      final r = await service.addMedication(
        productGtin: '99990000000008',
        doseLabel: '1 tablet',
        scheduledTime: '08:00',
        pharmacistNote: 'Eczacınıza danışınız.',
      );

      expect(r.basarili, isTrue);
      expect(fake.topluInsertSayisi, 1);
      expect(fake.eklenenSaatler, ['08:00']);

      expect(r.medication?.pharmacistNote, 'Eczacınıza danışınız.');
    });

    test('seçilen saatlerden biri kayıtlıysa hiç eklenmez', () async {
      final fake = FakeMedicationSource(rows: [satir()]);

      final service = MedicationService(source: fake, patientId: 'hasta-1');

      final r = await service.addMedication(
        productGtin: '99990000000008',
        doseLabel: '1 tablet',
        scheduledTimes: ['08:00', '14:00', '20:00'],
      );

      expect(r.status, MedicationOpStatus.zatenEkli);
      expect(fake.insertCagrildi, isFalse);
      expect(fake.topluInsertSayisi, 0);
    });

    test('aynı saat iki kez seçilemez', () async {
      final fake = FakeMedicationSource();

      final service = MedicationService(source: fake, patientId: 'hasta-1');

      final r = await service.addMedication(
        productGtin: '99990000000008',
        doseLabel: '1 tablet',
        scheduledTimes: ['08:00', '08:00'],
      );

      expect(r.basarili, isFalse);
      expect(fake.insertCagrildi, isFalse);
    });

    test('geçersiz saatler reddedilir', () async {
      final fake = FakeMedicationSource();

      final service = MedicationService(source: fake, patientId: 'hasta-1');

      final r = await service.addMedication(
        productGtin: '99990000000008',
        doseLabel: '1 tablet',
        scheduledTimes: ['08:00', '25:70'],
      );

      expect(r.basarili, isFalse);
      expect(fake.insertCagrildi, isFalse);
    });

    test('üçten fazla doz saati reddedilir', () async {
      final fake = FakeMedicationSource();

      final service = MedicationService(source: fake, patientId: 'hasta-1');

      final r = await service.addMedication(
        productGtin: '99990000000008',
        doseLabel: '1 tablet',
        scheduledTimes: ['08:00', '12:00', '16:00', '20:00'],
      );

      expect(r.basarili, isFalse);
      expect(fake.insertCagrildi, isFalse);
    });

    test('boş saat listesi reddedilir', () async {
      final fake = FakeMedicationSource();

      final service = MedicationService(source: fake, patientId: 'hasta-1');

      final r = await service.addMedication(
        productGtin: '99990000000008',
        doseLabel: '1 tablet',
        scheduledTimes: [],
      );

      expect(r.basarili, isFalse);
      expect(fake.insertCagrildi, isFalse);
    });

    test('tekli ve çoklu saat parametreleri birlikte kullanılamaz', () async {
      final fake = FakeMedicationSource();

      final service = MedicationService(source: fake, patientId: 'hasta-1');

      final r = await service.addMedication(
        productGtin: '99990000000008',
        doseLabel: '1 tablet',
        scheduledTime: '08:00',
        scheduledTimes: ['14:00', '20:00'],
      );

      expect(r.basarili, isFalse);
      expect(fake.insertCagrildi, isFalse);
    });

    test('500 karakterlik eczacı notu kabul edilir', () async {
      final fake = FakeMedicationSource();

      final service = MedicationService(source: fake, patientId: 'hasta-1');

      final note = List.filled(500, 'a').join();

      final r = await service.addMedication(
        productGtin: '99990000000008',
        doseLabel: '1 tablet',
        scheduledTime: '08:00',
        pharmacistNote: note,
      );

      expect(r.basarili, isTrue);
      expect(fake.eklenenEczaciNotu, note);
    });

    test('500 karakteri aşan eczacı notu reddedilir', () async {
      final fake = FakeMedicationSource();

      final service = MedicationService(source: fake, patientId: 'hasta-1');

      final r = await service.addMedication(
        productGtin: '99990000000008',
        doseLabel: '1 tablet',
        scheduledTime: '08:00',
        pharmacistNote: List.filled(501, 'a').join(),
      );

      expect(r.basarili, isFalse);
      expect(fake.insertCagrildi, isFalse);
      expect(r.message, contains('500'));
    });

    test('liste kontrolü başarısızsa ilaç eklenmez', () async {
      final fake = FakeMedicationSource(
        listError: Exception('SocketException'),
      );

      final service = MedicationService(source: fake, patientId: 'hasta-1');

      final r = await service.addMedication(
        productGtin: '99990000000008',
        doseLabel: '1 tablet',
        scheduledTimes: ['08:00', '20:00'],
      );

      expect(r.basarili, isFalse);
      expect(fake.insertCagrildi, isFalse);
    });

    test('toplu eklemede ağ hatası başarı olarak gösterilmez', () async {
      final fake = FakeMedicationSource(
        insertError: Exception('SocketException'),
      );

      final service = MedicationService(source: fake, patientId: 'hasta-1');

      final onceki = MedicationService.medicationsChanged.value;

      final r = await service.addMedication(
        productGtin: '99990000000008',
        doseLabel: '1 tablet',
        scheduledTimes: ['08:00', '14:00', '20:00'],
      );

      expect(r.basarili, isFalse);
      expect(r.status, MedicationOpStatus.sunucuHatasi);
      expect(fake.topluInsertSayisi, 1);
      expect(fake.tekliInsertSayisi, 0);
      expect(r.message, contains('tamamlanmadı'));

      expect(MedicationService.medicationsChanged.value, onceki);
    });

    test('yapılandırma yoksa "eklendi" denmez', () async {
      const service = MedicationService();

      final r = await service.addMedication(
        productGtin: '99990000000008',
        doseLabel: '1 tablet',
        scheduledTime: '09:00',
      );

      expect(r.basarili, isFalse);
      expect(r.message, contains('eklenmedi'));
    });
  });

  group('MedicationService — pasife alma', () {
    test('başarılı', () async {
      final fake = FakeMedicationSource();

      final service = MedicationService(source: fake);

      final r = await service.setActive('a1', false);

      expect(r.basarili, isTrue);
      expect(fake.pasifeAlinan, 'a1');
    });

    test('hata durumunda başarılı denmez', () async {
      final service = MedicationService(
        source: FakeMedicationSource(setActiveError: Exception('timeout')),
      );

      final r = await service.setActive('a1', false);

      expect(r.basarili, isFalse);
      expect(r.message, contains('tamamlanmadı'));
    });
  });

  group('MedicationService — saat değiştirme', () {
    test('geçerli saat başarıyla kaydedilir', () async {
      final fake = FakeMedicationSource();

      final service = MedicationService(source: fake);

      final r = await service.setScheduledTime('a1', '14:30');

      expect(r.basarili, isTrue);
      expect(fake.saatiDegisenIlac, 'a1');
      expect(fake.yeniSaat, '14:30');
    });

    test('geçersiz saat sunucuya gönderilmez', () async {
      final fake = FakeMedicationSource();

      final service = MedicationService(source: fake);

      final r = await service.setScheduledTime('a1', '25:70');

      expect(r.basarili, isFalse);
      expect(fake.saatiDegisenIlac, isNull);
    });

    test('kayıt güncellenmezse başarılı denmez', () async {
      final fake = FakeMedicationSource(setScheduledTimeResult: false);

      final service = MedicationService(source: fake);

      final onceki = MedicationService.medicationsChanged.value;

      final r = await service.setScheduledTime('a1', '15:00');

      expect(r.basarili, isFalse);

      expect(MedicationService.medicationsChanged.value, onceki);
    });

    test('ağ hatasında başarılı denmez', () async {
      final fake = FakeMedicationSource(
        setScheduledTimeError: Exception('SocketException'),
      );

      final service = MedicationService(source: fake);

      final onceki = MedicationService.medicationsChanged.value;

      final r = await service.setScheduledTime('a1', '16:00');

      expect(r.basarili, isFalse);
      expect(r.status, MedicationOpStatus.sunucuHatasi);

      expect(MedicationService.medicationsChanged.value, onceki);
    });

    test('başarılı değişiklik bildirimi tetikler', () async {
      final fake = FakeMedicationSource();

      final service = MedicationService(source: fake);

      final onceki = MedicationService.medicationsChanged.value;

      final r = await service.setScheduledTime('a1', '18:30');

      expect(r.basarili, isTrue);

      expect(MedicationService.medicationsChanged.value, onceki + 1);
    });
  });

  group('MedicationService — doz onayı', () {
    test('başarılı onay', () async {
      final fake = FakeMedicationSource();

      final service = MedicationService(source: fake);

      final r = await service.confirmDose('a1');

      expect(r.basarili, isTrue);
      expect(fake.onaylanan, 'a1');
    });

    test(
      'confirm_dose sunucuda yoksa sunucuHazirDegil döner (#82 öncesi)',
      () async {
        final service = MedicationService(
          source: FakeMedicationSource(
            confirmError: Exception(
              'PGRST202: Searched for the function public.confirm_dose',
            ),
          ),
        );

        final r = await service.confirmDose('a1');

        expect(r.status, MedicationOpStatus.sunucuHazirDegil);

        expect(r.basarili, isFalse);
        expect(r.message, contains('onaylanmadı'));
      },
    );

    test('ağ hatasında onaylandı denmez', () async {
      final service = MedicationService(
        source: FakeMedicationSource(
          confirmError: Exception('SocketException'),
        ),
      );

      final r = await service.confirmDose('a1');

      expect(r.basarili, isFalse);
      expect(r.message, contains('tamamlanmadı'));
    });
  });

  group('MedicationService — tıbbi/veri dili', () {
    test('hiçbir hata metni işlemi başarılı göstermez', () {
      final mesajlar = [
        MedicationService.mapMedicationError(Exception('SocketException')),
        MedicationService.mapMedicationError(Exception('permission denied')),
        MedicationService.mapMedicationError(
          Exception('foreign key violation'),
        ),
        MedicationService.mapMedicationError(Exception('bilinmeyen')),
      ];

      for (final m in mesajlar) {
        final lower = m.toLowerCase();

        expect(lower, isNot(contains('eklendi')));
        expect(lower, isNot(contains('onaylandı')));
        expect(lower, isNot(contains('kaydedildi')));
      }
    });

    test('katalogda olmayan ürün için açık mesaj', () {
      final m = MedicationService.mapMedicationError(
        Exception('23503 foreign key violation'),
      );

      expect(m, contains('katalogda bulunamadı'));
      expect(m, contains('eklenmedi'));
    });
  });
}

void oturumKapisiTestleri() {
  group('MedicationService — oturum kapısı', () {
    test('Supabase başlatılmadığında hasSession false döner', () {
      expect(MedicationService.hasSession, isFalse);
    });

    test('Kaynak yokken listMedications yapilandirilmamis döner ve '
        'sunucuya gidilmez', () async {
      const service = MedicationService();

      final sonuc = await service.listMedications();

      expect(sonuc.status, MedicationOpStatus.yapilandirilmamis);

      expect(sonuc.message, contains('yapılandırılmadı'));
    });

    test('Kaynak yokken confirmDose "onaylandı" demez', () async {
      const service = MedicationService();

      final sonuc = await service.confirmDose('id-1');

      expect(sonuc.basarili, isFalse);
      expect(sonuc.message, contains('gönderilmedi'));
    });
  });
}
