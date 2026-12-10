import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/patient_medication.dart';

/// Bir ilaç işleminin sonucu.
///
/// **Tıbbi/veri sınırı:** `basarisiz` hiçbir zaman "eklendi" veya "onaylandı"
/// gibi sunulmaz (Issue #62: *"Ağ hatasında 'eklendi' denmiyor"*).
enum MedicationOpStatus {
  /// İşlem sunucuda tamamlandı.
  basarili,

  /// Aynı ürün ve doz saati hastanın listesinde zaten aktif.
  zatenEkli,

  /// Supabase yapılandırılmamış (DEMO modu) — sunucuya hiç gidilmedi.
  yapilandirilmamis,

  /// Oturum yok veya yetki reddedildi.
  oturumGerekli,

  /// Sunucuya ulaşılamadı veya beklenmeyen hata.
  sunucuHatasi,

  /// Sunucu tarafı henüz hazır değil (ör. `confirm_dose` fonksiyonu yok).
  /// Geçici bir durumdur ve "onaylanmadı" olarak gösterilmelidir.
  sunucuHazirDegil,
}

@immutable
class MedicationOpResult {
  const MedicationOpResult(this.status, {this.medication, this.message});

  final MedicationOpStatus status;
  final PatientMedication? medication;
  final String? message;

  bool get basarili => status == MedicationOpStatus.basarili;
}

@immutable
class MedicationListResult {
  const MedicationListResult(
    this.status, {
    this.items = const [],
    this.message,
  });

  final MedicationOpStatus status;
  final List<PatientMedication> items;
  final String? message;

  bool get basarili => status == MedicationOpStatus.basarili;
}

/// `patient_medications` ve `confirm_dose` erişimini soyutlar.
/// Testlerde sahte kaynak verilebilsin diye ayrıştırılmıştır.
abstract class MedicationSource {
  Future<List<Map<String, dynamic>>> fetchMedications({
    required bool activeOnly,
  });

  Future<Map<String, dynamic>?> insertMedication({
    required String patientId,
    required String productGtin,
    required String doseLabel,
    required String scheduledTime,
  });

  /// Birden fazla doz saatini tek istekle kaydeder.
  Future<List<Map<String, dynamic>>> insertMedications({
    required String patientId,
    required String productGtin,
    required String doseLabel,
    required List<String> scheduledTimes,
    String? pharmacistNote,
    DateTime? expiryDate,
    String? lotNumber,
  });

  Future<void> setActive(String id, bool active);

  Future<bool> setScheduledTime(String id, String scheduledTime);

  /// `confirm_dose(p_patient_medication_id, p_scheduled_date)` çağırır.
  Future<Map<String, dynamic>?> confirmDose(
    String medicationId, {
    DateTime? date,
  });
}

/// Supabase/PostgREST üzerinden çalışan kaynak.
class SupabaseMedicationSource implements MedicationSource {
  const SupabaseMedicationSource(this._client);

  final SupabaseClient _client;

  /// Ürün adı ve etken maddeler tek sorguda alınır; Merve'nin hatırlatma
  /// planlaması ve Gizem'in "Listeme ekle" akışı aynı veriyi kullanır.
  static const _select =
      'id,product_gtin,dose_label,scheduled_time,active,pharmacist_note,expiry_date,lot_number,'
      'products(display_name,is_demo,product_ingredients(ingredients(display_name,normalized_name)))';

  @override
  Future<List<Map<String, dynamic>>> fetchMedications({
    required bool activeOnly,
  }) async {
    final query = _client.from('patient_medications').select(_select);
    final rows = activeOnly
        ? await query.eq('active', true).order('scheduled_time')
        : await query.order('scheduled_time');

    return List<Map<String, dynamic>>.from(rows as List);
  }

  @override
  Future<Map<String, dynamic>?> insertMedication({
    required String patientId,
    required String productGtin,
    required String doseLabel,
    required String scheduledTime,
  }) async {
    final rows = await _client
        .from('patient_medications')
        .insert({
          'patient_id': patientId,
          'product_gtin': productGtin,
          'dose_label': doseLabel,
          'scheduled_time': scheduledTime,
        })
        .select(_select);

    final list = List<Map<String, dynamic>>.from(rows as List);
    return list.isEmpty ? null : list.first;
  }

