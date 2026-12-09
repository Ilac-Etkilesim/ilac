import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/caregiver_link.dart';

/// Hasta tarafı yakın yönetimi işlemlerini yürüten veri kaynağı (Issue #100).
///
/// Üretimde S6-02 (#99) sunucu fonksiyonlarına ve `caregiver_links` tablosuna
/// bağlanır; testlerde sahte uygulama verilebilmesi için ayrıştırılmıştır.
abstract class CaregiverManagementSource {
  /// Hastaya aktif olarak bağlı (`status = 'active'`) yakın satırlarını getirir.
  Future<List<Map<String, dynamic>>> fetchLinkedCaregivers();

  /// Tek kullanımlık, süreli davet kodu üretir (`create_caregiver_invite()`).
  Future<dynamic> createCaregiverInvite();

  /// Seçilen yakın bağlantısının iznini geri alır (`revoke_caregiver_link()`).
  Future<void> revokeCaregiverLink(CaregiverLink link);
}

/// S6-02 (#99) Supabase RPC ve tablo sözleşmesine bağlanan kaynak.
class SupabaseCaregiverManagementSource implements CaregiverManagementSource {
  const SupabaseCaregiverManagementSource(this._client);

  final SupabaseClient _client;

  /// `list_my_caregivers()` (#99, PR #111): yakının adını `profiles` RLS'ini
  /// genişletmeden döndüren dar fonksiyon. Doğrudan `caregiver_links` +
  /// `profiles` birleştirmesi RLS yüzünden adı boş getirirdi. Fonksiyon bütün
  /// durumları (active, pending, revoked) döndürür; burada yalnızca `active`
  /// tutulur.
  ///
  /// Beklenmeyen biçimde bir yanıt (liste olmayan sonuç, nesne olmayan satır,
  /// `status` alanı eksik satır) [FormatException] fırlatır. Bunları sessizce
  /// atlamak, ekranda yanlışlıkla "kimse bağlı değil" gösterebilirdi.
  @override
  Future<List<Map<String, dynamic>>> fetchLinkedCaregivers() async {
    final rows = await _client.rpc<dynamic>('list_my_caregivers');
    if (rows is! List) {
      throw const FormatException('list_my_caregivers liste döndürmedi');
    }
    final active = <Map<String, dynamic>>[];
    for (final raw in rows) {
      if (raw is! Map) {
        throw const FormatException('list_my_caregivers satırı nesne değil');
      }
      final row = Map<String, dynamic>.from(raw);
      final status = row['status'];
      if (status is! String) {
        throw const FormatException('list_my_caregivers satırında status yok');
      }
      if (status == 'active') active.add(row);
    }
    return active;
  }

  @override
  Future<dynamic> createCaregiverInvite() async {
    return await _client.rpc<dynamic>('create_caregiver_invite');
  }

  @override
  Future<void> revokeCaregiverLink(CaregiverLink link) async {
    await _client.rpc<dynamic>(
      'revoke_caregiver_link',
      params: {'p_link_id': link.id},
    );
  }
}

/// Bağlı yakınlar listesi sorgusunun sonucu.
@immutable
class CaregiverLinksResult {
  const CaregiverLinksResult.ok(this.links, {this.isDemo = false})
      : error = null;
  const CaregiverLinksResult.failed(String this.error)
      : links = const [],
        isDemo = false;

  final List<CaregiverLink> links;
  final String? error;
  final bool isDemo;

  bool get isFailed => error != null;
}

/// Davet kodu oluşturma işleminin sonucu.
@immutable
class CreateInviteResult {
  const CreateInviteResult.ok(CaregiverInvite this.invite, {this.isDemo = false})
      : error = null;
  const CreateInviteResult.failed(String this.error)
      : invite = null,
        isDemo = false;

  final CaregiverInvite? invite;
  final String? error;
  final bool isDemo;

  bool get isOk => invite != null && error == null;
}

/// Yakın iznini geri alma işleminin sonucu.
@immutable
class RevokeLinkResult {
  const RevokeLinkResult.ok({this.isDemo = false}) : error = null;
  const RevokeLinkResult.failed(String this.error) : isDemo = false;

  final String? error;
  final bool isDemo;

  bool get isOk => error == null;
}

enum _SourceState { ok, notConfigured, unauthenticated }

/// Hasta tarafı yakın yönetimi servisi (Issue #100).
///
/// Hiçbir koşulda istisna fırlatmaz; ağ/sunucu/oturum hatalarını kullanıcıya
/// açık Türkçe sonuç nesneleri olarak döndürür. Ağ hatasında asla "geri alındı"
/// veya "oluşturuldu" bilgisi vermez.
class CaregiverManagementService {
  const CaregiverManagementService({CaregiverManagementSource? source})
      : _sourceOverride = source;

  final CaregiverManagementSource? _sourceOverride;

