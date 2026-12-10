import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/linked_patient.dart';

/// Yakın ekranı sorgularının sonucu (Issue #101).
///
/// **Tıbbi/veri sınırı:** hiçbir hata durumu veriyi varmış gibi göstermez ve
/// sunucu hatasında DEMO listesine düşülmez — temsili veri göstermek, verinin
/// alınamadığı gerçeğini gizlerdi.
enum CaregiverSummaryStatus {
  /// Sorgu tamamlandı.
  basarili,

  /// Supabase yapılandırılmamış (DEMO modu) — sunucuya hiç gidilmedi.
  yapilandirilmamis,

  /// Oturum yok.
  oturumGerekli,

  /// Bağlantı iptal edilmiş, bekleyen ya da hiç kurulmamış: sunucu
  /// `42501 / hasta_verisine_erisim_yok` döndürdü (docs/36).
  ///
  /// Bu, [oturumGerekli]'den ayrı tutulur: kullanıcının oturumu açıktır,
  /// yalnızca o hastanın verisine erişimi kalmamıştır. Yeniden denemek
  /// durumu değiştirmez.
  izinKaldirildi,

  /// Sunucu tarafı henüz hazır değil (ör. `patient_daily_summary` yok).
  sunucuHazirDegil,

  /// Sunucuya ulaşılamadı veya beklenmeyen hata.
  sunucuHatasi,
}

/// Yakının gördüğü hasta listesinin sonucu.
@immutable
class LinkedPatientsResult {
  const LinkedPatientsResult(
    this.status, {
    this.patients = const [],
    this.message,
    this.isDemo = false,
  });

  final CaregiverSummaryStatus status;
  final List<LinkedPatient> patients;
  final String? message;
  final bool isDemo;

  bool get basarili => status == CaregiverSummaryStatus.basarili;
}

/// Tek bir hastanın günlük doz özetinin sonucu.
@immutable
class DailySummaryResult {
  const DailySummaryResult(this.status, {this.doses = const [], this.message});

  final CaregiverSummaryStatus status;
  final List<PatientDoseSummary> doses;
  final String? message;

  bool get basarili => status == CaregiverSummaryStatus.basarili;
}

/// `caregiver_links` ve `patient_daily_summary()` erişimini soyutlar.
/// Testlerde sahte kaynak verilebilsin diye ayrıştırılmıştır.
abstract class CaregiverSummarySource {
  /// Oturum açmış yakının **aktif** bağlantılarını döndürür.
  Future<List<Map<String, dynamic>>> fetchLinkedPatients(String caregiverId);

  /// `patient_daily_summary(p_patient_id, p_date)` çağırır.
  Future<List<Map<String, dynamic>>> fetchDailySummary(
    String patientId, {
    DateTime? date,
  });
}

/// Supabase/PostgREST üzerinden çalışan kaynak.
///
/// Kimin hangi veriyi göreceğine istemci karar vermez. `caregiver_links_read`
/// RLS'i yakına yalnızca kendi satırlarını, `profiles_read_own_or_linked` ise
/// hastanın adını yalnızca aktif bağlantı varken verir. `status = 'active'`
/// süzgeci RLS'in yerine geçmez; iptal edilmiş bağlantıyı listede
/// göstermemek içindir.
class SupabaseCaregiverSummarySource implements CaregiverSummarySource {
  const SupabaseCaregiverSummarySource(this._client);

  final SupabaseClient _client;

  /// `caregiver_links`'in iki yabancı anahtarı da `profiles`'a gider
  /// (`patient_id` ve `caregiver_id`); bu yüzden ilişki adla seçilir.
  static const _select =
      'id, patient_id, status, '
      'patient:profiles!caregiver_links_patient_id_fkey(display_name)';

  @override
  Future<List<Map<String, dynamic>>> fetchLinkedPatients(
    String caregiverId,
  ) async {
    final rows = await _client
        .from('caregiver_links')
        .select(_select)
        .eq('caregiver_id', caregiverId)
        .eq('status', 'active');
    return List<Map<String, dynamic>>.from(rows as List);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchDailySummary(
    String patientId, {
    DateTime? date,
  }) async {
    final params = <String, dynamic>{'p_patient_id': patientId};
    if (date != null) {
      params['p_date'] =
          '${date.year.toString().padLeft(4, '0')}-'
          '${date.month.toString().padLeft(2, '0')}-'
          '${date.day.toString().padLeft(2, '0')}';
    }
    final rows = await _client.rpc<dynamic>(
      'patient_daily_summary',
      params: params,
    );
    if (rows is! List) return const [];
    return List<Map<String, dynamic>>.from(rows);
  }
}

/// Yakın ekranı servisi (Issue #101). Hiçbir metot istisna fırlatmaz:
/// her hata bir [CaregiverSummaryStatus] olarak döner, böylece arayüz
/// veriyi göstermeden önce durumu kontrol eder.
class CaregiverSummaryService {
  const CaregiverSummaryService({CaregiverSummarySource? source})
    : _sourceOverride = source;