  /// Her doz saati ayrı satırdır ancak bütün satırlar tek INSERT
  /// isteğiyle gönderilir. Böylece kısmi kayıt oluşması önlenir.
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
    final payload = [
      for (final time in scheduledTimes)
        {
          'patient_id': patientId,
          'product_gtin': productGtin,
          'dose_label': doseLabel,
          'scheduled_time': time,
          'pharmacist_note': pharmacistNote,
          'expiry_date': expiryDate?.toIso8601String().split('T').first,
          'lot_number': lotNumber,
        },
    ];

    final rows = await _client
        .from('patient_medications')
        .insert(payload)
        .select(_select);

    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<void> setActive(String id, bool active) async {
    // RLS yalnızca active/dose_label/scheduled_time sütunlarına izin veriyor
    // (#15). product_gtin bilerek değiştirilemez.
    await _client
        .from('patient_medications')
        .update({'active': active})
        .eq('id', id);
  }

  @override
  Future<bool> setScheduledTime(String id, String scheduledTime) async {
    final rows = await _client
        .from('patient_medications')
        .update({'scheduled_time': scheduledTime})
        .eq('id', id)
        .eq('active', true)
        .select('id');

    return rows.length == 1;
  }

  @override
  Future<Map<String, dynamic>?> confirmDose(
    String medicationId, {
    DateTime? date,
  }) async {
    final params = <String, dynamic>{'p_patient_medication_id': medicationId};

    if (date != null) {
      // Sunucu "bugün"ü Türkiye saatiyle kendi hesaplar; tarih yalnızca
      // açıkça istendiğinde gönderilir (Metehan'ın #82 sözleşmesi).
      final y = date.year.toString().padLeft(4, '0');
      final m = date.month.toString().padLeft(2, '0');
      final d = date.day.toString().padLeft(2, '0');
      params['p_scheduled_date'] = '$y-$m-$d';
    }

    final response = await _client.rpc<dynamic>('confirm_dose', params: params);

    if (response is Map) {
      return Map<String, dynamic>.from(response);
    }

    return null;
  }
}

/// Hastanın sunucudaki ilaç listesini yöneten ortak servis (Issue #61 / S5-02).
///
/// S5-03 (Gizem — "Listeme ekle") ve S5-06 (Merve — hatırlatma planlama)
/// bu servisi kullanır; sözleşme burada tanımlıdır.
///
/// Hiçbir metot istisna fırlatmaz: her hata bir [MedicationOpStatus] olarak
/// döner, böylece arayüz "eklendi/onaylandı" demeden önce durumu kontrol eder.
class MedicationService {
  static final ValueNotifier<int> medicationsChanged = ValueNotifier<int>(0);

  const MedicationService({MedicationSource? source, String? patientId})
    : _sourceOverride = source,
      _patientIdOverride = patientId;

  final MedicationSource? _sourceOverride;

  /// Testler ve özel durumlar için hasta kimliği. Verilmezse oturumdan alınır.
  final String? _patientIdOverride;