  /// Supabase istemcisi başlatılmış mı?
  static bool get isConfigured {
    try {
      Supabase.instance;
      return true;
    } catch (_) {
      return false;
    }
  }

  ({_SourceState state, CaregiverManagementSource? source}) _resolveSource() {
    if (_sourceOverride != null) {
      return (state: _SourceState.ok, source: _sourceOverride);
    }
    try {
      final client = Supabase.instance.client;
      if (client.auth.currentUser == null) {
        return (state: _SourceState.unauthenticated, source: null);
      }
      return (
        state: _SourceState.ok,
        source: SupabaseCaregiverManagementSource(client),
      );
    } catch (_) {
      return (state: _SourceState.notConfigured, source: null);
    }
  }

  /// Hastaya aktif olarak bağlı yakınları yükler.
  Future<CaregiverLinksResult> loadLinkedCaregivers() async {
    final resolved = _resolveSource();
    if (resolved.state == _SourceState.notConfigured) {
      return CaregiverLinksResult.ok(demoLinks(), isDemo: true);
    }
    if (resolved.state == _SourceState.unauthenticated) {
      return const CaregiverLinksResult.failed(
        'Bağlı yakınları görmek için oturum açmanız gerekiyor.',
      );
    }

    try {
      final rows = await resolved.source!.fetchLinkedCaregivers();
      final links = <CaregiverLink>[];
      for (final row in rows) {
        final link = CaregiverLink.tryFromJson(row);
        // Okunamayan tek bir satır bile listeyi eksik gösterir; izin ekranında
        // eksik liste "bu kişi bağlı değil" anlamına geleceği için hata say.
        if (link == null) {
          debugPrint('Yakın satırı ayrıştırılamadı: $row');
          return const CaregiverLinksResult.failed(unexpectedResponseMessage);
        }
        links.add(link);
      }
      links.sort((a, b) => b.connectedAt.compareTo(a.connectedAt));
      return CaregiverLinksResult.ok(links);
    } on FormatException catch (e) {
      debugPrint('Bağlı yakınlar yanıtı beklenmeyen biçimde: $e');
      return const CaregiverLinksResult.failed(unexpectedResponseMessage);
    } catch (e) {
      debugPrint('Bağlı yakınlar yüklenemedi: $e');
      return CaregiverLinksResult.failed(mapLoadError(e));
    }
  }

  /// Tek kullanımlık ve süreli davet kodu üretir.
  Future<CreateInviteResult> createInvite() async {
    final resolved = _resolveSource();
    if (resolved.state == _SourceState.notConfigured) {
      return CreateInviteResult.ok(demoInvite(), isDemo: true);
    }
    if (resolved.state == _SourceState.unauthenticated) {
      return const CreateInviteResult.failed(
        'Davet kodu oluşturmak için oturum açmanız gerekiyor.',
      );
    }

    try {
      final response = await resolved.source!.createCaregiverInvite();
      final invite = CaregiverInvite.tryFromRpcResponse(response);
      if (invite == null) {
        return const CreateInviteResult.failed(
          'Davet kodu oluşturulamadı; sunucudan geçersiz yanıt alındı.',
        );
      }
      return CreateInviteResult.ok(invite);
    } catch (e) {
      debugPrint('Davet kodu oluşturulamadı: $e');
      return CreateInviteResult.failed(mapInviteError(e));
    }
  }

  /// Yakının iznini geri alır. Hata durumunda asla başarılı veya "geri alındı"
  /// bilgisini döndürmez.
  Future<RevokeLinkResult> revokeLink(CaregiverLink link) async {
    final resolved = _resolveSource();
    if (resolved.state == _SourceState.notConfigured) {
      return const RevokeLinkResult.ok(isDemo: true);
    }
    if (resolved.state == _SourceState.unauthenticated) {
      return const RevokeLinkResult.failed(
        'İzin değişikliği için oturum açmanız gerekiyor; yakının izni değiştirilmedi.',
      );
    }

    try {
      await resolved.source!.revokeCaregiverLink(link);
      return const RevokeLinkResult.ok();
    } catch (e) {
      debugPrint('Yakın izni iptal edilemedi: $e');
      return RevokeLinkResult.failed(mapRevokeError(e));
    }
  }

  /// Sunucu yanıtı okunamadığında gösterilir. "Bağlı yakın yok" demez.
  static const unexpectedResponseMessage =
      'Bağlı yakınlar listesi okunamadı; sunucudan beklenmeyen bir yanıt '
      'geldi. Kimlerin bağlı olduğunu şu an doğrulayamıyoruz, lütfen yeniden '
      'deneyiniz.';

  static bool _isNetworkError(String lower) =>
      lower.contains('socketexception') ||
      lower.contains('failed host lookup') ||
      lower.contains('network') ||
      lower.contains('connection refused') ||
      lower.contains('timeout') ||
      lower.contains('clientexception');