  final CaregiverSummarySource? _sourceOverride;

  static bool get isConfigured {
    try {
      Supabase.instance;
      return true;
    } catch (_) {
      return false;
    }
  }

  static bool get hasSession {
    try {
      return Supabase.instance.client.auth.currentUser != null;
    } catch (_) {
      return false;
    }
  }

  /// Oturum açmış yakının kimliği; oturum yoksa null.
  static String? get currentUserId {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  CaregiverSummarySource? get source {
    if (_sourceOverride != null) return _sourceOverride;
    try {
      final client = Supabase.instance.client;
      if (client.auth.currentUser == null) return null;
      return SupabaseCaregiverSummarySource(client);
    } catch (_) {
      return null;
    }
  }

  /// Sunucudan okumaya hazır mı? Testlerde kaynak verildiyse de true döner.
  bool get sunucuyaHazir => _sourceOverride != null || hasSession;

  CaregiverSummaryStatus get _kaynakYokDurumu => isConfigured
      ? CaregiverSummaryStatus.oturumGerekli
      : CaregiverSummaryStatus.yapilandirilmamis;

  String _kaynakYokMesaji(String sonuc) => isConfigured
      ? 'Oturum açılmadı (DEMO modu). $sonuc'
      : 'Sunucu bağlantısı yapılandırılmadı (DEMO modu). $sonuc';

  /// Yakının aktif bağlantılı hastalarını getirir.
  ///
  /// [caregiverId] verilmezse oturumdaki kullanıcı kullanılır.
  Future<LinkedPatientsResult> loadLinkedPatients({String? caregiverId}) async {
    final src = source;
    if (src == null) {
      return LinkedPatientsResult(
        _kaynakYokDurumu,
        message: _kaynakYokMesaji('Hasta listesi alınmadı.'),
      );
    }

    final uid = caregiverId ?? currentUserId;
    if (uid == null) {
      return const LinkedPatientsResult(
        CaregiverSummaryStatus.oturumGerekli,
        message: 'Oturum açılmadı; hasta listesi alınmadı.',
      );
    }

    try {
      final rows = await src.fetchLinkedPatients(uid);
      final patients = rows
          .map(LinkedPatient.tryFromJson)
          .whereType<LinkedPatient>()
          .toList();
      return LinkedPatientsResult(
        CaregiverSummaryStatus.basarili,
        patients: patients,
      );
    } catch (e) {
      debugPrint('Hasta listesi alınamadı: $e');
      return LinkedPatientsResult(
        _hataDurumu(e),
        message: mapSummaryError(e, sonuc: 'Hasta listesi alınamadı.'),
      );
    }
  }

  /// Bir hastanın o güne ait doz özetini getirir.
  ///
  /// [date] verilmezse sunucu Türkiye saatine göre bugünü kullanır (docs/36).
  Future<DailySummaryResult> loadDailySummary(
    String patientId, {
    DateTime? date,
  }) async {
    final src = source;
    if (src == null) {
      return DailySummaryResult(
        _kaynakYokDurumu,
        message: _kaynakYokMesaji('Doz özeti alınmadı.'),
      );
    }

    try {
      final rows = await src.fetchDailySummary(patientId, date: date);
      final doses = rows
          .map(PatientDoseSummary.tryFromJson)
          .whereType<PatientDoseSummary>()
          .toList();
      return DailySummaryResult(
        CaregiverSummaryStatus.basarili,
        doses: doses,
      );
    } catch (e) {
      debugPrint('Doz özeti alınamadı: $e');
      return DailySummaryResult(
        _hataDurumu(e),
        message: mapSummaryError(e, sonuc: 'Doz özeti alınamadı.'),
      );
    }
  }

  /// Hatanın hangi duruma karşılık geldiğini belirler.
  ///
  /// Sıra önemlidir: `hasta_verisine_erisim_yok` da 42501 taşır, ama anlamı
  /// "oturum gerekiyor" değil "bu hastaya erişimin kalmadı"dır. Oturum
  /// sorunları (`jwt`) önce elenir, ardından erişim kaldırılması gelir.
  @visibleForTesting
  static CaregiverSummaryStatus hataDurumu(Object error) => _hataDurumu(error);

  static CaregiverSummaryStatus _hataDurumu(Object error) {
    final lower = error.toString().toLowerCase();

    if (_sunucuHazirDegilMi(lower)) {
      return CaregiverSummaryStatus.sunucuHazirDegil;
    }
    if (lower.contains('jwt') ||
        lower.contains('unauthorized') ||
        lower.contains('not authenticated')) {
      return CaregiverSummaryStatus.oturumGerekli;
    }
    if (lower.contains('hasta_verisine_erisim_yok') ||
        lower.contains('42501') ||
        lower.contains('permission denied') ||
        lower.contains('row-level security')) {
      return CaregiverSummaryStatus.izinKaldirildi;
    }
    return CaregiverSummaryStatus.sunucuHatasi;
  }

  /// Sunucu tarafının (tablo/fonksiyon) henüz hazır olmadığını gösteren
  /// hatalar. PR #108'deki `_isServerMissingError` ile aynı liste.
  static bool _sunucuHazirDegilMi(String lower) =>
      lower.contains('42p01') ||
      lower.contains('pgrst202') ||
      lower.contains('pgrst205') ||
      lower.contains('could not find the function') ||
      lower.contains('searched for the function');

  /// Hataları kullanıcıya gösterilebilir Türkçe metne çevirir.
  /// Hiçbiri verinin alındığını ima etmez.
  @visibleForTesting
  static String mapSummaryError(Object error, {required String sonuc}) {
    final lower = error.toString().toLowerCase();

    if (lower.contains('socketexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('network') ||
        lower.contains('connection refused') ||
        lower.contains('timeout')) {
      return 'Sunucuya bağlanılamadı; $sonuc '
          'İnternet bağlantınızı kontrol edip yeniden deneyin.';
    }
    if (_sunucuHazirDegilMi(lower)) {
      return 'Sunucu tarafı henüz hazır değil; $sonuc';
    }
    if (lower.contains('jwt') ||
        lower.contains('unauthorized') ||
        lower.contains('not authenticated')) {
      return 'Bu işlem için oturum gerekiyor; $sonuc';
    }
    if (lower.contains('hasta_verisine_erisim_yok') ||
        lower.contains('42501') ||
        lower.contains('permission denied') ||
        lower.contains('row-level security')) {
      return izinKaldirildiMesaji;
    }
    if (lower.contains('hasta_belirtilmedi') || lower.contains('22023')) {
      return 'Hasta belirtilmedi; $sonuc';
    }
    return '$sonuc Lütfen daha sonra yeniden deneyin.';
  }

  /// İzin kaldırıldığında gösterilecek metin (docs/36).
  static const String izinKaldirildiMesaji =
      'Bu hastanın verisini görme izniniz kaldırıldı.';

  /// Supabase bağlı değilken gösterilen TEMSİLİ hasta.
  static LinkedPatient demoPatient() => const LinkedPatient(
    linkId: 'demo-link',
    patientId: 'demo-hasta',
    displayName: 'Örnek Profil 1',
    isDemo: true,
  );

  /// Supabase bağlı değilken gösterilen TEMSİLİ dozlar.
  static List<PatientDoseSummary> demoDoses() => const [
    PatientDoseSummary(
      patientMedicationId: 'demo-1',
      status: DoseSummaryStatus.taken,
      statusLabel: 'Doz onaylandı',
      productName: 'Örnek İlaç A',
      doseLabel: '1 tablet',
      scheduledTime: '09:00',
    ),
    PatientDoseSummary(
      patientMedicationId: 'demo-2',
      status: DoseSummaryStatus.notConfirmed,
      statusLabel: 'Alımı onaylanmadı',
      productName: 'Örnek İlaç B',
      doseLabel: '1 tablet',
      scheduledTime: '13:00',
    ),
    PatientDoseSummary(
      patientMedicationId: 'demo-3',
      status: DoseSummaryStatus.upcoming,
      statusLabel: 'Henüz saati gelmedi',
      productName: 'Örnek İlaç C',
      doseLabel: '1 ölçek',
      scheduledTime: '21:00',
    ),
  ];
}