  static bool get isConfigured {
    try {
      Supabase.instance;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Açık bir oturum var mı? `patient_medications` ve `dose_events` yalnızca
  /// `authenticated` rolüne açıktır ve RLS `patient_id = auth.uid()` ister;
  /// oturum yokken istek atmak kesin olarak yetki hatası döndürür.
  static bool get hasSession {
    try {
      return Supabase.instance.client.auth.currentUser != null;
    } catch (_) {
      return false;
    }
  }

  /// Kullanılacak kaynak; Supabase başlatılmamışsa veya oturum yoksa null.
  MedicationSource? get source {
    if (_sourceOverride != null) return _sourceOverride;

    try {
      final client = Supabase.instance.client;

      if (client.auth.currentUser == null) return null;

      return SupabaseMedicationSource(client);
    } catch (_) {
      return null;
    }
  }

  /// Sunucudan okumaya hazır mı? Testlerde kaynak verildiyse de true döner,
  /// böylece arayüz sunucu modunu Supabase olmadan da gösterebilir.
  bool get sunucuyaHazir => _sourceOverride != null || hasSession;

  /// Kaynak yokken dönecek durum: yapılandırma mı eksik, oturum mu yok.
  MedicationOpStatus get _kaynakYokDurumu => isConfigured
      ? MedicationOpStatus.oturumGerekli
      : MedicationOpStatus.yapilandirilmamis;

  /// Kaynak yokken gösterilecek mesaj. [sonuc] işlemin yapılmadığını söyler.
  String _kaynakYokMesaji(String sonuc) => isConfigured
      ? 'Oturum açılmadı (DEMO modu). $sonuc'
      : 'Sunucu bağlantısı yapılandırılmadı (DEMO modu). $sonuc';

  /// Giriş yapmış hastanın kimliği; oturum yoksa null.
  /// (RLS zaten `patient_id = auth.uid()` koşulunu uyguluyor; bu değer yalnızca
  /// insert gövdesi için gerekli.)
  String? get _currentUserId {
    if (_patientIdOverride != null) return _patientIdOverride;

    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  /// Hastanın ilaç listesi. Varsayılan olarak yalnızca aktif kayıtlar.
  Future<MedicationListResult> listMedications({bool activeOnly = true}) async {
    final src = source;

    if (src == null) {
      return MedicationListResult(
        _kaynakYokDurumu,
        message: _kaynakYokMesaji('İlaç listesi getirilemedi.'),
      );
    }

    try {
      final rows = await src.fetchMedications(activeOnly: activeOnly);

      return MedicationListResult(
        MedicationOpStatus.basarili,
        items: rows.map(PatientMedication.fromJson).toList(),
      );
    } catch (e) {
      debugPrint('İlaç listesi alınamadı: $e');

      return MedicationListResult(
        _hataDurumu(e),
        message: mapMedicationError(e),
      );
    }
  }

  /// Okutulan ürünü hastanın listesine 1–3 doz saatiyle ekler.
  ///
  /// Aynı aktif ürün ve saat tekrar eklenemez.
  /// Farklı saatlerde aynı ürün eklenebilir.
  /// Çoklu doz kayıtları tek INSERT isteğiyle gönderilir.
  /// Risk değerlendirmesi tamamlanamadığında eczacı notu saklanabilir.
  ///
  /// Eski tek saatli çağrılarla uyumluluk için scheduledTime korunur.
  Future<MedicationOpResult> addMedication({
    required String productGtin,
    required String doseLabel,
    String? scheduledTime,
    List<String>? scheduledTimes,
    String? pharmacistNote,
    DateTime? expiryDate,
    String? lotNumber,
  }) async {
    final src = source;

    if (src == null) {
      return MedicationOpResult(
        _kaynakYokDurumu,
        message: _kaynakYokMesaji('İlaç eklenmedi.'),
      );
    }

    // Tek saat ve çoklu saat parametreleri aynı anda kullanılamaz.
    if (scheduledTime != null && scheduledTimes != null) {
      return const MedicationOpResult(
        MedicationOpStatus.sunucuHatasi,
        message: 'Saat bilgisi iki farklı biçimde gönderilemez.',
      );
    }

    final times = List<String>.of(
      scheduledTimes ?? (scheduledTime != null ? [scheduledTime] : <String>[]),
    );

    // En az bir, en fazla üç doz saati seçilebilir.
    if (times.isEmpty || times.length > 3) {
      return const MedicationOpResult(
        MedicationOpStatus.sunucuHatasi,
        message: 'En az 1, en fazla 3 doz saati seçiniz.',
      );
    }

    // Saatlerin HH:mm biçiminde ve geçerli olması gerekir.
    final validTime = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

    if (times.any((time) => !validTime.hasMatch(time))) {
      return const MedicationOpResult(
        MedicationOpStatus.sunucuHatasi,
        message: 'Geçersiz saat biçimi.',
      );
    }

    // Kullanıcı aynı saati birden fazla seçemez.
    if (times.toSet().length != times.length) {
      return const MedicationOpResult(
        MedicationOpStatus.zatenEkli,
        message: 'Aynı doz saati birden fazla seçilemez.',
      );
    }

    // Eczacı notu isteğe bağlıdır ve en fazla 500 karakter olabilir.
    final note = pharmacistNote?.trim();

    if (note != null && note.runes.length > 500) {
      return const MedicationOpResult(
        MedicationOpStatus.sunucuHatasi,
        message: 'Eczacı notu 500 karakteri aşamaz.',
      );
    }

    // Mevcut ilaçlar kontrol edilmeden yeni kayıt oluşturulmaz.
    final mevcut = await listMedications();

    if (!mevcut.basarili) {
      return MedicationOpResult(
        mevcut.status,
        message:
            mevcut.message ??
            'Mevcut ilaçlar kontrol edilemedi. İlaç eklenmedi.',
      );
    }

    // Mükerrer kontrolü ürün GTIN ve doz saati üzerinden yapılır.
    // Seçilen saatlerden biri zaten kayıtlıysa hiçbir yeni satır eklenmez.
    if (mevcut.items.any(
      (m) =>
          m.productGtin == productGtin &&
          m.active &&
          times.contains(m.scheduledTime),
    )) {
      return const MedicationOpResult(
        MedicationOpStatus.zatenEkli,
        message:
            'Bu ilaç seçilen saatlerden birinde listenizde zaten var. '
            'Yeni kayıt eklenmedi.',
      );
    }

    final patientId = _currentUserId;

    if (patientId == null) {
      return const MedicationOpResult(
        MedicationOpStatus.oturumGerekli,
        message:
            'İlaç eklemek için giriş yapmanız gerekiyor. '
            'İlaç eklenmedi.',
      );
    }

    try {
      final List<Map<String, dynamic>> rows;

      // Mevcut tek dozlu kullanım korunur.
      if (times.length == 1 &&
          (note == null || note.isEmpty) &&
          expiryDate == null &&
          lotNumber == null) {
        final row = await src.insertMedication(
          patientId: patientId,
          productGtin: productGtin,
          doseLabel: doseLabel,
          scheduledTime: times.first,
        );

        rows = row == null ? [] : [row];
      } else {
        // Çoklu doz veya eczacı notu varsa tek toplu INSERT kullanılır.
        rows = await src.insertMedications(
          patientId: patientId,
          productGtin: productGtin,
          doseLabel: doseLabel,
          scheduledTimes: times,
          pharmacistNote: note == null || note.isEmpty ? null : note,
          expiryDate: expiryDate,
          lotNumber: lotNumber,
        );
      }

      // Sunucudan beklenen sayıda kayıt dönmediyse başarılı denmez.
      if (rows.length != times.length) {
        return const MedicationOpResult(
          MedicationOpStatus.sunucuHatasi,
          message:
              'Sunucu tüm kayıtları doğrulamadı. '
              'İlaç listenizi kontrol ediniz.',
        );
      }

      final medications = rows.map(PatientMedication.fromJson).toList();

      // Hatırlatma ve hasta listesi yalnızca bir kez bilgilendirilir.
      medicationsChanged.value++;

      return MedicationOpResult(
        MedicationOpStatus.basarili,
        medication: medications.first,
      );
    } catch (e) {
      debugPrint('İlaç ekleme işlemi doğrulanamadı: $e');

      return MedicationOpResult(_hataDurumu(e), message: mapMedicationError(e));
    }
  }

  /// İlacı pasife alır (silmez). Doz geçmişi korunur.
  Future<MedicationOpResult> setActive(String id, bool active) async {
    final src = source;

    if (src == null) {
      return MedicationOpResult(
        _kaynakYokDurumu,
        message: _kaynakYokMesaji('Değişiklik kaydedilmedi.'),
      );
    }

    try {
      await src.setActive(id, active);

      medicationsChanged.value++;

      return const MedicationOpResult(MedicationOpStatus.basarili);
    } catch (e) {
      debugPrint('İlaç durumu değiştirilemedi: $e');

      return MedicationOpResult(_hataDurumu(e), message: mapMedicationError(e));
    }
  }

  Future<MedicationOpResult> setScheduledTime(
    String id,
    String scheduledTime,
  ) async {
    final src = source;

    if (src == null) {
      return MedicationOpResult(
        _kaynakYokDurumu,
        message: _kaynakYokMesaji('Saat değişikliği kaydedilmedi.'),
      );
    }

    final validTime = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

    if (!validTime.hasMatch(scheduledTime)) {
      return const MedicationOpResult(
        MedicationOpStatus.sunucuHatasi,
        message: 'Geçersiz saat biçimi.',
      );
    }

    try {
      final updated = await src.setScheduledTime(id, scheduledTime);

      if (!updated) {
        return const MedicationOpResult(
          MedicationOpStatus.sunucuHatasi,
          message: 'Saat değişikliği doğrulanamadı.',
        );
      }

      medicationsChanged.value++;

      return const MedicationOpResult(MedicationOpStatus.basarili);
    } catch (e) {
      debugPrint('Hatırlatma saati değiştirilemedi: $e');

      return MedicationOpResult(_hataDurumu(e), message: mapMedicationError(e));
    }
  }

  /// Dozu onaylar (`confirm_dose`).
  ///
  /// Sunucu fonksiyonu henüz yoksa (#82 birleşmeden önce)
  /// [MedicationOpStatus.sunucuHazirDegil] döner — "onaylandı" denmez.
  Future<MedicationOpResult> confirmDose(
    String medicationId, {
    DateTime? date,
  }) async {
    final src = source;

    if (src == null) {
      return MedicationOpResult(
        _kaynakYokDurumu,
        message: _kaynakYokMesaji('Doz onayı sunucuya gönderilmedi.'),
      );
    }

    try {
      await src.confirmDose(medicationId, date: date);

      return const MedicationOpResult(MedicationOpStatus.basarili);
    } catch (e) {
      debugPrint('Doz onaylanamadı: $e');

      final lower = e.toString().toLowerCase();

      if (lower.contains('pgrst202') ||
          lower.contains('could not find the function') ||
          lower.contains('searched for the function')) {
        return const MedicationOpResult(
          MedicationOpStatus.sunucuHazirDegil,
          message:
              'Doz onayı sunucuya gönderilemedi; sunucu tarafı henüz hazır '
              'değil. Alımı onaylanmadı olarak görünecek.',
        );
      }

      return MedicationOpResult(_hataDurumu(e), message: mapMedicationError(e));
    }
  }

  static MedicationOpStatus _hataDurumu(Object error) {
    final lower = error.toString().toLowerCase();

    if (lower.contains('jwt') ||
        lower.contains('unauthorized') ||
        lower.contains('permission denied') ||
        lower.contains('row-level security') ||
        lower.contains('42501')) {
      return MedicationOpStatus.oturumGerekli;
    }

    return MedicationOpStatus.sunucuHatasi;
  }

  /// Hataları kullanıcıya gösterilebilir Türkçe metne çevirir.
  /// Hiçbiri işlemin başarılı olduğunu ima etmez.
  @visibleForTesting
  static String mapMedicationError(Object error) {
    final lower = error.toString().toLowerCase();

    if (lower.contains('socketexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('network') ||
        lower.contains('connection refused') ||
        lower.contains('timeout')) {
      return 'Sunucuya bağlanılamadı; işlem tamamlanmadı. '
          'İnternet bağlantınızı kontrol ediniz.';
    }

    if (lower.contains('jwt') ||
        lower.contains('unauthorized') ||
        lower.contains('permission denied') ||
        lower.contains('row-level security') ||
        lower.contains('42501')) {
      return 'Bu işlem için oturum gerekiyor; işlem tamamlanmadı.';
    }

    if (lower.contains('foreign key') || lower.contains('23503')) {
      return 'Ürün katalogda bulunamadı; ilaç eklenmedi.';
    }

    return 'İşlem tamamlanamadı.';
  }
}