  static bool _isServerMissingError(String lower) =>
      lower.contains('42p01') ||
      lower.contains('does not exist') ||
      lower.contains('could not find the table') ||
      lower.contains('could not find the function') ||
      lower.contains('pgrst205') ||
      lower.contains('pgrst202');

  static bool _isAuthError(String lower) =>
      lower.contains('jwt') ||
      lower.contains('unauthorized') ||
      lower.contains('permission denied') ||
      lower.contains('row-level security') ||
      lower.contains('42501') ||
      lower.contains('28000') ||
      lower.contains('oturum');

  @visibleForTesting
  static String mapLoadError(Object error) {
    final lower = error.toString().toLowerCase();
    if (_isServerMissingError(lower)) {
      return 'Yakın bağlantısı için sunucu tarafı henüz hazır değil; '
          'bağlı yakınlar yüklenemedi.';
    }
    if (_isNetworkError(lower)) {
      return 'Sunucuya bağlanılamadı; bağlı yakınlar yüklenemedi. '
          'İnternet bağlantınızı kontrol edip yeniden deneyiniz.';
    }
    if (_isAuthError(lower)) {
      return 'Bağlı yakınları görmek için oturum veya yetki gerekiyor.';
    }
    return 'Bağlı yakınlar yüklenemedi. Lütfen yeniden deneyiniz.';
  }

  @visibleForTesting
  static String mapInviteError(Object error) {
    final lower = error.toString().toLowerCase();
    if (lower.contains('davet_siniri')) {
      return 'Aynı anda en fazla 3 geçerli davet kodunuz olabilir. Mevcut '
          'kodlardan biri kullanılınca veya süresi dolunca yenisini '
          'oluşturabilirsiniz.';
    }
    if (_isServerMissingError(lower)) {
      return 'Davet kodu sunucu fonksiyonu henüz hazır değil; '
          'davet oluşturulamadı.';
    }
    if (_isNetworkError(lower)) {
      return 'Sunucuya bağlanılamadı; davet kodu oluşturulamadı. '
          'İnternet bağlantınızı kontrol edip yeniden deneyiniz.';
    }
    if (_isAuthError(lower)) {
      return 'Davet kodu oluşturmak için oturum veya yetki gerekiyor.';
    }
    return 'Davet kodu oluşturulamadı. Lütfen yeniden deneyiniz.';
  }

  /// İzin iptali hatasını Türkçe metne çevirir.
  /// **Güvenlik kuralı:** Hiçbir hata mesajında "geri alındı" ifadesi geçmez.
  /// Sonucu bilinmeyen durumda (ağ hatası) "değiştirilmedi" de denmez.
  @visibleForTesting
  static String mapRevokeError(Object error) {
    final lower = error.toString().toLowerCase();
    if (lower.contains('baglanti_bulunamadi')) {
      return 'Bu bağlantı bulunamadı veya size ait değil; işlem tamamlanamadı. '
          'Listeyi yenileyiniz.';
    }
    if (_isServerMissingError(lower)) {
      return 'Sunucu fonksiyonu henüz hazır değil; işlem tamamlanamadı ve '
          'yakının izni değiştirilmedi.';
    }
    // Ağ hatasında sunucu işlemi tamamlamış ama yanıt kaybolmuş olabilir;
    // iznin durumu bilinmiyor, bu yüzden "değiştirilmedi" de denmez.
    if (_isNetworkError(lower)) {
      return 'Sunucudan yanıt alınamadı; iznin geri alınıp alınmadığını '
          'doğrulayamadık. Listeyi yenileyip yakının hâlâ bağlı olup '
          'olmadığını kontrol ediniz.';
    }
    if (_isAuthError(lower)) {
      return 'Oturum veya yetki hatası nedeniyle işlem tamamlanamadı; '
          'yakının izni değiştirilmedi.';
    }
    return 'İşlem tamamlanamadı; yakının izni değiştirilmedi. '
        'Lütfen yeniden deneyiniz.';
  }

  /// Supabase yapılandırılmamışken gösterilen TEMSİLİ bağlı yakın listesi.
  static List<CaregiverLink> demoLinks([DateTime? now]) {
    final t = now ?? DateTime.now();
    return [
      CaregiverLink(
        id: 'demo-link-1',
        caregiverId: 'demo-caregiver-1',
        caregiverName: 'Örnek Yakın 1',
        connectedAt: t.subtract(const Duration(days: 3, hours: 2)),
        isDemo: true,
      ),
    ];
  }

  /// Supabase yapılandırılmamışken üretilen TEMSİLİ davet kodu.
  static CaregiverInvite demoInvite([DateTime? now]) {
    final t = now ?? DateTime.now();
    return CaregiverInvite(
      code: 'DEMO-4829',
      // Sunucu kodları 24 saat geçerli (#99, create_caregiver_invite).
      expiresAt: t.add(const Duration(hours: 24)),
      isDemo: true,
    );
  }
}
